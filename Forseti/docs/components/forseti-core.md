---
id: forseti-core
title: Forseti Core
type: Component-Architecture
version: 3.0.0
compatibility: ["forseti-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "YugabyteDB"]
domain: Settlement-Core
owners: ["Bifrost Platform Team"]
status: Draft
---

# Forseti Core

## 1. Papel e Responsabilidade

O **Forseti Core** é o engine de liquidação financeira.

### 1.1 Responsabilidades

| Responsabilidade           | Descrição                        |
| :------------------------- | :------------------------------- |
| **Receivable Calculation** | Calcula recebíveis               |
| **Settlement Processing**  | Processa liquidações             |
| **Clearing**               | Executa clearing com adquirentes |
| **Ledger Management**      | Gerencia ledger imutável         |

---

## 2. Modelo de Dados

```mermaid
erDiagram
    RECEIVABLE ||--o{ SETTLEMENT : contains
    SETTLEMENT ||--o{ ADJUSTMENT : has
    MERCHANT ||--o{ RECEIVABLE : owns

    RECEIVABLE {
        uuid id
        decimal amount
        date due_date
        string status
    }

    SETTLEMENT {
        uuid id
        date settlement_date
        decimal total_amount
        string status
    }
```

---

## 3. Fluxos

### 3.1 Ciclo de Liquidação

```mermaid
stateDiagram-v2
    [*] --> Pending: Transaction Captured
    Pending --> Scheduled: T+N Calculated
    Scheduled --> Processing: Settlement Date
    Processing --> Settled: Bank Confirmed
    Processing --> Failed: Bank Rejected
    Failed --> Scheduled: Retry
```

---

## 4. Referências

- [Forseti.md](../Forseti.md)
