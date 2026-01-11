---
id: forseti-api
title: Forseti API
type: Component-Architecture
version: 3.0.0
compatibility: ["forseti-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "gRPC", "GraphQL"]
domain: Settlement-API
owners: ["Bifrost Platform Team"]
status: Draft
---

# Forseti API

## 1. Papel e Responsabilidade

O **Forseti API** expõe operações de liquidação e reconciliação financeira.

### 1.1 Responsabilidades

| Responsabilidade       | Descrição               |
| :--------------------- | :---------------------- |
| **Settlement Queries** | Consultas de liquidação |
| **Reconciliation**     | APIs de reconciliação   |
| **Report Generation**  | Geração de relatórios   |
| **Adjustment APIs**    | APIs de ajustes         |

---

## 2. Interfaces

### 2.1 GraphQL

```graphql
type Query {
  settlements(filter: SettlementFilter): SettlementConnection!
  receivables(merchantId: ID!): ReceivableConnection!
  reconciliationReport(date: Date!): Report!
}

type Mutation {
  createAdjustment(input: AdjustmentInput!): Adjustment!
  approveSettlement(id: ID!): Settlement!
}
```

---

## 3. Referências

- [Forseti.md](../Forseti.md)
