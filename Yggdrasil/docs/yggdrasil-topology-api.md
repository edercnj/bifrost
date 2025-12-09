# Yggdrasil Topology API

**Nome Técnico:** `yggdrasil-topology-api`
**Tipo:** Gateway Service (Read-Only)
**Tech Stack:** Go 1.22, gRPC, ConnectRPC

## 1. Visão Geral

A **Topology API** é a interface pública (interna) de leitura da topologia. Ela age como um _Gateway_ que protege o _Topology Store_ de conexões diretas excessivas e desacopla os consumidores (SDKs, Sidecars) da estrutura física do banco de dados.

## 2. Responsabilidades

1.  **Abstraction:** Expor contratos estáveis (proto) independentemente de mudanças no schema do banco.
2.  **Protection:** Implementar rate-limiting e caching para proteger o banco global.
3.  **Discovery:** Servir como ponto de entrada para descoberta de Stamps e Shards.

## 3. Arquitetura Interna

O serviço é stateless e escala horizontalmente.

- **Cache Strategy:** Utiliza `max-age` nos headers para instruir clientes a cachear respostas. Não mantém estado local persistente.
- **Connection Multiplexing:** Usa pool de conexões otimizado com o YugabyteDB.

## 4. Fluxos e Processos

### 4.1 Ciclo de Vida da Requisição

```mermaid
sequenceDiagram
    participant Client as "Client (Sidecar/SDK)"
    participant API as "Topology API"
    participant Store as "Topology Store"

    Client->>API: GetShardForTenant(ID)
    API->>API: Check AuthZ (JWT)
    API->>Store: SELECT * FROM shards WHERE...
    Store-->>API: Result Row
    API-->>Client: Proto Response + Cache-Control Header
```

## 5. Especificação de Interfaces

### 5.1 Serviço gRPC

```protobuf
syntax = "proto3";
package yggdrasil.topology.v1;

service TopologyService {
  // Retorna o endpoint físico de escrita (Shard Leader)
  rpc GetShardForTenant (GetShardForTenantRequest) returns (GetShardForTenantResponse);

  // Retorna a localização lógica (Region/Stamp)
  rpc GetStampForTenant (GetStampForTenantRequest) returns (GetStampForTenantResponse);
}
```

### 5.2 Códigos de Erro

| Código gRPC           | Significado          | Ação do Cliente                   |
| :-------------------- | :------------------- | :-------------------------------- |
| `NOT_FOUND`           | Tenant não existe.   | Reportar erro de negócio.         |
| `FAILED_PRECONDITION` | `TOPOLOGY_STALE`.    | Atualizar Epoch e tentar de novo. |
| `UNAVAILABLE`         | Stamp em manutenção. | Tentar outro Stamp ou falhar.     |

## 6. Persistência e Modelo de Dados

A API é **Stateless**. Ela não persiste dados próprios, apenas lê do _Topology Store_.

## 7. Resiliência e Continuidade

- **Stateless Scaling:** Pode escalar de 1 a N réplicas via HPA (CPU/Memory).
- **Graceful Degradation:** Em caso de falha do Store, retorna o último erro conhecido para que os clientes usem seus caches locais (se válidos).

## 8. Observabilidade

| Métrica                        | Tipo      | Descrição                                  |
| :----------------------------- | :-------- | :----------------------------------------- |
| `grpc_server_handled_total`    | Counter   | Total de requests RPC (por método/status). |
| `grpc_server_handling_seconds` | Histogram | Latência de resposta. Meta P99 < 50ms.     |
| `active_db_connections`        | Gauge     | Conexões abertas com o Store.              |

## 9. Dependências Explícitas

- **Topology Store:** Dependência crítica (Hard Dependency). Se o Store cair, a API falha (mas caches clientes mitigam).
- **Heimdall:** Para validação de tokens JWT (Public Keys).

## 10. Governança e Operação

- **Acesso:**
  - **Leitura:** Sidecars, SDKs (via mTLS e Token Scope `topology:read`).
  - **Escrita:** Não permitida via esta API (User do banco é Read-Only).
- **TLS:** Obrigatório (Server-Side TLS e mTLS).
