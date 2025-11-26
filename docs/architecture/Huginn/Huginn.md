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

## 4.2 Fluxos de Reversão

### 4.2.1 Cancelamento Administrativo (Merchant-Initiated)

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

#### 4.2.2 Reversão Técnica (Solicitada pelo PDV)

Diferente do cancelamento administrativo (que é uma decisão de negócio), a reversão técnica é um saneamento de erro. O Huginn recebe o comando de reversão segundos após a aprovação.

- **Validação de Origem**: O Huginn deve validar se o `device_id` que pede a reversão é o mesmo que originou a venda (Anti-Fraude).
- **Reason Codes**: É vital armazenar o motivo (`PRINTER_ERROR`, `APP_CRASH`) para relatórios de qualidade dos terminais.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn SDK
    participant Huginn as 🐦 Huginn
    participant Sidecar as 🧭 Sidecar
    participant Connector as 🔌 ISO Connector
    participant Acquirer as 🏛️ Adquirente

    Note over SDK, Huginn: App reporta falha técnica local
    SDK->>Huginn: Reverse(PayID, Reason="PRINTER_FAIL")

    Huginn->>Sidecar: GetProjection(PayID)
    Sidecar-->>Huginn: State: AUTHORIZED (Fresh)

    Note over Huginn: Validações de Segurança
    Huginn->>Huginn: Assert(Request.DeviceID == State.DeviceID)

    alt Dispositivo Diferente (Tentativa de Ataque?)
        Huginn--xSDK: 403 Forbidden (Device Mismatch)
    else Dispositivo Válido
        Huginn->>Connector: Send Reversal (0400)
        Connector->>Acquirer: 0400 Reversal Request (Reason: Terminal Error)
        
        Acquirer-->>Connector: 0410 Approved
        Connector-->>Huginn: Success
        
        Huginn->>Sidecar: Publish(REVERSED_TECHNICAL, Reason="PRINTER_FAIL")
        Huginn-->>SDK: 200 OK (Desfeita)
    end
```

### 4.3 Failover e Transações Órfãs (Blind Reversal)

**Problema**: Se a UBC-01 sofre um crash total logo após o envio da autorização, o SDK fica sem resposta. Seguindo sua lógica de resiliência, o SDK migra para a UBC-02 solicitando o cancelamento para garantir que o cliente não seja cobrado. O desafio é: A UBC-02 não tem acesso ao banco de dados da UBC-01 (dados quentes não são replicados sincronicamente entre células) e, portanto, não sabe se a venda existiu.

**Solução (Blind Reversal)**: Adotamos o protocolo de Confiança Criptográfica:

- **Trust (Confiança)**: A UBC-02 recebe o pedido. Ela não consulta o banco. Ela valida a Assinatura Digital do Token/Payload enviado pelo SDK (garantido pelo mTLS do Svalinn). Se a assinatura é válida, o sistema assume que o pedido é legítimo.
- **Act (Ação)**: O Huginn da UBC-02 envia um comando de Cancelamento (0400) para o Adquirente "às cegas".

  - **Cenário A**: Se a venda existiu na Adquirente, ela é estornada.
  - **Cenário B**: Se a venda nunca chegou na Adquirente, ela responde "Transação Inexistente", e o fluxo encerra sem prejuízo.
  - **Converge (Convergência)**: A UBC-02 grava o evento GHOST_REVERSED. Futuramente, processos de conciliação (Data Lake) unificarão os eventos da UBC-01 (Autorização) e UBC-02 (Estorno), zerando o saldo.

#### 4.3.1 Diagrama de Sequência: Blind Reversal (Cross-Cell)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn SDK
    participant UBC1 as 💀 UBC-01 (Offline)
    participant UBC2 as 🚑 UBC-02 (Failover)
    participant Acquirer as 🏛️ Adquirente

    Note over SDK, UBC1: Tentativa de Venda falha (Crash/Timeout)
    SDK->>UBC1: Authorize(...)
    UBC1--xSDK: (Sem Resposta / Connection Refused)

    Note over SDK: Lógica de Failover (Muninn)
    SDK->>SDK: Select(UBC-02)
    
    Note over SDK, UBC2: SDK pede socorro à Célula vizinha
    SDK->>UBC2: Cancel(PaymentID, SignedToken)
    
    Note over UBC2: 1. TRUST (Validação Stateless)
    UBC2->>UBC2: VerifySignature(Token)
    Note right of UBC2: "Não tenho os dados da UBC-01,<br/>mas a assinatura do SDK é válida."
    
    Note over UBC2, Acquirer: 2. ACT (Estorno às Cegas)
    UBC2->>Acquirer: 0400 Reversal Request
    
    alt Venda existia no Adquirente
        Acquirer-->>UBC2: 0410 Reversal Approved
        UBC2->>UBC2: Publish(GHOST_REVERSED)
        UBC2-->>SDK: 200 OK (Estornada)
    else Venda nunca chegou lá
        Acquirer-->>UBC2: 0410 Error (Not Found)
        UBC2-->>SDK: 200 OK (Já estava cancelada)
    end
    
    Note over UBC2: 3. CONVERGE
    Note right of UBC2: Evento gravado para conciliação futura.
```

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
