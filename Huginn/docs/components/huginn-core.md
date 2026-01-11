---
id: huginn-core
title: Huginn Core
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["huginn-v3.0", "yggdrasil-v3.0", "vanir-v3.0", "svalinn-v3.0"]
tech_stack:
  ["Java 21", "Quarkus 3.x", "gRPC", "Protobuf", "LuaJIT", "Wasmer (Wasm)"]
domain: Payments-Core
owners: ["Bifrost Platform Team"]
status: Draft
---

# Huginn Core

## 1. Papel e Responsabilidade

O **Huginn Core** é o **Orquestrador Central de Pagamentos** (Core Orchestrator) da plataforma Bifrost. Na arquitetura 3.0, ele evoluiu para um **Executor de Contratos Inteligentes (Smart Contract Executor)**.

Em vez de conter regras hardcoded, o Huginn Core baixa e executa **Scripts de Regras (Contracts)** assinados pela engenharia e armazenados no Yggdrasil Ledger.

### 1.1 Responsabilidades Principais

| Responsabilidade                | Descrição                                                  |
| :------------------------------ | :--------------------------------------------------------- |
| **Orquestração de Transações**  | Coordena autorização, captura, cancelamento e estorno      |
| **Execução de Smart Contracts** | Roda scripts Lua/Wasm para decisões de negócio             |
| **Roteamento Inteligente**      | Decide para qual adquirente enviar (Cielo, Rede, Stone)    |
| **Gestão de Timeouts**          | Context Deadline de 15s, tratamento de Ghost Transactions  |
| **Validação de Contratos**      | Verifica assinatura criptográfica antes de executar regras |

### 1.2 Design Principles

1. **Statelessness Puro**: O Core não guarda estado. Toda persistência é delegada ao Yggdrasil Sidecar.
2. **Code-as-Data**: Lógica de negócio é dado armazenado no Ledger.
3. **Signed Execution**: Recusa executar código sem assinatura válida do Svalinn.
4. **Determinismo**: Dado a mesma entrada e contrato, resultado é reproduzível.

---

## 2. Arquitetura

### 2.1 Diagrama de Containers

```mermaid
C4Container
    title Huginn Core - Arquitetura Interna

    Container_Boundary(pod, "Kubernetes Pod: Huginn-Core") {
        Container(core, "Huginn Core", "Java 21 / gRPC", "Orquestrador stateless")
        Container(vm, "Contract VM", "LuaJIT / Wasmer", "Sandbox de execução")
        Container(sidecar, "Yggdrasil Sidecar", "Java 21 / gRPC", "Data Plane local")
    }

    Container_Ext(gateway, "Huginn Gateway", "Java 21 / gRPC", "Ingress mTLS")
    Container_Ext(conn_cielo, "Connector Cielo", "Java 21 / ISO8583", "Bulkhead")
    Container_Ext(conn_rede, "Connector Rede", "Java 21 / ISO8583", "Bulkhead")

    Rel(gateway, core, "Authorize", "gRPC")
    Rel(core, sidecar, "GetContext/Save", "gRPC localhost")
    Rel(core, vm, "Execute", "In-process")
    Rel(core, conn_cielo, "Route", "gRPC")
    Rel(core, conn_rede, "Route", "gRPC")
```

### 2.2 Deployment

| Nome Técnico  | Tipo        | Stack          | Responsabilidade                              |
| :------------ | :---------- | :------------- | :-------------------------------------------- |
| `huginn-core` | StatefulSet | Java 21 / gRPC | Orquestrador de regras de negócio. Stateless. |

---

## 3. Interfaces

### 3.1 APIs Expostas (gRPC)

```protobuf
service PaymentService {
  rpc Authorize (AuthorizeRequest) returns (AuthorizeResponse);
  rpc Capture (CaptureRequest) returns (CaptureResponse);
  rpc Cancel (CancelRequest) returns (CancelResponse);
  rpc Refund (RefundRequest) returns (RefundResponse);
}

message AuthorizeRequest {
  string merchant_id = 1;
  int64 amount_cents = 2;
  string currency = 3;
  PaymentMethod method = 4;
  int32 installments = 5;
  string card_token = 7;
  map<string, string> security_context = 10;
}

message AuthorizeResponse {
  enum Status { APPROVED = 0; DECLINED = 1; ERROR = 2; }
  Status status = 1;
  string authorization_code = 2;
  string response_message = 3;
}
```

### 3.2 Serviços Consumidos (Sidecar)

```protobuf
service SidecarService {
  rpc GetPaymentContext (GetPaymentContextRequest) returns (PaymentContextResponse);
  rpc LoadContract (LoadContractRequest) returns (ContractResponse);
  rpc AppendEvent (AppendEventRequest) returns (AppendEventResponse);
}
```

### 3.3 Eventos Produzidos

| Evento               | Exchange           | Descrição                   |
| :------------------- | :----------------- | :-------------------------- |
| `payment.authorized` | `bifrost.payments` | Transação autorizada        |
| `payment.captured`   | `bifrost.payments` | Transação capturada         |
| `payment.cancelled`  | `bifrost.payments` | Transação cancelada         |
| `ghost.reversed`     | `bifrost.payments` | Ghost transaction estornada |

---

## 4. Fluxos Principais

### 4.1 Autorização com Smart Contract

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Gateway as 🚪 Gateway
    participant Core as 🐦 Core
    participant VM as 📜 Contract VM
    participant Sidecar as 🧭 Sidecar
    participant Conn as 🔌 Connector

    SDK->>Gateway: POST /authorize (mTLS)
    Gateway->>Core: gRPC Authorize()

    Core->>Sidecar: GetPaymentContext(merchant_id)
    Sidecar-->>Core: Context + Contract

    Core->>Core: VerifySignature(Contract)
    Core->>VM: Execute(Contract, Input)
    VM-->>Core: Intent: Route(Cielo)

    Core->>Conn: Send(ISO8583)
    Conn-->>Core: Response(Approved)

    Core->>Sidecar: AppendEvent(PaymentAuthorized)
    Sidecar-->>Core: ACK

    Core-->>SDK: 200 OK (Approved)
```

### 4.2 Ghost Transaction Handling

```mermaid
sequenceDiagram
    autonumber
    participant Core as 🐦 Core
    participant Conn as 🔌 Connector
    participant Acq as 🏛️ Adquirente

    Core->>Conn: gRPC Call (Deadline: 15s)

    Note right of Core: 🕒 Clock at 15s (Expired)
    Core-xConn: CANCEL (Deadline Exceeded)
    Core-->>SDK: HTTP 504 Gateway Timeout

    Note right of Acq: ... Resposta em 25s ...
    Acq-->>Conn: APPROVED (Late)

    rect rgb(255, 230, 230)
        Note right of Conn: ⚠️ GHOST DETECTED
        Conn->>Acq: AUTO-REVERSAL (0400)
        Acq-->>Conn: REVERSAL OK
        Conn->>Core: Publish(GHOST_REVERSED)
    end
```

### 4.3 Blind Reversal (Failover)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Cell1 as 🔥 Cell-01 (Down)
    participant Cell2 as 🚑 Cell-02
    participant Conn as 🔌 Connector

    SDK->>Cell1: POST /authorize
    Cell1--xSDK: 500 (Crash)

    SDK->>Cell2: POST /reverse (Blind Token)
    Cell2->>Cell2: VerifySignature(Token)
    Cell2->>Conn: Send Reversal (Blind)
    Conn-->>Cell2: Reversal OK
    Cell2-->>SDK: 200 OK (Estornado)
```

---

## 5. Smart Contracts

### 5.1 Formato de Contrato

| Tipo     | Formato     | Casos de Uso                        | Limite             |
| :------- | :---------- | :---------------------------------- | :----------------- |
| **Lua**  | Script Text | Roteamento, validações simples      | 10ms CPU, 1MB RAM  |
| **Wasm** | Binary      | Anti-fraude, ML, cálculos complexos | 50ms CPU, 10MB RAM |

### 5.2 Estrutura

```protobuf
message SmartContract {
  string contract_id = 1;      // Ex: "route-v1.5.0"
  string version = 2;          // SemVer
  ContractType type = 3;       // LUA, WASM
  bytes code = 4;              // Script ou bytecode
  bytes signature = 5;         // Ed25519
  string signer_id = 6;        // SPIFFE ID
  Limits limits = 8;
}
```

### 5.3 Sandbox de Execução

1. **Isolamento de Memória**: Cada execução tem memória isolada
2. **Timeout Enforcement**: CPU time limitado
3. **No Network Access**: Contratos não fazem I/O de rede
4. **Read-Only Context**: Dados são imutáveis

---

## 6. Configuração

### 6.1 Variáveis de Ambiente

| Variável                 | Descrição                | Valor Padrão     |
| :----------------------- | :----------------------- | :--------------- |
| `CONTEXT_DEADLINE`       | Timeout de transação     | `15s`            |
| `CONTRACT_MAX_CPU_MS`    | CPU limit para contratos | `50`             |
| `CONTRACT_MAX_MEMORY_MB` | Memória limit            | `10`             |
| `SIDECAR_HOST`           | Host do Sidecar          | `localhost:9090` |
| `GHOST_REVERSAL_ENABLED` | Ativa auto-reversal      | `true`           |

---

## 7. Dependências

```mermaid
graph TD
    HuginnCore[🐦 Huginn Core] --> Sidecar[🧭 Yggdrasil Sidecar]
    HuginnCore --> Gateway[🚪 Huginn Gateway]
    HuginnCore --> Connectors[🔌 Connectors]

    Sidecar --> YugabyteDB[(🐘 YugabyteDB)]
    Sidecar --> Dragonfly[(🔴 Dragonfly)]

    Connectors --> Cielo[🏛️ Cielo]
    Connectors --> Rede[🏛️ Rede]
    Connectors --> Stone[🏛️ Stone]
```

| Dependência            | Criticidade | Mitigação            |
| :--------------------- | :---------- | :------------------- |
| Yggdrasil Sidecar      | **Crítica** | Crash Loop até subir |
| Connectors             | **Alta**    | Circuit Breaker      |
| Svalinn (Validator ID) | **Crítica** | SiP Buffer           |

---

## 8. Observabilidade

### 8.1 Métricas

| Métrica                                | Tipo      | Descrição                      |
| :------------------------------------- | :-------- | :----------------------------- |
| `huginn_authorization_total`           | Counter   | Total de autorizações          |
| `huginn_authorization_latency_seconds` | Histogram | Latência (p50, p95, p99)       |
| `huginn_ghost_transactions_total`      | Counter   | Ghost transactions detectadas  |
| `huginn_contract_execution_time_ms`    | Histogram | Tempo de execução de contratos |
| `huginn_sip_trigger_count`             | Counter   | Ativações do modo SiP          |

### 8.2 Logs

Campos padronizados:

- `trace_id`, `span_id`
- `merchant_id`, `transaction_id`
- `contract_id`, `contract_version`
- `acquirer`, `response_code`

---

## 9. Referências

- [Huginn.md](../Huginn.md) - Documento principal do sistema
- [yggdrasil-sidecar.md](../../../Yggdrasil/docs/components/yggdrasil-sidecar.md) - Data Plane
- [Svalinn.md](../../../Svalinn/docs/Svalinn.md) - PKI e Identity
