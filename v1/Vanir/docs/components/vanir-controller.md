---
id: vanir-controller
title: Vanir Controller (Outbox Worker)
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack:
  [
    "Java 21",
    "Debezium 2.5.x (Embedded Engine)",
    "RabbitMQ 3.13.x (AMQP 0-9-1)",
  ]
<!-- ENRICHED: Added specific version to Debezium (2.5.x) and RabbitMQ with AMQP protocol -->
domain: MasterData-Controller
owners: ["Bifrost Core Team"]
status: Final
---

## 1. Visão Geral

**Vanir Controller** implementa o **Transactional Outbox Pattern**. Ele garante
que cada mudança de banco de dados resulte em exatamente um evento de
integração, garantindo entrega "At-Least-Once" sem transações distribuídas
(2PC).

## 2. Arquitetura Interna

<!-- FIXED: Section numbering corrected from duplicate "## 1" to "## 2" -->

### 2.1 Visão Modular

<!-- FIXED: Corrected diagram label from "Go" to "Java" per tech_stack -->

```mermaid
graph TD
    subgraph Vanir_Controller ["Vanir Controller (Java)"]

        CDC["CDC Engine (Debezium)"]
        Filter[Event Filter]
        Publisher[Event Publisher]

        CDC -- "Tail WAL" --> Yugabyte[YugabyteDB WAL]
        CDC -- "Change Record" --> Filter
        Filter -- "Domain Event" --> Publisher
        Publisher --> Rabbit["RabbitMQ (Events)"]
    end
```

### 2.2 Lógica do Loop

<!-- FIXED: Section numbering updated from 1.2 to 2.2 -->

1. **Tail**: Conecta ao Replication Slot do YugabyteDB (CDC).
2. **Decode**: Faz o parse da entrada WAL (Protobuf).
3. **Filter**: Ignora tabelas internas, foca em `merchants`, `terminals`.
4. **Transform**: Converte DB Row -> CloudEvent JSON.
5. **Publish**: Empurra para exchange `bifrost.masterdata.events`.

---

## 3. Coordenador de Replicação

### 3.1 Sincronização de Stamp

Além de publicar eventos, o Controller garante consistência de dados entre
Stamps.

**Processo:**

1. Ouve `stamp.provisioned` (do Sindri).
2. Dispara `InitialSync`:
   - Dump da tabela `merchants` para CSV.
   - Upload para S3.
   - Instrui novo Stamp a fazer `Import(CSV)`.

---

## 4. Configuração

| Variável             | Tipo   | Padrão         | Descrição             |
| :------------------- | :----- | :------------- | :-------------------- |
| `CDC_SLOT_NAME`      | String | `vanir_outbox` | Slot de Replicação Pg |
| `PUBLISH_BATCH_SIZE` | Int    | `100`          | Eventos por lote      |

---

## 5. Observabilidade

| Nome da Métrica                | Tipo    | Descrição               |
| :----------------------------- | :------ | :---------------------- |
| `vanir_cdc_lag_seconds`        | Gauge   | Lag de replicação do DB |
| `vanir_events_published_total` | Counter | Total eventos emitidos  |

---

## 6. Segurança

<!-- REFACTORED: Added missing Segurança section per Golden Template -->

| Aspecto             | Implementação                                       |
| :------------------ | :-------------------------------------------------- |
| **Autenticação**    | mTLS (TLS 1.3 / RFC 8446) para RabbitMQ             |
| **CDC Credentials** | Credenciais do Replication Slot via Vault           |
| **Event Signing**   | Eventos assinados com CloudEvents 1.0 Specification |

---

## 7. Resiliência

<!-- REFACTORED: Added missing Resiliência section per Golden Template -->

| Padrão                | Implementação                                 |
| :-------------------- | :-------------------------------------------- |
| **Reconnect**         | Auto-reconexão ao WAL com backoff exponencial |
| **Checkpointing**     | LSN salvo a cada batch para recuperação       |
| **Publisher Confirm** | RabbitMQ Publisher Confirms habilitado        |
| **Graceful Shutdown** | Completa batch atual antes de desligar        |

---

## 8. Dependências Explícitas

<!-- REFACTORED: Added missing Dependências section per Golden Template -->

| Dependência    | Tipo      | Criticidade | Impacto da Falha                       |
| :------------- | :-------- | :---------- | :------------------------------------- |
| **YugabyteDB** | CDC       | Crítica     | Eventos param de ser capturados        |
| **RabbitMQ**   | Messaging | Crítica     | Eventos não são propagados para Stamps |
| **S3**         | Storage   | Baixa       | InitialSync para novos Stamps falha    |
