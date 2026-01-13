---
id: bifrost-api
title: Bifrost API (BFF)
type: Component-Architecture
version: 3.0.0
compatibility: ["bifrost-v3.0"]
tech_stack: ["Node.js 20", "Apollo Server", "GraphQL", "gRPC-Node", "Express"]
domain: Platform-API
owners: ["Bifrost Platform Team"]
status: Final
---

# Bifrost API (BFF)

A **Bifrost API** atua como o **Backend-for-Frontend (BFF)** para o Portal Bifrost (Web Console) e como ponto de entrada para o `bifrost-cli`. Ela agrega dados de todos os componentes globais do plano de controle (Sindri, Vanir, Heimdall, Svalinn, Yggdrasil) e os expõe através de interfaces uniformes.

## 1. Arquitetura Interna

O BFF é projetado como uma **Camada de Agregação Stateless**. Ele não possui dados; ele federa consultas para os serviços gRPC subjacentes.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Bifrost_API ["Bifrost API (Node.js)"]
        Router[Express Router]
        Auth["Auth Middleware (Keycloak)"]

        subgraph GraphLayer [GraphQL Layer]
            GQL_Schema[Schema Defs]
            GQL_Resolvers[Resolvers]
            GQL_DataSources[Data Sources]
        end

        subgraph gRPCLayer [gRPC Layer]
            CLI_Service[CLI gRPC Service]
            Proto_Loader[Proto Loader]
        end

        subgraph Adapters [Client Adapters]
            SindriClient[Sindri gRPC Client]
            VanirClient[Vanir gRPC Client]
            HeimdallClient[Heimdall gRPC Client]
            YggdrasilClient[Yggdrasil gRPC Client]
        end

        Router --> Auth
        Auth --> GQL_Schema
        Auth --> CLI_Service

        GQL_Resolvers --> GQL_DataSources
        GQL_DataSources --> Adapters
        CLI_Service --> Adapters

        Adapters --> Sindri["External: Sindri"]
        Adapters --> Vanir["External: Vanir"]
    end
```

### 1.2 Autenticação & Concorrência

- **Autenticação**: Validação JWT via Keycloak OIDC Middleware.
- **Concorrência**: Node.js Event Loop. Todas as chamadas gRPC são assíncronas (Promises).
- **Caching**: Cache de requisição em memória de curta duração (DataLoader) para evitar problemas N+1 no GraphQL.

---

## 2. Especificações da API

### 2.1 Schema GraphQL (Portal)

A API do Portal permite inspeção profunda do estado da plataforma.

```graphql
scalar DateTime
scalar JSON

type Query {
  # Visão Geral da Plataforma
  platformStatus: PlatformHealth!

  # Topologia de Rede
  regions: [Region!]!
  stamps(filter: StampFilter): [Stamp!]!
  cells(stampId: ID!): [Cell!]!

  # Gestão de Tenantes
  merchant(id: ID!): Merchant
  merchants(filter: MerchantFilter, page: Pagination): MerchantConnection!

  # Segurança
  certificates(filter: CertFilter): [Certificate!]!
}

type Mutation {
  # Gestão de Stamps (via Sindri)
  provisionStamp(input: ProvisionStampInput!): JobStatus!
  drainStamp(id: ID!): JobStatus!

  # Gestão de Merchants (via Vanir)
  createMerchant(input: CreateMerchantInput!): Merchant!
  suspendMerchant(id: ID!, reason: String!): Merchant!

  # Segurança (via Svalinn)
  revokeCertificate(serial: String!, reason: String!): RevocationResult!
}

type PlatformHealth {
  status: HealthStatus! # HEALTHY, DEGRADED, OUTAGE
  activeStamps: Int!
  totalTps: Float!
  components: [ComponentHealth!]!
}

type Stamp {
  id: ID!
  region: String!
  provider: CloudProvider! # AWS, AZURE, GCP, ONPREM
  capacity: CapacityStats!
  status: StampStatus!
  cells: [Cell!]!
}

type Cell {
  id: ID!
  status: CellStatus! # RUNNING, DRAINING, STOPPED
  tenantCount: Int!
  version: String!
}
```

### 2.2 Serviço gRPC (CLI)

A CLI usa gRPC para contratos mais fortes e suporte a streaming.

```protobuf
syntax = "proto3";
package bifrost.api.v1;

import "google/protobuf/timestamp.proto";

service ConsoleService {
  // Retorna status global da plataforma
  rpc GetSystemStatus(Empty) returns (SystemStatus);

  // Força reconstrução dos mapas de topologia no Heimdall
  rpc RebuildTopology(RebuildRequest) returns (JobResponse);

  // Switch de emergência para habilitar/desabilitar métodos de pagamento por região
  rpc ToggleCircuitBreaker(CircuitBreakerRequest) returns (CircuitBreakerResponse);

  // Stream de logs de uma Célula específica (proxy para Loki/K8s)
  rpc StreamCellLogs(LogRequest) returns (stream LogEntry);
}

message SystemStatus {
  bool healthy = 1;
  int32 active_stamps = 2;
  map<string, string> component_versions = 3;
}

message RebuildRequest {
  string region = 1;
  string merchant_id = 2; // Opcional, reconstruir apenas um merchant
}
```

---

## 3. Lógica de Dados

### 3.1 Lógica de Agregação

O BFF executa "Scatter-Gather" para consultas complexas.
_Exemplo: query `platformStatus`_

1. **Busca Paralela**: Chama `Sindri.GetStats()`, `Vanir.GetTenantCount()`, `Heimdall.GetMapCount()`, `Svalinn.GetCertCount()`.
2. **Agregação**: Combina resultados no objeto `PlatformHealth`.
3. **Tratamento de Erro**: Falhas parciais (ex: Sindri fora) retornam status `DEGRADED` com detalhes do erro na lista `components`.

### 3.2 Tratamento de Erro (RFC 7807)

Erros GraphQL são formatados para incluir códigos de erro padrão.

```json
{
  "errors": [
    {
      "message": "Stamp não encontrado",
      "extensions": {
        "code": "NOT_FOUND",
        "service": "Sindri",
        "timestamp": "2026-01-12T10:00:00Z"
      }
    }
  ]
}
```

---

## 4. Configuração

| Variável            | Tipo    | Padrão          | Descrição                         |
| :------------------ | :------ | :-------------- | :-------------------------------- |
| `PORT`              | Number  | `4000`          | Porta HTTP/gRPC                   |
| `KEYCLOAK_URL`      | URL     | -               | IDP para Validação de Tokens      |
| `KEYCLOAK_REALM`    | String  | `bifrost-ops`   | Realm para usuários de Backoffice |
| `SINDRI_GRPC`       | Host    | `sindri:9090`   | Endereço do Serviço Sindri        |
| `VANIR_GRPC`        | Host    | `vanir:9090`    | Endereço do Serviço Vanir         |
| `HEIMDALL_GRPC`     | Host    | `heimdall:9090` | Endereço do Serviço Heimdall      |
| `SVALINN_GRPC`      | Host    | `svalinn:9090`  | Endereço do Serviço Svalinn       |
| `ENABLE_PLAYGROUND` | Boolean | `false`         | Habilita GraphQL Playground       |

---

## 5. Observabilidade

### 5.1 Métricas (Prometheus)

| Nome da Métrica                        | Tipo      | Labels                    | Descrição                 |
| :------------------------------------- | :-------- | :------------------------ | :------------------------ |
| `bff_graphql_request_duration_seconds` | Histogram | `operationName`, `status` | Latência de queries GQL   |
| `bff_grpc_client_duration_seconds`     | Histogram | `service`, `method`       | Latência de chamadas gRPC |
| `bff_active_connections`               | Gauge     | `protocol`                | Conexões ativas WS/HTTP   |

### 5.2 Rastreamento (Tracing)

- **OpenTelemetry**: Todas as requisições iniciam um Trace span.
- **Propagação de Contexto**: TraceID é propagado nos metadados gRPC.
