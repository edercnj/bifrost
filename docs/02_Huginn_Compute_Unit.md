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
**Dependência:** Yggdrasil Data Mesh v3
**Status:** Draft

---

## 1. Sumário Executivo

O **Huginn** representa o cérebro operacional ("Pensamento") do Bifrost. É uma unidade de computação estritamente **stateless** projetada para orquestrar fluxos de pagamento.

Nesta versão v3, o Huginn abandona o acesso remoto a dados. Ele opera em simbiose com o **Yggdrasil Sidecar**, acessando todos os dados necessários (Merchant, Roteamento, Configuração) via `localhost`, eliminando a latência de rede e a necessidade de caches manuais (Memcached/Redis) no código da aplicação.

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

#### A. Autoscaling Baseado em Profundidade de Fila (KEDA / Custom Metrics)

O escalonamento horizontal (HPA) dos conectores **não deve** se basear apenas em CPU/RAM, pois o gargalo geralmente é I/O ou limites de concorrência upstream.

- **Métrica de Gatilho:** Utilizar métricas customizadas (ex: via Prometheus Adapter ou KEDA) monitorando a `outbound_queue_depth` (mensagens aguardando envio no buffer interno do conector).
- **Hard Limit (Teto):** O `maxReplicas` deve ser calculado estritamente baseado no limite contratual de soquetes simultâneos da Adquirente (ex: Se a Cielo permite 50 conexões e cada Pod abre 2, o teto é 25 Pods).

#### B. Backpressure e Fail-Fast (gRPC ResourceExhausted)

O Orquestrador (Huginn) deve ser impedido de enfileirar requisições em um Conector já saturado, o que causaria _Timeouts_ e latência alta.

- **Rejeição Ativa:** O Conector deve monitorar sua própria saúde (soquetes livres/tamanho da fila). Ao atingir a saturação, deve rejeitar novas chamadas gRPC imediatamente com o status code `ResourceExhausted` (8).
- **Reação do Huginn:** Ao receber `ResourceExhausted`, o Huginn não deve fazer retries cegos. Ele deve acionar o _Circuit Breaker_ para aquela rota e falhar a transação imediatamente (_Fail Fast_) ou tentar um provedor de contingência, preservando a UX e os recursos do cluster.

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
    
    %% --- CORREÇÃO: Adicionando o participante D ---
    participant D as 📱 Device / SDK
    %% ----------------------------------------------

    box "Kubernetes Pod (Compute Unit)" #fff0f0
        participant H as 🐦 Huginn (App)
        participant S as 🧭 Sidecar (Data Plane)
        participant PVC as 💾 Local Disk (PVC)
    end
    
    participant DB as 🐘 YugabyteDB (Global)

    Note over D, H: Request Inicial (Implicito)
    Note over H: Processamento concluído (Aprovado no Adquirente)
    
    H->>S: PublishEvent(Type=AUTHORIZED, Payload=...)

    rect rgb(255, 230, 230)
        Note right of S: Tentativa de Escrita Falha
        S-xDB: Connection Timeout / Error 503
        S->>S: Open Circuit Breaker
    end

    Note over S, PVC: Ativação do SiP (Stand-in Processing)
    S->>PVC: Append to Buffer (Encrypted Log)
    PVC-->>S: Write Confirmed

    S-->>H: 202 Accepted (Flag: Offline_Mode)
    Note left of H: Huginn não sabe que o DB caiu.<br/>O negócio continua.

    %% Agora o D existe para receber essa mensagem
    H-->>D: 200 OK (Client recebe sucesso)

    %% RECONCILIAÇÃO
    Note over S, DB: ...Tempo depois (Rede Volta)...
    
    S->>DB: Health Probe (Ping)
    DB-->>S: Ack (Healthy)
    
    loop Draining Buffer
        S->>PVC: Read Batch
        S->>DB: INSERT INTO payment_journal
        DB-->>S: Commit OK
    end
```
