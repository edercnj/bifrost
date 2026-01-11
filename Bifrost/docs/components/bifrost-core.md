---
id: bifrost-core
title: Bifrost Core
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["bifrost-v3.0", "huginn-v3.0", "yggdrasil-v3.0", "vanir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "gRPC/Protobuf", "Kubernetes 1.29+"]
domain: Platform-Core
owners: ["Bifrost Core Team"]
status: Draft
---

# Bifrost Core

## 1. Papel e Responsabilidade

O **Bifrost Core** é a abstração conceitual que representa o conjunto integrado de componentes que formam o núcleo da plataforma de pagamentos. Diferente de um microsserviço específico, o "Core" é a união orquestrada de:

- **Huginn** (Orquestrador de Transações)
- **Yggdrasil Sidecar** (Data Plane)
- **Vanir** (Master Data)
- **Svalinn** (Segurança/mTLS)
- **Heimdall** (Discovery)

### 1.1 Responsabilidades Principais

| Responsabilidade               | Descrição                                                              |
| :----------------------------- | :--------------------------------------------------------------------- |
| **Orquestração de Pagamentos** | Coordena o fluxo de autorização, captura, cancelamento e estorno       |
| **Gestão de Identidade**       | Emissão e validação de certificados mTLS para dispositivos e workloads |
| **Roteamento Inteligente**     | CSLB (Client-Side Load Balancing) via Muninn SDK                       |
| **Persistência Verificável**   | Event sourcing com provas criptográficas (Merkle)                      |
| **Resiliência Autônoma**       | Survival Units com Stand-in Processing                                 |

---

## 2. Arquitetura (Visão de Container)

```mermaid
C4Container
    title Bifrost Core - Arquitetura de Containers

    Person(sdk, "Muninn SDK", "Cliente com CSLB")

    System_Boundary(stamp, "Infrastructure Stamp (Região)") {
        Container(gateway, "Ingress / Cell Gateway", "Envoy/gRPC", "Termina mTLS e encaminha para Huginn")
        Container(huginn, "Huginn Core", "Java 21 / gRPC", "Orquestração de pagamentos; stateless")
        Container(sidecar, "Yggdrasil Sidecar", "Java 21 / gRPC", "Data Plane local; cache L1; SiP buffer")
        ContainerDb(dragonfly, "Dragonfly", "In-Memory", "Cache L2 e projeções")
        ContainerDb(yugabyte, "YugabyteDB Regional", "YSQL", "Journal / Event Store")
    }

    System_Boundary(mgmt, "Stamp-MGMT (Control Plane)") {
        Container(vanir, "Vanir", "Java 21 / Quarkus", "Master Data Hub")
        Container(heimdall, "Heimdall", "Java 21 / Quarkus", "Discovery Service")
        Container(svalinn, "Svalinn", "Java 21 / Quarkus", "PKI / mTLS Authority")
    }

    Rel(sdk, gateway, "Transações mTLS", "HTTP/2 + Protobuf")
    Rel(gateway, huginn, "Roteia", "gRPC")
    Rel(huginn, sidecar, "I/O de Dados", "gRPC localhost")
    Rel(sidecar, yugabyte, "Read/Write", "YSQL")
    Rel(sidecar, dragonfly, "Cache", "RESP")
```

---

## 3. Interfaces

### 3.1 APIs Expostas

| Endpoint     | Protocolo     | Descrição                |
| :----------- | :------------ | :----------------------- |
| `/authorize` | gRPC/Protobuf | Autorização de transação |
| `/capture`   | gRPC/Protobuf | Captura de transação     |
| `/cancel`    | gRPC/Protobuf | Cancelamento/Estorno     |
| `/refund`    | gRPC/Protobuf | Devolução parcial/total  |

### 3.2 Eventos Produzidos

| Evento               | Exchange           | Descrição            |
| :------------------- | :----------------- | :------------------- |
| `payment.authorized` | `bifrost.payments` | Transação autorizada |
| `payment.captured`   | `bifrost.payments` | Transação capturada  |
| `payment.cancelled`  | `bifrost.payments` | Transação cancelada  |
| `payment.refunded`   | `bifrost.payments` | Transação estornada  |

### 3.3 Eventos Consumidos

| Evento                | Origem   | Descrição                    |
| :-------------------- | :------- | :--------------------------- |
| `merchant.created`    | Vanir    | Novo merchant cadastrado     |
| `merchant.suspended`  | Vanir    | Merchant suspenso            |
| `certificate.revoked` | Svalinn  | Certificado revogado         |
| `topology.updated`    | Heimdall | Mapa de topologia atualizado |

---

## 4. Fluxos Principais

### 4.1 Fluxo de Autorização

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn SDK
    participant Gateway as 🚪 Gateway
    participant Huginn as 🐦 Huginn
    participant Sidecar as 🧭 Sidecar
    participant YB as 🐘 YugabyteDB

    SDK->>Gateway: POST /authorize (mTLS)
    Gateway->>Huginn: gRPC Authorize()
    Huginn->>Sidecar: GetContext(merchant_id)
    Sidecar->>YB: SELECT FROM master_data
    YB-->>Sidecar: Context
    Sidecar-->>Huginn: Context
    Huginn->>Huginn: Valida + Executa Regras
    Huginn->>Sidecar: AppendEvent(PaymentAuthorized)
    Sidecar->>YB: INSERT INTO payment_events
    Sidecar-->>Huginn: ACK
    Huginn-->>SDK: 200 OK (Approved)
```

---

## 5. Configuração

### 5.1 Variáveis de Ambiente

| Variável           | Descrição              | Valor Padrão      |
| :----------------- | :--------------------- | :---------------- |
| `BIFROST_STAMP_ID` | Identificador do Stamp | -                 |
| `BIFROST_REGION`   | Região geográfica      | -                 |
| `YUGABYTE_HOST`    | Host do YugabyteDB     | `yugabyte.local`  |
| `DRAGONFLY_HOST`   | Host do cache L2       | `dragonfly.local` |
| `RABBITMQ_HOST`    | Host do message broker | `rabbitmq.local`  |

---

## 6. Dependências

```mermaid
graph TD
    BifrostCore[Bifrost Core] --> Huginn
    BifrostCore --> Yggdrasil[Yggdrasil Sidecar]
    BifrostCore --> Vanir
    BifrostCore --> Svalinn
    BifrostCore --> Heimdall

    Huginn --> YugabyteDB
    Huginn --> Dragonfly
    Huginn --> RabbitMQ

    Yggdrasil --> YugabyteDB
    Yggdrasil --> Dragonfly
```

---

## 7. Observabilidade

### 7.1 Métricas Principais

| Métrica                               | Tipo      | Descrição                              |
| :------------------------------------ | :-------- | :------------------------------------- |
| `bifrost_transactions_total`          | Counter   | Total de transações processadas        |
| `bifrost_transaction_latency_seconds` | Histogram | Latência de transações (p50, p95, p99) |
| `bifrost_errors_total`                | Counter   | Total de erros por tipo                |
| `bifrost_sip_buffer_size`             | Gauge     | Tamanho do buffer SiP                  |

### 7.2 Logs

Logs estruturados em JSON com campos padronizados:

- `trace_id`, `span_id` (W3C Trace Context)
- `merchant_id`, `device_id`, `transaction_id`
- `stamp_id`, `cell_id`

---

## 8. Referências

- [Bifrost.md](../Bifrost.md) - Documento principal da plataforma
- [Huginn.md](../../../Huginn/docs/Huginn.md) - Orquestrador de transações
- [Yggdrasil.md](../../../Yggdrasil/docs/Yggdrasil.md) - Data Platform
- [Vanir.md](../../../Vanir/docs/Vanir.md) - Master Data Hub
