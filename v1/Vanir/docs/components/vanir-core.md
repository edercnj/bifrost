---
id: vanir-core
title: Vanir Core (Command Processor)
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.17.x", "RabbitMQ 3.13.x (AMQP 0-9-1)"]
<!-- ENRICHED: Added specific version to Quarkus (3.17.x) and RabbitMQ with AMQP protocol -->
domain: MasterData-Core
owners: ["Bifrost Core Team"]
status: Final
---

<!-- REFACTORED: Removed duplicate H1 heading, content moved to section intro
-->

**Vanir Core** é o "Cérebro" dos Dados Mestres. Ele é um worker que consome
Comandos (intenções) da API, executa regras de negócio complexas e persiste o
estado canônico.

## 1. Arquitetura Interna

O Core segue a arquitetura **Hexagonal (Ports & Adapters)**.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Vanir_Core ["Vanir Core (Worker)"]
        CmdConsumer[RabbitMQ Consumer]

        subgraph Domain
            Onboarding[Onboarding Service]
            Placement[Placement Service]
            Lifecycle[Lifecycle Service]
        end

        Repo[Merchant Repository]

        CmdConsumer -- "CreateMerchant" --> Onboarding
        Onboarding -- "Calcula Stamp" --> Placement
        Onboarding -- "Persiste" --> Repo
    end

    Repo --> DB[(YugabyteDB Global)]
```

---

## 2. Lógica de Negócio

### 2.1 Onboarding & Placement

Quando um novo lojista entra:

1. **Validação KYB**: Checa CNPJ na Receita Federal (Mock).
2. **Placement (Geo-Sharding)**:
   - Se `Address` é "São Paulo" -> Define `HomeStamp` como `br-se1`.
   - Se `Address` é "Frankfurt" -> Define `HomeStamp` como `eu-central1`.
3. **Persistência**: Grava no Global Store.
4. **Emissão de Evento**: O CDC (Controller) pegará a mudança e replicará para o
   Stamp destino.

### 2.2 Suspensão e Bloqueio (Bulk Revocation)

<!-- DIAGRAM: Added Bulk Revocation sequence diagram per Prompt 2 -->

Mudanças de status (`ACTIVE` -> `SUSPENDED`) disparam revogação automática de
certificados via integração assíncrona com Svalinn.

```mermaid
sequenceDiagram
    autonumber
    participant Operator as Operator
    participant VanirCore as Vanir Core
    participant DB as YugabyteDB
    participant Svalinn as Svalinn PKI
    participant RabbitMQ as RabbitMQ
    participant Stamps as Regional Stamps

    Operator->>VanirCore: SuspendMerchant(merchant_id, reason)
    activate VanirCore

    VanirCore->>VanirCore: Validate Permissions

    VanirCore->>DB: UPDATE status = SUSPENDED
    DB-->>VanirCore: Ack

    Note over VanirCore, Svalinn: Bulk Revocation Phase
    VanirCore->>Svalinn: BulkRevoke(merchant_id)
    activate Svalinn
    Svalinn->>Svalinn: Revoke All Certificates
    Svalinn->>Svalinn: Update CRL
    Svalinn-->>VanirCore: RevocationComplete(count)
    deactivate Svalinn

    Note over VanirCore, Stamps: Event Propagation Phase
    VanirCore->>RabbitMQ: Publish(merchant.suspended)
    RabbitMQ-->>Stamps: Broadcast Event

    Stamps->>Stamps: Invalidate Local Cache
    Stamps->>Stamps: Reject New Transactions

    VanirCore-->>Operator: SuspensionConfirmed
    deactivate VanirCore
```

**Garantias do Processo:**

| Garantia                | Implementação                                     |
| :---------------------- | :------------------------------------------------ |
| Atomicidade             | Transação única no YugabyteDB                     |
| Revogação Completa      | Svalinn revoga todos certificados do Merchant     |
| Propagação Global (P99) | < 5s para todos os Stamps receberem evento        |
| Idempotência            | Operação idempotente via deduplicação de comandos |

---

## 3. Configuração

| Variável         | Tipo   | Padrão   | Descrição             |
| :--------------- | :----- | :------- | :-------------------- |
| `DEFAULT_REGION` | String | `br-se1` | Fallback de Placement |
| `KYB_ENABLED`    | Bool   | `true`   | Validação externa     |

---

## 4. Observabilidade

| Nome da Métrica             | Tipo    | Descrição                   |
| :-------------------------- | :------ | :-------------------------- |
| `vanir_commands_processed`  | Counter | Total de comands (ack/nack) |
| `vanir_placement_decisions` | Counter | Distribuição de regiões     |

---

## 5. Segurança

<!-- REFACTORED: Added missing Segurança section per Golden Template -->

| Aspecto                | Implementação                                        |
| :--------------------- | :--------------------------------------------------- |
| **Autenticação**       | mTLS (TLS 1.3 / RFC 8446) para comunicação interna   |
| **Autorização**        | RBAC integrado via Svalinn (roles: `merchant:admin`) |
| **Validação de Input** | JSON Schema validation em todos os comandos          |
| **Secrets**            | Gerenciados via Vault, injetados como env vars       |

---

## 6. Resiliência

<!-- REFACTORED: Added missing Resiliência section per Golden Template -->

| Padrão                | Implementação                                       |
| :-------------------- | :-------------------------------------------------- |
| **Retry com Backoff** | Exponential backoff para chamadas ao Svalinn        |
| **Circuit Breaker**   | SmallRye Fault Tolerance para dependências externas |
| **Dead Letter Queue** | Comandos falhos vão para DLQ após 3 tentativas      |
| **Idempotência**      | Command ID usado para deduplicação                  |

---

## 7. Dependências Explícitas

<!-- REFACTORED: Added missing Dependências section per Golden Template -->

| Dependência           | Tipo      | Criticidade | Impacto da Falha                    |
| :-------------------- | :-------- | :---------- | :---------------------------------- |
| **YugabyteDB**        | Storage   | Crítica     | Perda total de persistência         |
| **RabbitMQ**          | Messaging | Alta        | Comandos não são processados        |
| **Svalinn**           | Security  | Média       | Revogação falha (retry com backoff) |
| **Yggdrasil Sidecar** | Data      | Crítica     | Leituras falham                     |
