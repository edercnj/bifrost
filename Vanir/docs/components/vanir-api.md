---
id: vanir-api
title: Vanir API (Gateway)
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack:
  [
    "Java 21",
    "Quarkus 3.17.x",
    "SmallRye GraphQL 2.x",
    "gRPC over HTTP/2 (RFC 7540)",
  ]
<!-- ENRICHED: Added specific versions to Quarkus (3.17.x), SmallRye GraphQL (2.x), and RFC reference to gRPC -->
domain: MasterData-API
owners: ["Bifrost Core Team"]
status: Final
---

## 1. Visão Geral

**Vanir API** é a implementação do padrão Gateway para Dados Mestres. Ele separa o "Caminho de Escrita" (Comandos) do "Caminho de Leitura" (Queries).

## 2. Arquitetura Interna

<!-- FIXED: Section numbering corrected from duplicate "## 1" to "## 2" -->

### 2.1 Visão Modular

<!-- FIXED: Corrected diagram label from "Go" to "Quarkus" per tech_stack -->

```mermaid
graph TD
    subgraph Vanir_API ["Vanir API (Quarkus)"]

        Router[HTTP Router]
        GQL[GraphQL Resolver]

        CmdProducer[Command Producer]
        QueryClient[Sidecar Query Client]

        Router -- "POST /onboard" --> CmdProducer
        Router -- "GET /merchant" --> QueryClient

        GQL -- Mutation --> CmdProducer
        GQL -- Query --> QueryClient

        CmdProducer --> Rabbit["RabbitMQ (Commands)"]
        QueryClient --> Sidecar[Yggdrasil Sidecar]
    end
```

---

## 3. Especificações da API

<!-- FIXED: Section numbering updated from "## 2" to "## 3" -->

### 3.1 Caminho de Escrita (Async)

Todas as mutações seguem o **Command Pattern**. Elas retornam `202 Accepted`.

**Endpoint**: `POST /v1/merchants/onboarding/pj`
**Payload**:

{
"cnpj": "12345678000199",
"trade_name": "Acme Corp",
"currency_code": "986",
"address": { ... }
}

**Resposta**:

```json
{
  "command_id": "cmd-123",
  "status": "QUEUED",
  "eta": "500ms"
}
```

### 3.2 Caminho de Leitura (Sync)

Queries vão diretamente para o Plano de Dados via Sidecar.

**GraphQL Query**:

```graphql
query {
  merchant(id: "123") {
    tradeName
    status
    homeStamp {
      region
      provider
    }
  }
}
```

---

## 4. Configuração

| Variável       | Tipo | Padrão            | Descrição      |
| :------------- | :--- | :---------------- | :------------- |
| `HTTP_PORT`    | Port | `8080`            | Porta REST/GQL |
| `RABBITMQ_URL` | URL  | -                 | Command Bus    |
| `SIDECAR_GRPC` | Host | `localhost:50051` | Acesso a Dados |

---

## 5. Observabilidade

| Nome da Métrica                      | Tipo      | Descrição                   |
| :----------------------------------- | :-------- | :-------------------------- |
| `vanir_api_commands_published_total` | Counter   | Comandos enviados ao bus    |
| `vanir_api_query_latency_seconds`    | Histogram | Latência de leitura Sidecar |

---

## 6. Segurança

<!-- REFACTORED: Added missing Segurança section per Golden Template -->

| Aspecto              | Implementação                                        |
| :------------------- | :--------------------------------------------------- |
| **Autenticação**     | OIDC/Bearer Token (Keycloak) para operadores humanos |
| **mTLS**             | TLS 1.3 (RFC 8446) para comunicação com serviços     |
| **Rate Limiting**    | 100 req/s por tenant via SmallRye Rate Limit         |
| **Input Validation** | JSON Schema + GraphQL validation                     |

---

## 7. Resiliência

<!-- REFACTORED: Added missing Resiliência section per Golden Template -->

| Padrão                | Implementação                            |
| :-------------------- | :--------------------------------------- |
| **Timeout**           | 5s para chamadas ao Sidecar              |
| **Circuit Breaker**   | Estado OPEN após 5 falhas consecutivas   |
| **Graceful Shutdown** | Drena conexões antes de desligar (30s)   |
| **Health Checks**     | Liveness e Readiness probes configurados |

---

## 8. Dependências Explícitas

<!-- REFACTORED: Added missing Dependências section per Golden Template -->

| Dependência           | Tipo      | Criticidade | Impacto da Falha              |
| :-------------------- | :-------- | :---------- | :---------------------------- |
| **RabbitMQ**          | Messaging | Crítica     | Comandos não são enfileirados |
| **Yggdrasil Sidecar** | Data      | Alta        | Queries retornam erro 503     |
| **Keycloak**          | Auth      | Alta        | Novas sessões falham          |
