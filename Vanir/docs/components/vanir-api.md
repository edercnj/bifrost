---
id: vanir-api
title: Vanir API (Gateway)
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "SmallRye GraphQL", "gRPC"]
domain: MasterData-API
owners: ["Bifrost Core Team"]
status: Final
---

## 1. Visão Geral

**Vanir API** é a implementação do padrão Gateway para Dados Mestres. Ele separa o "Caminho de Escrita" (Comandos) do "Caminho de Leitura" (Queries).

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Vanir_API ["Vanir API (Go)"]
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

## 2. Especificações da API

### 2.1 Caminho de Escrita (Async)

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

### 2.2 Caminho de Leitura (Sync)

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

## 3. Configuração

| Variável       | Tipo | Padrão            | Descrição      |
| :------------- | :--- | :---------------- | :------------- |
| `HTTP_PORT`    | Port | `8080`            | Porta REST/GQL |
| `RABBITMQ_URL` | URL  | -                 | Command Bus    |
| `SIDECAR_GRPC` | Host | `localhost:50051` | Acesso a Dados |

---

## 4. Observabilidade

| Nome da Métrica                      | Tipo      | Descrição                   |
| :----------------------------------- | :-------- | :-------------------------- |
| `vanir_api_commands_published_total` | Counter   | Comandos enviados ao bus    |
| `vanir_api_query_latency_seconds`    | Histogram | Latência de leitura Sidecar |
