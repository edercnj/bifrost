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

### 4.1 Estratégia de Autorização (Zero-Latency & Write-Behind)

Este fluxo descreve a orquestração de pagamentos com foco em latência mínima e tratamento de inconsistências temporais.

**Happy Path (Write-Behind):** Para garantir uma experiência de usuário fluida (sub-200ms), o sistema desacopla a resposta do cliente da persistência global.

**Confirmação Otimista:** O Huginn retorna 200 OK ao SDK imediatamente após o Sidecar confirmar o recebimento e validação do evento (202 Accepted).

**Persistência Assíncrona:** O Sidecar se encarrega de persistir o evento no Journal Global (YugabyteDB) em segundo plano. Graças ao buffer local do Sidecar, o risco de perda de dados é mitigado mesmo sem a escrita síncrona no disco remoto.

**Gestão de Latência e "Ghost Transactions":** Existe uma discrepância entre o timeout de UX (15s) e o timeout físico das redes de adquirência (30s). Para resolver isso, adotamos o padrão "Reactive Sync with Late Reversal".

- *O Cenário de "Limbo":* Se a adquirente não responder em 15s, o Huginn encerra o contexto da requisição (Context Deadline Exceeded) e libera o cliente com um erro de Timeout (504 Gateway Timeout).
- *A Solução (Orfandade Gerenciada):* O Conector, rodando em processo isolado, detecta que o orquestrador (Huginn) encerrou a escuta. Ele mantém a conexão ISO aberta. Se a resposta "Aprovada" chegar tardiamente (ex: aos 25s), o Conector dispara imediatamente um Estorno Automático (Void), garantindo que o cliente não seja cobrado por uma transação que a UI reportou como falha.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Ingress as 🛡️ Sidecar (Ingress)
    participant Huginn as 🐦 Huginn Logic
    participant DB as 🐘 YugabyteDB
    participant Connector as 🔌 ISO Connector
    participant Acquirer as 🏛️ Adquirente

    SDK->>Ingress: POST /authorize
    Ingress->>Huginn: gRPC (Ctx Deadline: 15s)
    
    Huginn->>Connector: Send ISO Msg
    Connector->>Acquirer: 0200 Authorization Request
    
    alt Cenário A: Sucesso Rápido (<15s)
        Acquirer-->>Connector: 0210 Approved (00)
        Connector-->>Huginn: Response OK
        Huginn->>Ingress: Publish(AUTHORIZED)
        Ingress->>DB: INSERT Journal
        Ingress-->>SDK: 200 OK (Approved)

    else Cenário B: Negada Rápida (<15s)
        Acquirer-->>Connector: 0210 Declined (51)
        Connector-->>Huginn: Response Denied
        Huginn->>Ingress: Publish(DENIED)
        Ingress-->>SDK: 200 OK (Denied Payload)
        
    else Cenário C: Timeout (Ghost Transaction)
        Note over Huginn: 🕒 15s Expirado
        Huginn--xIngress: Cancel Context
        Ingress--xSDK: 504 Gateway Timeout
        
        Note right of Connector: Conector detecta orfandade.<br/>Espera Adquirente responder (Late Response).
        Acquirer-->>Connector: 0210 Approved (Tarde demais)
        
        rect rgb(255, 230, 230)
            Note over Connector: ⚠️ Auto-Reversal Trigger
            Connector->>Acquirer: 0400 Reversal Request
            Acquirer-->>Connector: 0410 Reversal OK
            Connector->>Ingress: Publish(GHOST_REVERSED)
        end
    end
```

### 4.2 Cancelamento Administrativo (Merchant-Initiated)

Este fluxo descreve o processo iniciado pelo Lojista para estornar uma venda previamente aprovada.

**Sincronismo com Adquirente (Confirm-First):** Diferente da autorização (onde priorizamos a velocidade), o cancelamento prioriza a certeza. O Huginn aguarda a confirmação explícita do Adquirente antes de retornar 200 OK ao SDK. Isso previne "Falsos Cancelamentos" onde o App informa sucesso, mas o banco recusa a operação. A persistência no YugabyteDB continua sendo assíncrona (Write-Behind) via Sidecar para não penalizar a latência.

**Imutabilidade (Terminal State):** O cancelamento é uma operação terminal e irreversível.

- **Sem "Undo":** Uma vez que o Adquirente aprova o estorno (Message Type 0410), a transação é finalizada. Não existe fluxo técnico de "Desfazimento de Cancelamento" (Un-void).
- **Timeout de Cancelamento:** Se houver timeout (15s) durante o pedido de cancelamento, o estado permanece Indeterminado. O SDK deve instruir o usuário a consultar o extrato ou tentar novamente, pois o sistema não pode assumir automaticamente que cancelou sem a prova do Adquirente.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Huginn as 🐦 Huginn
    participant Sidecar as 🧭 Sidecar
    participant Connector as 🔌 ISO Connector
    participant Acquirer as 🏛️ Adquirente

    SDK->>Huginn: Cancel(PaymentID)
    
    Note over Huginn: 1. Reconstrói Estado
    Huginn->>Sidecar: GetProjection(PaymentID)
    Sidecar-->>Huginn: State: AUTHORIZED (Pode cancelar)
    
    alt Estado Inválido (Ex: Já estornada)
        Huginn--xSDK: 409 Conflict
    else Estado Válido
        Huginn->>Connector: Reverse Transaction
        Connector->>Acquirer: 0400 Reversal Request (Void)
        
        alt Sucesso Adquirente
            Acquirer-->>Connector: 0410 Approved
            Connector-->>Huginn: OK
            Huginn->>Sidecar: Publish(CANCELED_BY_MERCHANT)
            Huginn-->>SDK: 200 OK
        else Timeout/Erro Adquirente
            Note right of Connector: Adquirente fora do ar?
            Connector--xHuginn: Error / Timeout
            Huginn->>Sidecar: Publish(CANCELLATION_FAILED)
            Huginn--xSDK: 502 Bad Gateway
            Note right of Huginn: Merchant deve tentar novamente.
        end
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
