---
id: bifrost-platform
title: Bifrost Payment Platform
type: Solution-Architecture
version: 2.1.0
compatibility: [ "huginn-v2.1", "yggdrasil-v2.1", "bifrost-sdk-v2.1" ]
tech_stack: [ "Kubernetes", "Go 1.21", "Rust (sidecars)", "gRPC/Protobuf", "ISO8583", "FoundationDB", "Memcached", "Keycloak", "YugabyteDB"]
domain: Payments-PaaS
owners: [ "Bifrost Platform Team" ]
status: Draft
---

# 🐦 Huginn Compute Node (Execution Unit)

**Tipo:** Documento de Componente de Software
**Versão:** 2.1.0 (Zero-Latency)
**Dependência:** Yggdrasil Data Mesh
**Status:** Draft

---

## 1. Sumário Executivo

O **Huginn** representa o cérebro operacional ("Pensamento") do Bifrost. É uma unidade de computação estritamente **stateless** projetada para orquestrar fluxos de pagamento.

Nesta versão, o Huginn abandona o acesso remoto a dados. Ele opera em simbiose com o **Yggdrasil Sidecar**, acessando todos os dados necessários (Merchant, Roteamento, Configuração) via `localhost`, eliminando a latência de rede e a necessidade de caches manuais (Memcached/Redis) no código da aplicação.

---

## 2. Stack Tecnológico

| Componente              | Tecnologia             | Detalhe                                                         |
| :---------------------- | :--------------------- | :-------------------------------------------------------------- |
| **Runtime**             | Go (Golang) ou Node.js | Alta concorrência e baixo footprint de memória.                 |
| **Comunicação Interna** | gRPC                   | Protocolo binário de alta performance para falar com o Sidecar. |
| **Comunicação Externa** | ISO 8583 / TCP         | Sockets persistentes para adquirentes.                          |
| **Autenticação**        | JWT / mTLS             | Validação de tokens via Keycloak e mTLS service-to-service.     |

---

## 3. Padrões de Design e Decisões

### 3.1 Pattern: Aggregated Context Fetch (Context Object)

**Decisão:** Em vez de fazer 5 chamadas para buscar dados (GetMerchant, GetDevice, GetRoute...), o Huginn faz uma única chamada `GetPaymentContext` ao Sidecar.

- **Motivação:** Resolver o problema de "N+1 Requests" (Chattiness) em sistemas distribuídos.
- **Resultado:** Redução drástica de _Round-Trips_. O Sidecar resolve a agregação localmente (na RAM).

### 3.2 Separação de Conectores (Isolation / Bulkheads)

**Decisão:** Os serviços que falam ISO 8583 (`connector-cielo`, `connector-rede`) rodam em Pods separados do orquestrador Huginn.

- **Motivação:** Conexões TCP com mainframes legados são frágeis e caras para restabelecer. O deploy de uma nova regra de negócio no Huginn não pode derrubar o túnel com a Visa/Mastercard.
- **Referência:** _Release It!_ (Michael Nygard) - Padrão "Bulkheads" (Anteparas).

### 3.3 Lógica de Negócio

- O Huginn não decide o "novo estado", ele constata o "fato ocorrido".
- Exemplo: Em vez de transacao.status = "APROVADA", o Huginn cria o objeto TransactionAuthorizedEvent contendo todo o payload da request e da resposta do adquirente
- Ao precisar tomar uma decisão (ex: Posso capturar esta transação?), o Huginn chama GetProjection. O Sidecar lê os eventos brutos do payment_journal, aplica a função de redução (reduce) em memória e retorna o objeto Payment com o saldo atualizado, sem que o Huginn precise somar eventos manualmente.

### 3.4 Mitigação de Latência (Crucial)

- Agrupamento de Eventos: Para evitar IO excessivo, não grave eventos intermediários técnicos (ex: "Recebi do SDK", "Enviei p/ Cielo") no banco síncrono. Mantenha-os em log de observabilidade (OpenTelemetry).
- Evento Atômico de Negócio: Grave apenas o evento que finaliza o ciclo síncrono: TransactionAuthorized ou TransactionDeclined. Isso mantém a escrita única (1 RTT) no banco

### 3.5 Estratégia de Escala e Resiliência dos Conectores (Anti-Gargalo)

A decisão de isolar os conectores em Pods dedicados (item 3.2) introduz o risco de "Efeito Funil", onde a escalabilidade elástica do Huginn pode saturar a capacidade fixa dos túneis TCP com as adquirentes. Para mitigar isso, duas implementações são mandatórias:

### 3.6 Tratamento de Transações Órfãs em Failover (Pattern: Blind Reversal)

**Cenário de Falha:** Uma Célula (ex: UBC-01) sofre falha total (Pod Crash) enquanto opera em modo Offline (SiP). Transações aprovadas ficam "presas" no volume persistente (PV) inacessível até a recuperação do Pod. O SDK, detectando a falha, migra para uma Célula vizinha (ex: UBC-02) solicitando o cancelamento imediato da compra.

**Problema:** A UBC-02 não encontra a transação original no banco global (pois ainda não foi sincronizada) e não tem acesso ao disco da UBC-01.

**Decisão (Blind Reversal):** O Huginn deve aceitar a intenção de cancelamento/desfazimento baseada na prova criptográfica portada pelo SDK, priorizando a consistência final (Eventual Consistency) sobre a consistência de leitura imediata.

1. **Trust & Verify:** O Huginn na UBC-02 valida o token da transação (E2EE/JWT) enviado pelo SDK. Se a assinatura for válida, assume-se que a transação existiu na origem.
2. **Execução Cega:** O conector dispara o comando de estorno (Void/0400) diretamente para a Adquirente utilizando os dados do pedido (NSU, Authorization Code), sem exigir a presença do registro original no banco local.
3. **Convergência de Eventos:**
    - A UBC-02 grava o evento `TransactionReversed` no banco global (ou em seu próprio buffer SiP).
    - Quando a UBC-01 se recuperar e drenar seu buffer, publicará o evento `TransactionAuthorized` atrasado.
    - **Resultado:** O histórico global conterá ambos os eventos (`Authorized` + `Reversed`), resultando em um saldo final correto (zero/anulado), independente da ordem de chegada.

#### A. Autoscaling Baseado em Profundidade de Fila (KEDA / Custom Metrics)

O escalonamento horizontal (HPA) dos conectores **não deve** se basear apenas em CPU/RAM, pois o gargalo geralmente é I/O ou limites de concorrência upstream.

- **Métrica de Gatilho:** Utilizar métricas customizadas (ex: via Prometheus Adapter ou KEDA) monitorando a `outbound_queue_depth` (mensagens aguardando envio no buffer interno do conector).
- **Hard Limit (Teto):** O `maxReplicas` deve ser calculado estritamente baseado no limite contratual de soquetes simultâneos da Adquirente (ex: Se a Cielo permite 50 conexões e cada Pod abre 2, o teto é 25 Pods).

#### B. Backpressure e Fail-Fast (gRPC ResourceExhausted)

O Orquestrador (Huginn) deve ser impedido de enfileirar requisições em um Conector já saturado, o que causaria _Timeouts_ e latência alta.

- **Rejeição Ativa:** O Conector deve monitorar sua própria saúde (soquetes livres/tamanho da fila). Ao atingir a saturação, deve rejeitar novas chamadas gRPC imediatamente com o status code `ResourceExhausted` (8).
- **Reação do Huginn:** Ao receber `ResourceExhausted`, o Huginn não deve fazer retries cegos. Ele deve acionar o _Circuit Breaker_ para aquela rota e falhar a transação imediatamente (_Fail Fast_) ou tentar um provedor de contingência, preservando a UX e os recursos do cluster.

C. Gestão de Latência e "Ghost Authorizations" (SLA vs. Timeout Físico)

- O mercado de adquirência opera com timeouts de socket de até 30 segundos, o que é inaceitável para a UX no ponto de venda. Para alinhar a expectativa do usuário com a realidade técnica sem bloquear recursos, adotamos o padrão "Reactive Sync with Late Reversal" integrado ao Event Sourcing:

  - 1. Business Deadline (Context Cancellation): O Huginn impõe um teto rígido de tempo (ex: 15s). Se excedido:
    - O Huginn publica imediatamente o evento AUTHORIZATION_TIMEOUT no Sidecar para registrar a falha no histórico.
    - Retorna erro ao SDK (504 Gateway Timeout) liberando o cliente.

  - 2. Tratamento de Transação Fantasma: O Conector detecta que o Huginn abortou a espera, mas mantém o socket aberto. Se a Adquirente responder "Aprovado" tardiamente (ex: aos 25s):
    - O Conector assume a responsabilidade e emite um Estorno Automático (Void) imediato.
    - Após o sucesso do estorno, o Conector publica o evento GHOST_REVERSAL_CONFIRMED no Sidecar. Isso garante que, em uma auditoria, seja visível que a cobrança ocorreu mas foi estornada automaticamente pelo sistema de segurança.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK / Client
    
    box "Bifrost Compute Unit" #f9f9f9
        participant Huginn as 🐦 Huginn (Orch)
        participant Sidecar as 🧭 Sidecar (Journal)
        participant Connector as 🔌 Connector (Iso)
    end
    
    participant Acquirer as 🏛️ Adquirente (Cielo/Rede)

    Note over SDK, Acquirer: Definições: Business Timeout (15s) vs Physical Timeout (30s)

    SDK->>Huginn: 1. Authorize Request
    
    rect rgb(230, 240, 255)
        Note right of Huginn: Inicia Clock de Negócio (15s)
        Huginn->>Connector: 2. gRPC Call (Context Deadline: 15s)
        Connector->>Acquirer: 3. ISO8583 Msg (Socket Open)
    end

    alt 🟢 Scenario A: Happy Path (< 15s)
        Acquirer-->>Connector: 4a. Approved (at 2s)
        Connector-->>Huginn: 5a. gRPC Response (OK)
        
        %% MUDANÇA 1: Registro do Sucesso
        Huginn->>Sidecar: 6a. Publish(AUTHORIZED)
        
        Huginn-->>SDK: 7a. HTTP 200 OK (Approved)
    
    else 🟡 Scenario B: Clean Timeout (No Response)
        Note right of Huginn: Clock at 15s (Expired)
        Huginn-xConnector: 4b. CANCEL (Context Deadline Exceeded)
        
        par Fail Fast & Audit
            %% MUDANÇA 2: Registro da Falha por Timeout
            Huginn->>Sidecar: 5b. Publish(TIMEOUT) [Status=FAILED]
            Huginn-->>SDK: 6b. HTTP 504 Gateway Timeout
        and Clean Up
            Note right of Connector: Detects Cancel.<br/>Socket still waiting...
            Note right of Connector: At 30s: Physical Timeout
            Connector-xAcquirer: 7b. Close Socket (FIN)
        end

    else 🔴 Scenario C: Ghost Transaction (Late Reversal)
        Note right of Huginn: Clock at 15s (Expired)
        Huginn-xConnector: 4c. CANCEL (Context Deadline Exceeded)
        
        par User UX (Fail Fast)
            Huginn->>Sidecar: 5c. Publish(TIMEOUT)
            Huginn-->>SDK: 6c. HTTP 504 Gateway Timeout
            Note left of SDK: Cliente vai embora.
        and Connector Orphaned State
            Note right of Connector: Huginn desistiu.<br/>Conector aguarda resposta física.
            
            %% O Ponto Crítico
            Note right of Acquirer: Processamento Lento...
            Acquirer-->>Connector: 7c. APPROVED (at 25s)
            
            rect rgb(255, 230, 230)
                Note right of Connector: ⚠️ CRITICAL: GHOST DETECTED ⚠️
                Connector->>Acquirer: 8c. AUTO-REVERSAL (0400/Void)
                Acquirer-->>Connector: 9c. REVERSAL OK
                
                %% MUDANÇA 3: Auditoria do Estorno Fantasma
                Note right of Connector: Garante consistência do Journal
                Connector->>Sidecar: 10c. Publish(GHOST_REVERSED)
            end
        end
    end
```

---

## 4. Diagrama de Componentes (Nível 3)

Detalhe interno do Pod do Huginn demonstrando o padrão Sidecar.

```mermaid
C4Component
    title Huginn Pod Internals (Sidecar Pattern)

    Container_Boundary(pod, "Kubernetes Pod: Huginn-Payment-Orchestrator") {

        Component(app_logic, "Business Logic", "Go/Node", "Regras de validação, cálculo de taxas e decisão.")

        Boundary(sidecar_boundary, "Yggdrasil Sidecar (Data Plane)", "Rust") {
            Component(api_adapter, "Local gRPC API", "Server", "Interface localhost.")
            Component(l1_cache, "L1 Cache", "RAM", "Cache de topologia e dados quentes.")
            Component(sip_manager, "SiP Manager", "Logic", "Detecta falha e ativa buffer offline.")
        }

        ComponentDb(local_buffer, "SiP Disk Buffer", "Persistent Volume", "Fila criptografada para modo offline.")
    }

    Container(connector_svc, "Cielo Connector", "Service", "Processo isolado.")

    Rel(app_logic, api_adapter, "1. Get Context / 3. Save", "gRPC (localhost)")
    Rel(api_adapter, l1_cache, "Leitura < 1ms")
    Rel(api_adapter, sip_manager, "Fallback em Falha")
    Rel(sip_manager, local_buffer, "Persistência Segura")
    Rel(app_logic, connector_svc, "2. Authorize", "gRPC")
````

## 5. Fluxos de Negócio Críticos

### 5.1 Autorização de Pagamento (Caminho Feliz)

#### 5.1.1 Resumo Arquitetural: Fluxo de Autorização de Pagamento (Happy Path)

Este fluxo resume o comportamento do diagrama de sequência para o fluxo de autorização no cenário ideal ("Caminho Feliz"). O foco arquitetural é a **baixa latência** e a proteção da experiência do usuário (UX) através do uso intensivo do **Padrão Sidecar**.

---

#### 5.1.2 Etapas do Fluxo

##### 5.1.2.1 Requisição Inicial

O dispositivo (SDK) envia a transação criptografada (E2EE) para o nó de computação (**Huginn**).

##### 5.1.2.2 Contexto com Latência Zero

- O Huginn precisa de dados de configuração (Merchant ID, BIN, Regras).

- Em vez de realizar uma chamada de rede ao banco global, ele consulta o **Sidecar** via `localhost`.
- O Sidecar retorna os dados imediatamente (`< 1ms`) usando seu **Cache L1 (RAM)**, eliminando o _round-trip_ de rede.

##### 5.1.2.3 Processamento de Regras

O Huginn executa as validações de negócio (limites, fraude simples, produto) utilizando os dados já carregados em memória.

##### 5.1.2.4 Autorização Externa

O Huginn comunica-se com o adquirente (ex: Cielo) através de um conector dedicado (isolado em outro processo) para autorizar a compra financeiramente.

##### 5.1.2.5 Persistência Assíncrona (Event Sourcing)

Após receber o "Aprovado" do adquirente, o Huginn monta um **Evento de Negócio** (`TransactionAuthorized`) contendo o request original e a resposta do adquirente. Ele publica este evento imutável para o Sidecar.

O Sidecar orquestra o fluxo dividindo-o em duas ações paralelas para otimizar a latência:

- **Foreground (Projection & Ack):** O Sidecar aplica o evento imediatamente ao seu **Cache L1 (RAM)**, atualizando a "Projeção" do estado da transação para garantir leituras subsequentes consistentes (_Read-Your-Own-Writes_). Ele retorna `202 Accepted` instantaneamente, permitindo que o Huginn responda `200 OK` para o cliente.
- **Background (Journaling):** Simultaneamente, o Sidecar inicia a gravação segura (Append-Only) deste evento na tabela `payment_journal` do banco de dados global (**YugabyteDB**).

---

### 2. Principais Vantagens Arquiteturais

- **Isolamento de Latência:** O cliente não precisa esperar a confirmação física da escrita no banco de dados para receber a resposta. A confirmação é enviada assim que a lógica de negócio é concluída com sucesso.
- **Eficiência de Rede:** Chamadas repetitivas de leitura (Contexto) são resolvidas localmente pelo Sidecar, economizando largura de banda e reduzindo o tempo total da transação.
- **Resiliência:** Mesmo que o banco de dados apresente lentidão momentânea na escrita (durante o passo 5), o cliente final não percebe, pois sua resposta já foi processada e enviada.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Huginn as 🐦 Huginn
    participant Sidecar as 🧭 Sidecar
    participant DB as 🐘 YugabyteDB (Journal)

    SDK->>Huginn: Authorize(Dados)
    Huginn->>Sidecar: GetContext() (Leitura Rápida)
    Sidecar-->>Huginn: Contexto
    
    Huginn->>Huginn: Lógica + Chamada Adquirente (Cielo)
    
    Note right of Huginn: Adquirente respondeu "OK".<br/>Huginn monta o EVENTO.

    Huginn->>Sidecar: AppendEvent(Type="AUTHORIZED", Payload={...})
    
    par Write Path
        Sidecar->>DB: INSERT INTO Journal (Partition: Tenant+PayID)
    and Cache Update (Otimização)
        Sidecar->>Sidecar: Atualiza Cache L1 (Projection em RAM)
    and Response
        Sidecar-->>Huginn: 202 Accepted
        Huginn-->>SDK: 200 OK (Aprovado)
    end
```

### 5.2 Modo Offline (Stand-in Processing)

O buffer do SiP armazena uma fila ordenada de Eventos (Protobuf/JSON). Durante a reconciliação, o Sidecar apenas reproduz (Replay) esses eventos contra o banco global.

#### 5.2.1 Resumo Arquitetural: Fluxo de Modo Offline (Stand-in Processing - SiP)

Este fluxo resume o comportamento do diagrama de sequência para o fluxo de autorização no cenário ideal ("Caminho Feliz"). O foco arquitetural é a **baixa latência** e a proteção da experiência do usuário (UX) através do uso intensivo do **Padrão Sidecar**.

---

#### 5.2.2 Etapas do Fluxo

##### 5.2.2.1 Falha na Escrita (Detecção)

- O **Huginn** (aplicação) solicita o salvamento de uma transação aprovada.
- O **Sidecar** tenta conectar ao banco global (**YugabyteDB**), mas recebe um erro (Timeout ou 503).
- O mecanismo de **Circuit Breaker** do Sidecar é acionado ("aberto") para impedir novas tentativas fúteis de conexão imediata.

##### 5.2.2.2 Ativação do SiP (Stand-in Processing)

- Em vez de retornar erro para a aplicação, o Sidecar ativa o modo de contingência.

- A transação é gravada de forma segura e criptografada no **Disco Local (PVC)** do pod.
- **Garantia de Durabilidade:** O uso de PVC garante que os dados persistam mesmo se o container reiniciar.

##### 5.2.2.3 Mascaramento da Falha (Abstração)

- O Sidecar retorna um código `202 Accepted` para o Huginn, sinalizando que a requisição foi aceita (embora não finalizada no banco central).
- O Huginn, desconhecendo a falha crítica da infraestrutura, responde com `200 OK` para o cliente final.
- **Resultado:** O cliente tem sua compra aprovada e sai da loja satisfeito, sem perceber a instabilidade sistêmica.

##### 5.2.2.4 Reconciliação Automática (Recuperação)

*O Sidecar mantém uma rotina de monitoramento (_Health Probe_). Assim que o banco de dados volta a responder (ACK), o fluxo de recuperação se inicia.

- **Drenagem:** Um processo em background lê os lotes de transações acumulados no disco (PVC) e os insere no banco global (**YugabyteDB**).
- O sistema volta ao estado saudável (`HEALTHY`) automaticamente assim que o buffer é esvaziado.

---

#### 5.2.3 Destaques Técnicos

- **Isolamento de Falhas:** A lógica de negócio (Huginn) é desacoplada da estabilidade do banco de dados. O aplicativo não precisa saber lidar com retries complexos ou armazenamento temporário.
- **Alta Disponibilidade:** O sistema prioriza a **Disponibilidade (AP)** em detrimento da Consistência forte imediata durante falhas, permitindo que vendas continuem ocorrendo offline.
- **Segurança na Borda:** Mesmo operando offline, os dados são persistidos localmente (no PVC) e não apenas na memória RAM, prevenindo perda de vendas em caso de crash do processo.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Huginn as 🐦 Huginn
    participant Sidecar as 🧭 Sidecar
    participant Disk as 💾 PVC (Disk Buffer)
    participant DB as 🐘 YugabyteDB (Global)

    Note over SDK, DB: Cenário: Banco de Dados Indisponível (Offline)

    SDK->>Huginn: Authorize(Dados)
    Huginn->>Huginn: Processa Regras de Negócio
    
    Note right of Huginn: Transação Aprovada na Adquirente
    Huginn->>Sidecar: PublishEvent(AUTHORIZED)

    %% Tentativa de Escrita Falha
    Sidecar-xDB: INSERT (Timeout / 503)
    
    rect rgb(255, 230, 230)
        Note right of Sidecar: ⚠️ Falha detectada: Circuit Breaker ABERTO
        
        %% Persistência Local (SiP)
        Sidecar->>Disk: Append to Buffer (Encrypted)
        Disk-->>Sidecar: ACK (Saved on Disk)
        
        Note right of Sidecar: Mascaramento da Falha
    end

    %% Resposta ao Cliente (Sucesso aparente)
    Sidecar-->>Huginn: 202 Accepted (Buffered)
    Huginn-->>SDK: 200 OK (Aprovado)

    %% Reconciliação Futura
    Note over Sidecar, DB: ... Tempo depois (Recovery) ...
    
    loop Draining Process
        Sidecar->>DB: Health Probe (Ping)
        DB-->>Sidecar: ACK (Online)
        Sidecar->>Disk: Read Next Batch
        Sidecar->>DB: INSERT Batch (Replay)
        DB-->>Sidecar: Success
    end
```

```mermaid
graph TD
    subgraph "Sidecar Internals"
        direction TB
        In([Entrada Huginn])
        
        %% Componentes Internos
        Router{Circuit Breaker}
        LiveHandler[⚡ Processador Principal]
        BgWorker[🐢 Background Worker Drenagem]
        RateLimit[🛑 Rate Limiter / Throttler]
        
        %% Fluxo Normal
        In --> Router
        Router -- "Fechado (Online)" --> LiveHandler
        
        %% Fluxo de Falha
        Router -- "Aberto (Offline)" --> PVC_Write[Escrita Criptografada]
        PVC_Write -.-> Disk[(💾 PVC Disk Buffer)]
        
        %% Fluxo de Recuperação
        Disk -.-> |Leitura em Micro-Lotes| BgWorker
        BgWorker --> |Controle de Vazão| RateLimit
        
        %% Saída Unificada
        LiveHandler --> DB_Conn(Connection Pool)
        RateLimit --> DB_Conn
    end

    subgraph "Infraestrutura"
        DB_Conn --> Yuga[(🐘 YugabyteDB)]
    end

    style BgWorker fill:#f9f,stroke:#333,stroke-dasharray: 5 5
    style RateLimit fill:#fff5ad,stroke:#d4a017
    style LiveHandler fill:#d5e8d4,stroke:#82b366
```

##### 5.2.3.1. Estratégia de Recuperação Assíncrona (Draining Process)

"A recuperação dos dados armazenados no PVC não utiliza componentes externos (como Jobs ou Crons) para evitar complexidade operacional e bloqueios de disco. O processo é executado pelo próprio Sidecar através de um Background Worker dedicado.

Para garantir a estabilidade do sistema e evitar a sobrecarga (Thundering Herd) do banco de dados ou do próprio Sidecar durante a recuperação, o processo segue três regras rígidas:

Execução em Background: Uma thread separada monitora o PVC. Ela permanece inativa enquanto o Circuit Breaker está aberto ou o banco está instável.

Leitura Controlada (Throttling): A drenagem não é feita em lote total. O Sidecar lê micro-lotes (ex: 50 registros) e aplica um Rate Limit (ex: 10 req/s) para suavizar o impacto na CPU e na rede.

Prioridade de Tráfego: O tráfego "vivo" (novas requisições do Huginn) tem prioridade absoluta de CPU sobre a thread de recuperação. Se a carga do container subir, a drenagem é pausada automaticamente."

##### 5.2.3.2 Configurações de Tuning do Draining Process

Para garantir o equilíbrio entre a recuperação de dados e a estabilidade do serviço, as seguintes variáveis devem ser configuradas no **Sidecar**. Estes parâmetros controlam a agressividade do _Background Worker_.

| Variável de Configuração | Valor Recomendado | Descrição e Impacto |
| :--- | :--- | :--- |
| `DRAIN_WORKER_ENABLED` | `true` | **Master Switch**. Permite desativar remotamente o processo de drenagem em caso de incidentes críticos, mantendo apenas o tráfego em tempo real. |
| `DRAIN_BATCH_SIZE` | `50` registros | Define quantos eventos o Worker lê do disco e envia numa única transação. **Impacto:** Valores altos aumentam o consumo de memória RAM do Sidecar. |
| `DRAIN_RATE_LIMIT_RPS` | `10` req/s | Limite rígido de requisições por segundo que o Worker pode fazer ao YugabyteDB. **Impacto:** Protege o banco de dados contra _Thundering Herd_ (ataque de negação de serviço "amigável"). |
| `DRAIN_INTERVAL_MS` | `100` ms | Tempo de pausa (_sleep_) obrigatório entre o processamento de cada lote. **Impacto:** Garante "janelas de respiro" para a CPU do Sidecar processar o tráfego prioritário (Live Traffic). |
| `MAX_CPU_THRESHOLD` | `70` % | **Safety Brake**. Se a CPU do container ultrapassar este valor, o processo de drenagem entra em pausa automática até que a carga normalize. |
| `DB_HEALTH_CHECK_FREQ` | `5` seg | Intervalo de verificação de disponibilidade do banco ("Ping"). O Worker só tenta drenar se os últimos 3 pings forem bem-sucedidos (Consecutive Success). |
| `PVC_BUFFER_PATH` | `/var/buffer/encrypted` | Localização da montagem do volume onde os dados criptografados estão persistidos. |
| `RETENTION_POLICY` | `ACK_DELETE` | Comportamento após envio com sucesso. `ACK_DELETE` remove o arquivo imediatamente para libertar espaço no disco. |

> 💡 **Nota de Observabilidade:** Recomenda-se exportar a métrica `sidecar_buffer_lag` (quantidade de registros pendentes no disco). Se este valor estiver a subir constantemente mesmo com o banco online, considere aumentar gradualmente o `DRAIN_RATE_LIMIT_RPS`, monitorizando a CPU.

## Anexo B: Implementação de Referência - Padrão "Late Reversal" em Go

Este anexo detalha como a linguagem Go permite implementar o padrão de **"Reactive Sync with Late Reversal"** sem bloquear threads do sistema operacional, garantindo alta vazão mesmo em cenários de latência alta.

### B.1 O Conceito de Desacoplamento (Context vs. Socket)

Em arquiteturas tradicionais, encerrar a thread da requisição HTTP muitas vezes mata a conexão TCP subjacente. Em Go, utilizamos o modelo de concorrência baseada em canais (`channels`) e `select`:

1. **Contexto da Requisição (`ctx`):** Controla o tempo de tolerância do negócio (ex: 15s). Se expirar, libera os recursos do Huginn imediatamente.
2. **Canal de Rede (`responseChan`):** Representa a conexão física com a Adquirente. Este canal continua "vivo" mesmo se o contexto da requisição morrer.
3. **Goroutine Órfã:** Ao detectar o timeout de negócio, o Conector lança uma _goroutine_ em background para monitorar a resposta tardia e aplicar o desfazimento se necessário.

### B.2 Snippet de Implementação (Go Pattern)

Abaixo, o padrão de código para gerenciar o "Abismo Temporal" entre o timeout lógico (Huginn) e o físico (Adquirente).

```go
// Authorize é a chamada gRPC síncrona recebida do Huginn
func (s *ConnectorServer) Authorize(ctx context.Context, req *pb.Request) (*pb.Response, error) {
    // 1. Envio Assíncrono: A mensagem vai para o socket da adquirente.
    // O 'responseChan' receberá a resposta quando (e se) ela chegar.
    responseChan := s.isoClient.SendAsync(req.IsoMessage)

    // 2. Multiplexação (O Segredo do Go):
    // O 'select' aguarda quem chegar primeiro: a resposta ou o timeout.
    select {
    
    // CASO A: Happy Path (Resposta rápida)
    case isoResponse := <-responseChan:
        return s.processSuccess(isoResponse), nil

    // CASO B: Business Timeout (Huginn desistiu aos 15s)
    case <-ctx.Done():
        // O Go detectou que o cliente cancelou/timeout.
        // A conexão com a Adquirente CONTINUA ABERTA esperando dados.
        
        // Iniciamos o monitoramento de "Transação Fantasma" em background (Fire-and-Forget)
        go s.handleGhostTransaction(responseChan, req)
        
        // Retornamos erro imediato para o Huginn liberar recursos
        return nil, status.Error(codes.DeadlineExceeded, "Business Timeout: 15s limit reached")
    }
}

// handleGhostTransaction monitora respostas tardias para evitar cobrança indevida
func (s *ConnectorServer) handleGhostTransaction(responseChan <-chan IsoMsg, originalReq *pb.Request) {
    // Definimos o tempo restante até o timeout físico absoluto (ex: 30s total)
    physicalTimeout := time.After(15 * time.Second)

    select {
    case response := <-responseChan:
        // A RESPOSTA CHEGOU TARDE (Cenário de Risco)
        if response.IsApproved() {
            log.Warn("CRITICAL: GHOST TRANSACTION DETECTADA", 
                "msg": "Cliente recebeu timeout, mas Adquirente aprovou tardiamente")
            
            // AÇÃO MANDATÓRIA: Disparar Desfazimento (Void) Automático
            s.isoClient.SendVoid(originalReq)
            
            log.Info("GHOST_FIXED: Auto-Reversal enviado com sucesso")
        } else {
            // Se foi negada tardiamente, não há prejuízo financeiro.
            log.Info("Late Response: Declined (Safe)")
        }

    case <-physicalTimeout:
        // Se bateu 30s e a Adquirente não respondeu nada (morte do socket)
        log.Info("Clean Timeout: Adquirente não respondeu após 30s. Encerrando socket.")
    }
}
```

## Anexo C: Implementação de Referência - "Worker de Drenagem" com Rate Limiting em Go

O trecho abaixo ilustra a lógica do _Background Worker_ responsável pela drenagem do PVC. Note a ênfase nos mecanismos de proteção ("Safety Checks") antes da execução de qualquer escrita no banco.

```go
// Configurações (Vindas da Tabela 4.1)
CONST BATCH_SIZE = 50
CONST RATE_LIMIT_SLEEP = 100ms
CONST CPU_MAX_LIMIT = 70%

FUNCTION StartDrainWorker() {
    // Loop Infinito em Background
    WHILE (ApplicationIsRunning) {

        // 1. Safety Check: O Banco está vivo?
        IF (!Database.IsHealthy()) {
            Sleep(5 seconds) // Backoff agressivo
            CONTINUE
        }

        // 2. Safety Check: O Sidecar está sobrecarregado com tráfego vivo?
        IF (System.GetCpuUsage() > CPU_MAX_LIMIT) {
            Log.Warn("CPU alta detected. Pausando Drenagem para priorizar tráfego vivo.")
            Sleep(2 seconds)
            CONTINUE
        }

        // 3. Leitura do PVC (Disco)
        // Pega os próximos N registros sem travar o arquivo principal
        batch = DiskBuffer.ReadNextBatch(BATCH_SIZE)

        IF (batch.IsEmpty()) {
            Sleep(1 second) // Nada para processar, dorme um pouco
            CONTINUE
        }

        // 4. Processamento do Lote
        FOR EACH event IN batch {
            TRY {
                // Tenta enviar para o Yugabyte
                Database.Insert(event)
                
                // Sucesso: Remove do disco para não duplicar
                DiskBuffer.Delete(event.ID)
                
                // 5. Rate Limiting (Throttling)
                // Pequena pausa para não saturar a conexão do DB
                Sleep(RATE_LIMIT_SLEEP) 

            } CATCH (Exception e) {
                Log.Error("Falha no Replay", e)
                // Se falhar no meio do lote, para tudo e espera o DB estabilizar
                Sleep(2 seconds)
                BREAK LOOP // Sai do loop do lote e volta para o inicio
            }
        }
    }
}
```
