---
id: forseti-api
title: Forseti API (Financial Gateway)
type: Component-Architecture
version: 3.0.0
compatibility: ["forseti-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "SmallRye GraphQL"]
domain: Finance-API
owners: ["Bifrost Finance Team"]
status: Final
---

# Forseti API (Financial Gateway)

**Forseti API** provê acesso aos dados financeiros para o Portal do Lojista e
sistemas internos de Backoffice. Foca em consultas analíticas e agregação.

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Forseti_API ["Forseti API (Quarkus)"]
        GQL[GraphQL Controller]
        Export[CSV Exporter]

        GQL --> Service[Finance Service]
        Export --> Service

        Service --> ReadModel[Read Model Projection]
    end

    API -- "Read Aggregations" --> DB[(YugabyteDB)]
```

---

## 2. Especificações da API (GraphQL)

### 2.1 Schema

```graphql
type Query {
  # Extrato Financeiro
  statement(merchantId: ID!, range: DateRange!): Statement!

  # Lançamentos Futuros
  receivables(merchantId: ID!): [Receivable!]!
}

type Mutation {
  # Antecipação de Recebíveis
  requestPrepayment(amount: Money!): PrepaymentOffer!

  # Ajuste Manual (Suporte)
  createAdjustment(input: AdjustmentInput!): Adjustment!
}
```

### 2.2 Lógica de Dados

Leituras são feitas com nível de isolamento `Read Committed` para evitar
leituras sujas, mas sem bloqueio.

---

## 3. Configuração

| Variável          | Tipo | Padrão | Descrição           |
| :---------------- | :--- | :----- | :------------------ |
| `EXPORT_MAX_ROWS` | Int  | `5000` | Limite CSV Síncrono |

---

## 4. Observabilidade

| Nome da Métrica             | Tipo      | Descrição           |
| :-------------------------- | :-------- | :------------------ |
| `forseti_reports_generated` | Counter   | Relatórios baixados |
| `forseti_api_latency_ms`    | Histogram | Latência de GQL     |
