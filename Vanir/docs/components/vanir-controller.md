---
id: vanir-controller
title: Vanir Controller (Outbox Worker)
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack: ["Go 1.22", "Debezium Engine", "RabbitMQ"]
domain: MasterData-Controller
owners: ["Bifrost Core Team"]
status: Final
---

# Vanir Controller

**Vanir Controller** implementa o **Transactional Outbox Pattern**. Ele garante que cada mudança de banco de dados resulte em exatamente um evento de integração, garantindo entrega "At-Least-Once" sem transações distribuídas (2PC).

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Vanir_Controller ["Vanir Controller (Go)"]
        CDC["CDC Engine (Debezium)"]
        Filter[Event Filter]
        Publisher[Event Publisher]

        CDC -- "Tail WAL" --> Yugabyte[YugabyteDB WAL]
        CDC -- "Change Record" --> Filter
        Filter -- "Domain Event" --> Publisher
        Publisher --> Rabbit["RabbitMQ (Events)"]
    end
```

### 1.2 Lógica do Loop

1. **Tail**: Conecta ao Replication Slot do YugabyteDB (CDC).
2. **Decode**: Faz o parse da entrada WAL (Protobuf).
3. **Filter**: Ignora tabelas internas, foca em `merchants`, `terminals`.
4. **Transform**: Converte DB Row -> CloudEvent JSON.
5. **Publish**: Empurra para exchange `bifrost.masterdata.events`.

---

## 2. Coordenador de Replicação

### 2.1 Sincronização de Stamp

Além de publicar eventos, o Controller garante consistência de dados entre Stamps.

**Processo:**

1. Ouve `stamp.provisioned` (do Sindri).
2. Dispara `InitialSync`:
   - Dump da tabela `merchants` para CSV.
   - Upload para S3.
   - Instrui novo Stamp a fazer `Import(CSV)`.

---

## 3. Configuração

| Variável             | Tipo   | Padrão         | Descrição             |
| :------------------- | :----- | :------------- | :-------------------- |
| `CDC_SLOT_NAME`      | String | `vanir_outbox` | Slot de Replicação Pg |
| `PUBLISH_BATCH_SIZE` | Int    | `100`          | Eventos por lote      |

---

## 4. Observabilidade

| Nome da Métrica                | Tipo    | Descrição               |
| :----------------------------- | :------ | :---------------------- |
| `vanir_cdc_lag_seconds`        | Gauge   | Lag de replicação do DB |
| `vanir_events_published_total` | Counter | Total eventos emitidos  |
