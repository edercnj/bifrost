---
id: huginn-orchestrator
title: Huginn
type: Component-Architecture
version: 2.1.0
compatibility: [ "yggdrasil-v2.1", "muninn-v2.1" ]
tech_stack: [ "Go 1.21", "gRPC", "ISO8583", "Kubernetes" ]
domain: Payments-Core
owners: [ "Bifrost Platform Team" ]
status: Draft
---

# 🐦 Huginn

**Tipo:** Documento de Arquitetura de Componente (CAD)
**Versão:** 2.1.0 (Zero-Latency)
**Dependência:** Yggdrasil Sidecar (Localhost)
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Huginn** | O "Pensamento". Orquestrador de pagamentos stateless responsável pela lógica de domínio e regras de negócio. |
| **Sidecar** | Proxy de dados local (Yggdrasil) que resolve cache, persistência e comunicação com o banco de dados. |
| **Blind Reversal** | Técnica de estornar uma transação baseada na prova criptográfica do cliente, sem consultar o banco de dados (que pode estar offline). |
| **Ghost Transaction** | Transação que deu timeout lógico (cliente foi embora), mas foi aprovada tardiamente pela adquirente. Exige estorno automático. |
| **Context Deadline** | Tempo limite de negócio (ex: 15s) para o Huginn desistir da transação, independente do socket TCP. |
| **Bulkhead** | Padrão de isolamento onde falhas em um componente (ex: Conector Cielo) não derrubam o vizinho (Conector Rede). |
| **SiP** | *Stand-in Processing*. Modo de contingência onde transações são aceitas e bufferizadas localmente quando o banco global está indisponível. |

---

## 1. Sumário Executivo

O **Huginn** representa o cérebro operacional do Bifrost. Na mitologia nórdica, Huginn é um dos corvos de Odin, representando o "Pensamento". Ele voa pelo mundo coletando informações e trazendo-as de volta ao deus. Analogamente, este componente é a unidade de computação pura, responsável por processar o "pensamento" do pagamento (regras, validações, decisões) de forma extremamente rápida e eficiente.

Nesta versão 2.1.0, o Huginn adota uma arquitetura estritamente **stateless** e **Zero-Latency**. Ele opera em simbiose total com o **Yggdrasil Sidecar**, delegando a ele toda a complexidade de acesso a dados. O Huginn não sabe onde o banco de dados fica; ele conversa apenas com o `localhost`, eliminando a latência de rede e a necessidade de caches manuais no código da aplicação. Essa separação permite que o "Pensamento" (Lógica) evolua independentemente da "Memória" (Dados).

---

## 2. Stack Tecnológico

O Huginn é construído sobre tecnologias que priorizam performance, concorrência e contratos rígidos.

| Domínio | Componente | Tecnologia / Padrão | Justificativa Arquitetural |
| :--- | :--- | :--- | :--- |
| **Runtime** | **Core Logic** | **Go (Golang) 1.21** | Alta concorrência (Goroutines) e baixo footprint de memória para milhares de réplicas. |
| **Comunicação** | **Protocolo Interno** | **gRPC / Protobuf** | Comunicação binária eficiente e tipada com o Sidecar e Conectores. |
| | **Protocolo Externo** | **ISO 8583 / TCP** | Sockets persistentes e multiplexados para comunicação bancária legado. |
| **Segurança** | **Auth** | **mTLS / JWT Stateless** | Zero-Trust entre Pods; Validação de Token local via JWKS (sem call-home). |
| **Resiliência** | **Isolamento** | **Bulkheads** | Conectores rodam em processos separados para evitar contaminação de falhas. |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A construção do Huginn é guiada por decisões fundamentais (ADRs) que garantem sua robustez e velocidade:

1.  **Statelessness Puro ([ADR-01]):** O Huginn não guarda estado. Qualquer dado necessário para processar uma transação deve ser injetado ou buscado no Sidecar. Isso permite escala horizontal infinita.
2.  **Simbiose com Sidecar ([ADR-02]):** O Huginn delega *todas* as operações de I/O de dados (DB, Cache, Eventos) para o Yggdrasil Sidecar via gRPC Localhost.
3.  **Isolamento de Conectores ([ADR-09]):** Integrações com terceiros (Adquirentes) são instáveis. Elas rodam em Pods separados (Bulkheads) para que um travamento na Cielo não afete a Rede.

### 3.2 Diagrama de Componentes (C4 Nível 3)

Detalhe interno do Pod do Huginn demonstrando o padrão Sidecar e o isolamento dos Conectores.

```mermaid
C4Component
    title Huginn Pod Internals (Sidecar Pattern)

    Container_Boundary(pod, "Kubernetes Pod: Huginn-Payment-Orchestrator") {

        Component(app_logic, "Business Logic", "Go", "Regras de validação, cálculo de taxas e decisão.")

        Boundary(sidecar_boundary, "Yggdrasil Sidecar (Data Plane)", "Go") {
            Component(api_adapter, "Local gRPC API", "Server", "Interface localhost.")
            Component(l1_cache, "L1 Cache", "RAM", "Cache de topologia e dados quentes.")
            Component(sip_manager, "SiP Manager", "Logic", "Detecta falha e ativa buffer offline.")
        }

        ComponentDb(local_buffer, "SiP Disk Buffer", "Persistent Volume", "Fila criptografada para modo offline.")
    }

    Container(connector_svc, "Connector Pod (Cielo)", "Service Separado", "Processo isolado (Bulkhead) mantendo túnel TCP.")

    Rel(app_logic, api_adapter, "1. Get Context / 3. Save", "gRPC (localhost)")
    Rel(api_adapter, l1_cache, "Leitura < 1ms")
    Rel(api_adapter, sip_manager, "Fallback em Falha")
    Rel(sip_manager, local_buffer, "Persistência Segura")
    Rel(app_logic, connector_svc, "2. Authorize", "gRPC")
```

### 3.3 Padrões de Design Aplicados

1.  **Aggregated Context Fetch ([ADR-03]):** O Huginn faz uma única chamada `GetPaymentContext` ao Sidecar no início da transação. O Sidecar agrega Merchant, Device, Taxas e Rotas na RAM e retorna tudo de uma vez, evitando o problema de "N+1 Requests".
2.  **Event Sourcing ([ADR-04]):** O Huginn não atualiza registros (UPDATE). Ele emite fatos imutáveis (APPEND `AuthorizedEvent`). O saldo final é uma projeção calculada assincronamente.
3.  **Circuit Breaker de Negócio:** O Huginn implementa timeouts rígidos de negócio (Context Deadline) para não prender o cliente enquanto espera sistemas legados lentos.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Autorização de Pagamento (Happy Path)

O foco arquitetural é a baixa latência. O cliente recebe `200 OK` assim que o Sidecar aceita o evento (`202 Accepted`), sem esperar a escrita síncrona no disco global (Write-Behind), garantindo performance extrema.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Sidecar as 🧭 Sidecar (Data Plane)
    participant Huginn as 🐦 Huginn (App Logic)
    participant DB as 🐘 YugabyteDB (Journal)

    Note over SDK, Sidecar: Camada de Transporte (mTLS)
    SDK->>Sidecar: POST /authorize (Certificado Svalinn)
    
    Sidecar->>Sidecar: Valida Validade & Revogação (CRL)
    Sidecar->>Huginn: gRPC Authorize(Ctx, Header: X-Merchant-ID)
    
    Note over Huginn: Camada de Aplicação (Anti-Spoofing)
    Huginn->>Huginn: Assert(Payload.id == Header.X-Merchant-ID)
    
    alt Identidade Inconsistente
        Huginn--xSDK: 403 Forbidden (Identity Mismatch)
    else Identidade Confirmada
        Huginn->>Sidecar: GetContext() (Leitura Rápida RAM)
        Sidecar-->>Huginn: Contexto Agregado
        
        Huginn->>Huginn: Valida Regras + Chama Adquirente
        
        Note right of Huginn: Adquirente respondeu "OK".
        Huginn->>Sidecar: AppendEvent(Type="AUTHORIZED")
        
        par Write Path
            Sidecar->>DB: INSERT INTO Journal
        and Cache Update
            Sidecar->>Sidecar: Atualiza Cache L1
        and Response
            Sidecar-->>Huginn: 202 Accepted
            Huginn-->>SDK: 200 OK (Aprovado)
        end
    end
```

### 4.2 Gestão de Latência e "Ghost Transactions" ([ADR-06])

O mercado financeiro tem timeouts físicos longos (30s), mas a UX exige respostas rápidas (15s). Adotamos o padrão **"Reactive Sync with Late Reversal"**.

*   **Cenário:** O Huginn desiste aos 15s (Timeout de Negócio) e libera o cliente com erro. A Adquirente responde "Aprovado" aos 25s (Ghost Transaction).
*   **Solução:** O Conector detecta que o pai (Huginn) já cancelou o contexto, assume a orfandade e dispara um Estorno Automático (Void) imediato.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK / Client
    participant Huginn as 🐦 Huginn (Orch)
    participant Connector as 🔌 Connector (Iso)
    participant Acquirer as 🏛️ Adquirente

    SDK->>Huginn: 1. Authorize Request
    Huginn->>Connector: 2. gRPC Call (Deadline: 15s)
    Connector->>Acquirer: 3. ISO8583 Msg

    Note right of Huginn: 🕒 Clock at 15s (Expired)
    Huginn-xConnector: 4. CANCEL (Context Deadline Exceeded)
    Huginn-->>SDK: 5. HTTP 504 Gateway Timeout
    Note left of SDK: Cliente vai embora.

    Note right of Acquirer: ... Processamento Lento (25s) ...
    Acquirer-->>Connector: 6. APPROVED (Late)
    
    rect rgb(255, 230, 230)
        Note right of Connector: ⚠️ GHOST DETECTED ⚠️
        Connector->>Acquirer: 7. AUTO-REVERSAL (0400/Void)
        Acquirer-->>Connector: 8. REVERSAL OK
        Connector->>Huginn: 9. Publish(GHOST_REVERSED_EVENT)
    end
```

### 4.3 Failover e Transações Órfãs (Blind Reversal) ([ADR-07])

**Problema:** Se a UBC-01 morre totalmente (crash) durante uma transação, o SDK migra para a UBC-02 pedindo cancelamento. A UBC-02 não tem acesso aos dados da UBC-01 (Offline).

**Solução (Blind Reversal):**
1.  **Trust:** A UBC-02 valida a assinatura criptográfica do Token do SDK (prova de que a transação existiu).
2.  **Act:** Se válido, o Conector envia o estorno para a Adquirente "às cegas", sem consultar o banco.
3.  **Converge:** O evento de estorno é gravado. Quando a UBC-01 voltar, o saldo final será corrigido pela consistência eventual (Compra + Estorno = 0).

---

## 5. Resiliência e Continuidade

### 5.1 Modo Offline (Stand-in Processing - SiP) ([ADR-08])

O mecanismo de sobrevivência é gerenciado pelo Sidecar, mas afeta o comportamento do Huginn. Se o banco global cair, o Sidecar passa a gravar no disco local (PVC).

#### Máquina de Estados SiP

| Estado Atual | Gatilho | Ação |
|---|---|---|
| **HEALTHY** | `db_error > 3` | Abre Circuit Breaker. Entra em DEGRADED. |
| **DEGRADED** | Requisição de Venda | Grava no PVC (Criptografado). Retorna `202 Accepted`. |
| **DEGRADED** | `probe_success` | Fecha Circuit Breaker. Entra em DRAINING. |
| **DRAINING** | Background Worker | Lê do PVC -> Insere no Banco (Rate Limited). |

#### Configurações de Tuning (Draining Process)

Variáveis para controlar a agressividade da recuperação sem derrubar o banco (Thundering Herd).

| Variável | Valor Recomendado | Impacto |
|---|---|---|
| `DRAIN_RATE_LIMIT_RPS` | 10 req/s | Protege o banco contra sobrecarga súbita na volta. |
| `DRAIN_BATCH_SIZE` | 50 registros | Controla o consumo de RAM do Sidecar durante a drenagem. |
| `MAX_CPU_THRESHOLD` | 70% | Pausa a drenagem se o tráfego vivo (clientes reais) subir muito. |

---

## 6. Governança e Operação

### 6.1 Implementação de Referência (Go Patterns)

Exemplos de como implementar os padrões de resiliência no código Go do Huginn.

#### A.1 Late Reversal (Context vs Socket)

```go
// O 'select' aguarda quem chegar primeiro: a resposta ou o timeout.
select {
case isoResponse := <-responseChan:
    // Caminho Feliz: Resposta chegou antes do timeout
    return s.processSuccess(isoResponse), nil

case <-ctx.Done():
    // Timeout de Negócio! O cliente já recebeu erro.
    // Lança monitoramento de Ghost em background para estornar se chegar depois.
    go s.handleGhostTransaction(responseChan, req)
    return nil, status.Error(codes.DeadlineExceeded, "Timeout 15s")
}
```

#### A.2 Worker de Drenagem (Rate Limiting)

```go
// Pseudo-código do Worker de Drenagem no Sidecar
func StartDrainWorker() {
    for {
        // Backpressure: Se a CPU estiver alta, prioriza tráfego novo
        if System.CpuUsage() > 70% {
            time.Sleep(2 * time.Second) 
            continue
        }
        
        // Lê lote do disco e envia para o banco
        batch := DiskBuffer.ReadNext(50)
        if len(batch) > 0 {
            Database.Insert(batch) // Respeitando Rate Limit
        }
        
        time.Sleep(100 * time.Millisecond)
    }
}
```

---

## Y. Dependências Explícitas

O Huginn é um componente central, mas depende de serviços satélites para operar:

*   **Yggdrasil Sidecar:** Dependência Crítica (Hard). O Huginn não inicia sem ele. Provê dados e persistência.
*   **Conectores (Sidecars de Rede):** Dependência Crítica para autorização. Provê conectividade com Adquirentes.
*   **Keycloak / Svalinn:** Dependência para validação de chaves públicas (JWKS) e certificados mTLS.

---

## Z. Registros de Decisão Arquitetural (ADRs)

Abaixo estão as decisões formais que fundamentam a arquitetura do Huginn.

| ID | Título | Impacto neste Componente |
| :--- | :--- | :--- |
| **[ADR-01]** | **Statelessness Puro** | Define que o Huginn não pode ter estado local, exigindo externalização para o Sidecar. |
| **[ADR-02]** | **Sidecar Pattern** | Estabelece o modelo de simbiose com o Yggdrasil para I/O e persistência. |
| **[ADR-03]** | **Aggregated Context** | Otimiza a busca de dados em uma única chamada RPC para reduzir latência. |
| **[ADR-04]** | **Event Sourcing** | Define o modelo de escrita (Append-Only) que o Huginn deve usar. |
| **[ADR-06]** | **Ghost Transactions** | Define o protocolo de tratamento para respostas tardias de adquirentes. |
| **[ADR-07]** | **Blind Reversal** | Estabelece o mecanismo de estorno sem consulta ao banco em caso de failover. |
| **[ADR-08]** | **Stand-in Processing (SiP)** | Define o comportamento de contingência offline e recuperação. |
| **[ADR-09]** | **Bulkhead de Conectores** | Impõe a separação física (Pods) entre o Huginn e os Conectores ISO8583. |
