---
id: bifrost-platform
title: Huginn
type: Solution-Architecture
version: 2.1.0 (Zero-Latency)
compatibility: [ "yggdrasil-v2.1", "muninn-v2.1" ]
tech_stack: [ "Go 1.21", "gRPC", "ISO8583", "Kubernetes" ]
domain: Payments-PaaS
owners: [ "Bifrost Platform Team" ]
status: Draft
---

# 🐦 Huginn

**Tipo:** Documento de Componente de Software
**Versão:** 2.1.0 (Zero-Latency)
**Dependência:** Yggdrasil Sidecar (Localhost)
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Huginn** | O "Pensamento". Orquestrador de pagamentos stateless. |
| **Sidecar** | Proxy de dados local que resolve cache e persistência. |
| **Blind Reversal** | Técnica de estornar uma transação baseada na prova criptográfica do cliente, sem consultar o banco de dados (que pode estar offline). |
| **Ghost Transaction** | Transação que deu timeout lógico (cliente foi embora), mas foi aprovada tardiamente pela adquirente. Exige estorno automático. |
| **Context Deadline** | Tempo limite de negócio (ex: 15s) para o Huginn desistir da transação, independente do socket TCP. |
| **Bulkhead** | Padrão de isolamento onde falhas em um componente (ex: Conector Cielo) não derrubam o vizinho (Conector Rede). |

---

## 1. Sumário Executivo

O **Huginn** representa o cérebro operacional do Bifrost. É uma unidade de computação estritamente **stateless** projetada para orquestrar fluxos de pagamento.

Nesta versão, o Huginn abandona o acesso remoto a dados. Ele opera em simbiose com o **Yggdrasil Sidecar**, acessando todos os dados necessários via `localhost`, eliminando a latência de rede e a necessidade de caches manuais no código da aplicação.

---

## 2. Stack Tecnológico

| Componente | Tecnologia | Detalhe |
| :--- | :--- | :--- |
| **Runtime** | **Go (Golang) 1.21** | Alta concorrência (Goroutines) e baixo footprint de memória. |
| **Protocolo Interno** | **gRPC / Protobuf** | Comunicação binária eficiente com o Sidecar e Conectores. |
| **Protocolo Externo** | **ISO 8583 / TCP** | Sockets persistentes e multiplexados para adquirentes. |
| **Segurança** | **mTLS / JWT Stateless** | Zero-Trust entre Pods; Validação de Token local via JWKS (sem call-home). |

---

## 3. Arquitetura de Componentes (C4 Level 3)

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

### 3.1 Padrões de Design Aplicados

1. Aggregated Context Fetch: O Huginn faz uma única chamada GetPaymentContext ao Sidecar, que agrega Merchant, Device e Rotas na RAM, evitando "N+1 Requests".
2. Bulkheads (Anteparas): Os Conectores ISO8583 rodam em Pods separados. Se a Cielo travar, o Huginn continua processando Rede e Stone normalmente.
3. Event Sourcing: O Huginn não grava "estado" (UPDATE). Ele grava "fatos" (APPEND AuthorizedEvent). O saldo é uma projeção calculada pelo Sidecar.

## 4. Fluxos de Transação e Resiliência

### 4.1 Autorização de Pagamento (Happy Path)

O foco arquitetural é a baixa latência. O cliente recebe 200 OK assim que o Sidecar aceita o evento (202 Accepted), sem esperar a escrita síncrona no disco global (Write-Behind).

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
        Sidecar-->>Huginn: Contexto
        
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

### 4.2 Gestão de Latência e "Ghost Transactions"

O mercado financeiro tem timeouts físicos longos (30s), mas a UX exige respostas rápidas (15s). Adotamos o padrão **"Reactive Sync with Late Reversal"**.

- **Cenário**: O Huginn desiste aos 15s (Timeout de Negócio) e libera o cliente. A Adquirente responde "Aprovado" aos 25s.
- **Solução**: O Conector detecta que o pai (Huginn) já morreu, assume a orfandade e dispara um Estorno Automático (Void) imediato para não cobrar o cliente indevidamente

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

## 4.3 Failover e Transações Órfãs (Blind Reversal)

**Problema**: Se a UBC-01 morre totalmente (crash), o SDK migra para a UBC-02 pedindo cancelamento. A UBC-02 não tem acesso aos dados da UBC-01 (Offline).

**Solução (Blind Reversal)**:

1. Trust: A UBC-02 valida a assinatura criptográfica do Token do SDK.
2. Act: Se válido, o Conector envia o estorno para a Adquirente às cegas.
3. Converge: O evento de estorno é gravado. Quando a UBC-01 voltar, o saldo final será corrigido (Compra + Estorno = 0).

>Nota: Este fluxo é acionado automaticamente quando o Muninn SDK executa sua lógica de Failover (ver Muninn.md Sec 3.2) e redireciona uma transação órfã para esta Célula de Contingência.

## 5. Modo Offline (Stand-in Processing - SiP)

O mecanismo de sobrevivência gerenciado pelo Sidecar. Se o banco global cair, o Sidecar grava no disco local (PVC).

### 5.1 Máquina de Estados SiP

|Estado Atual|Gatilho|Ação|
|---|---|---|
|HEALTHY|db_error > 3|Abre Circuit Breaker. Entra em DEGRADED.|
|DEGRADED|Requisição de Venda|Grava no PVC (Criptografado). Retorna 202.|
|DEGRADED|probe_success|Fecha Circuit Breaker. Entra em DRAINING.|
|DRAINING|Background Worker|Lê do PVC -> Insere no Banco (Rate Limited).|

## 5.2 Configurações de Tuning (Draining Process)

Variáveis para controlar a agressividade da recuperação sem derrubar o banco.

|Variável|Valor Recomendado|Impacto|
|---|---|---|
|DRAIN_RATE_LIMIT_RPS|10 req/s|Protege o banco contra Thundering Herd.|
|DRAIN_BATCH_SIZE|50 registros|Controla consumo de RAM do Sidecar.|
|MAX_CPU_THRESHOLD|70%|Pausa a drenagem se o tráfego vivo subir muito.|

## Anexo A: Implementação de Referência (Go Patterns)

### A.1 Late Reversal (Context vs Socket)

```go
// O 'select' aguarda quem chegar primeiro: a resposta ou o timeout.
select {
case isoResponse := <-responseChan:
    return s.processSuccess(isoResponse), nil

case <-ctx.Done():
    // Timeout de Negócio! Lança monitoramento de Ghost em background
    go s.handleGhostTransaction(responseChan, req)
    return nil, status.Error(codes.DeadlineExceeded, "Timeout 15s")
}
```

### A.2 Worker de Drenagem (Rate Limiting)

```go
// Pseudo-código do Worker
func StartDrainWorker() {
    for {
        if System.CpuUsage() > 70% {
            time.Sleep(2 * time.Second) // Pausa para priorizar tráfego vivo
            continue
        }
        batch := DiskBuffer.ReadNext(50)
        Database.Insert(batch) // Respeitando Rate Limit
        time.Sleep(100 * time.Millisecond)
    }
}
```

## Y. Dependências Explícitas

- Yggdrasil Sidecar: Obrigatório em todo Pod Huginn.
- Conectores (Sidecars de Rede): Obrigatórios para falar com Adquirentes.
- Keycloak: Para validação de JWTs.
