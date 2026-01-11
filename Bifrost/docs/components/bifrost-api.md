---
id: bifrost-api
title: Bifrost API (BFF)
type: Component-Architecture
version: 3.0.0
compatibility: ["bifrost-v3.0"]
tech_stack: ["Node.js", "Next.js", "GraphQL", "gRPC"]
domain: Platform-API
owners: ["Bifrost Platform Team"]
status: Draft
---

# Bifrost API (BFF)

## 1. Papel e Responsabilidade

O **Bifrost API** é o Backend-for-Frontend (BFF) que serve o Portal Bifrost e ferramentas CLI.

### 1.1 Responsabilidades

| Responsabilidade   | Descrição                                                   |
| :----------------- | :---------------------------------------------------------- |
| **Agregação**      | Agrega APIs de Sindri, Vanir, Heimdall, Svalinn e Yggdrasil |
| **Portal Backend** | Serve o console web unificado                               |
| **CLI Support**    | Suporta comandos do `bifrost-cli`                           |
| **Auth Gateway**   | Integra com Keycloak para OIDC                              |

---

## 2. Arquitetura

```mermaid
C4Container
    title Bifrost API Architecture

    Container(portal, "Bifrost Portal", "React/Next.js", "Console Web")
    Container(cli, "bifrost-cli", "Go", "CLI para SREs")
    Container(bff, "Bifrost API", "Node.js/GraphQL", "BFF")

    Container_Ext(sindri, "Sindri", "Provisioning")
    Container_Ext(vanir, "Vanir", "Master Data")
    Container_Ext(heimdall, "Heimdall", "Discovery")
    Container_Ext(keycloak, "Keycloak", "Auth")

    Rel(portal, bff, "GraphQL")
    Rel(cli, bff, "gRPC")
    Rel(bff, sindri, "gRPC")
    Rel(bff, vanir, "gRPC")
    Rel(bff, heimdall, "gRPC")
    Rel(bff, keycloak, "OIDC")
```

---

## 3. Interfaces

### 3.1 GraphQL Schema

```graphql
type Query {
  stamps: [Stamp!]!
  cells(stampId: ID!): [Cell!]!
  merchants(filter: MerchantFilter): MerchantConnection!
  topology: TopologyMap!
}

type Mutation {
  createStamp(input: CreateStampInput!): Stamp!
  drainStamp(stampId: ID!): DrainResult!
  suspendMerchant(merchantId: ID!, reason: String!): Merchant!
}
```

---

## 4. Configuração

| Variável           | Descrição       | Valor Padrão  |
| :----------------- | :-------------- | :------------ |
| `KEYCLOAK_URL`     | URL do Keycloak | -             |
| `SINDRI_GRPC_HOST` | Host do Sindri  | `sindri:9090` |
| `VANIR_GRPC_HOST`  | Host do Vanir   | `vanir:9090`  |

---

## 5. Referências

- [Bifrost.md](../Bifrost.md)
