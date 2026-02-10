---
id: yggdrasil-topology
title: Yggdrasil Topology
type: Component-Architecture
version: 3.0.0
compatibility: ["yggdrasil-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.17.x", "gRPC", "HTTP/2", "Nginx"]
domain: DataPlane-Gateway
owners: ["Bifrost Data Team"]
status: Final
---

<!-- REFACTORED: Added missing frontmatter and fixed H2→H1 heading -->

# 🌊 Yggdrasil Topology

**Nome Técnico:** `yggdrasil-topology`
**Tipo:** Gateway Service / Trust Distributor
**Tech Stack:** Java 21 / Quarkus, gRPC (Internal), HTTP/2, **Nginx
(Sidecar/CDN)**

## 1. Visão Geral

A **Topology** (ex-Topology API) é a interface pública (interna) de leitura da
topologia. Ela age como um _Gateway_ que protege o _Topology Store_ de conexões
diretas excessivas e desacopla os consumidores (SDKs, Sidecars) da estrutura
física do banco de dados.

## 2. Responsabilidades

1. **Trust Anchor Distribution:** Servir o último **Checkpoint Assinado** (Root
   Hash) para todos os Sidecars da frota.
2. **Protection:** Implementar rate-limiting e caching para proteger o banco
   global.
3. **Discovery:** Servir como ponto de entrada para descoberta de Stamps e
   Shards.

## 3. Arquitetura Interna: O "Escudo de Leitura"

A API foi desenhada para resolver o problema do **Thundering Herd** (Estouro de
Manada). Se 10.000 Sidecars reiniciarem ao mesmo tempo e conectarem no banco
para ler a topologia, o banco cai.

### 3.1 Padrões de Proteção

1. **Connection Multiplexing (Discovery Only):**
   - _Problema:_ Cada Sidecar precisa de 1 conexão TCP. 10k Sidecars = 10k
     Conexões no banco (caro).
   - _Solução:_ A API mantém um pool fixo de conexões (ex: 50) com o **Topology
     Store** e serve 10k Sidecars via HTTP/2.
   - > **Importante:** Isso se aplica apenas à leitura de _Metadados_ (Onde está
     o Shard?). A API **NÃO** faz proxy de dados de negócio (Vendas). O Sidecar
     conecta direto no Transactional Store para isso.

2. **Schema Abstraction (Anti-Corruption Layer):**
   - _Problema:_ Se mudarmos a tabela `shards` no banco, quebramos os 10k
     Sidecars antigos.
   - _Solução:_ A API expõe um contrato gRPC (`.proto`) estável. O banco pode
     mudar radicalmente, a API traduz, e o Sidecar nem percebe.

3. **Smart Caching (Client-Driven):**
   - A API não tem cache interno complexo. Ela instrui o **Cliente** a cachear
     via Headers.
   - **Header:** `Cache-Control: public, max-age=30, stale-while-revalidate=300`
   - _Efeito:_ O Sidecar só bate na API a cada 30s. Se a API cair, o Sidecar
     continua usando o dado velho por mais 5 minutos (`stale-while-revalidate`).

## 4. Fluxos e Processos

### 4.1 O "Trust Pump" (Distribuição de Checkpoint)

Isso muda o jogo. Antes o Sidecar pedia dados. Agora, o primeiro request é
sempre pela **Raiz de Confiança**.

```mermaid
flowchart TD
    subgraph Control_Plane ["Control Plane"]
        Controller["Block Producer"] -- "1. Publish New Block" --> Ledger[(immuDB)]
        Ledger -- "2. Stream" --> Topology["Topology API"]
        Topology -- "3. Update Shared Memory" --> Nginx["Nginx (Internal CDN)"]
    end

    subgraph Data_Plane ["Data Plane"]
        Sidecars["10k Sidecars"] -- "4. GET /checkpoint (High Freq)" --> Nginx
        Nginx -- "5. Signed Root (Cached)" --> Sidecars
    end
```

> **Latência Zero:** O Nginx serve o Checkpoint direto da memória compartilhada
> (`ngx_shared_dict`), sem nem acordar o processo Go. Isso permite servir
> milhões de RPS com CPU mínima.

```mermaid
flowchart TD
    subgraph Discovery ["1. Discovery (Via API)"]
        Req[Sidecar: GetStamp TenantID] --> API
        API --> DB_Meta[(Topology Store)]
        DB_Meta --> API
        API -- "Use Shard 1 @ 10.0.0.5" --> Sidecar
    end

    subgraph Operation ["2. Operation (Direto)"]
        Sidecar -.-> Connect["TCP Connect 10.0.0.5:5433"]
        Connect --> Write[INSERT INTO sales...]
    end
```

> **A API sai da frente:** Uma vez que o Sidecar recebe a resposta (o
> "Endereço"), a API deixa de existir para aquela transação. O Sidecar vai
> direto ao destino.

### 4.2 Fluxo de "Bootstorm" (Inicialização em Massa)

Visualizando a proteção do banco em um cenário de catástrofe (reboot total):

```mermaid
sequenceDiagram
    participant Sidecars as "10k Sidecars"
    participant API as "Topology (20 Pods)"
    participant DB as "Topology Store (3 Nós)"

    Sidecars->>API: 100k Requests/sec (GET /map)
    Note over API: Bufferiza & Multiplexa
    API->>DB: 50 Queries/sec (Pool Fixo)
    DB-->>API: ResultSets
    API-->>Sidecars: Proto Responses + Cache Headers

    Note right of Sidecars: Sidecars entram em silêncio (Cache 30s)
    Note over DB: Banco opera com CPU baixa (5%)
```

## 5. Especificação de Interfaces

### 5.1 Serviço gRPC

> **Breaking Change:** A RPC `GetShardForTenant` foi removida na transição para
> a arquitetura de Verifiable State Consensus. Motivo: Na arquitetura anterior,
> os Sidecars precisavam consultar o endpoint físico do Shard Leader para
> escrita direta. Na nova arquitetura, todas as escritas fluem através do
> Controller (Block Producer) que coordena a atualização do Ledger e do World
> State. Os Sidecars agora são **read-only light clients** que consomem eventos
> verificáveis via RabbitMQ, eliminando a necessidade de descoberta de endpoints
> de escrita. **Migração:** Clientes que usavam `GetShardForTenant` devem migrar
> para o modelo de eventos: (1) publicar comandos de escrita para o Controller
> via API dedicada, (2) consumir eventos de confirmação via Streamer com provas
> Merkle.

```protobuf
syntax = "proto3";
package yggdrasil.topology.v1;

service TopologyService {
  // Retorna a localização lógica (Region/Stamp)
  rpc GetStampForTenant (GetStampForTenantRequest) returns (GetStampForTenantResponse);

  // TRUST ANCHOR PROTOCOL
  // Retorna a última Raiz de Merkle assinada
  rpc GetLatestCheckpoint (google.protobuf.Empty) returns (SignedCheckpoint);
}

message SignedCheckpoint {
    // Altura lógica do checkpoint na cadeia global.
    // - Deve ser estritamente monótona crescente por Producer (nunca diminuir).
    // - Clientes devem rejeitar checkpoints com block_height < último aplicado.
    uint64 block_height = 1;

    // Raiz global de Merkle do estado (a "Verdade").
    // - Formato: bytes brutos do hash.
    // - Tamanho: 32 bytes (Merkle root baseado em SHA-256).
    // - Clientes devem validar o comprimento antes de aceitar.
    bytes global_root_hash = 2; // A "Verdade"

    // Timestamp de emissão do checkpoint.
    // - Unidade: Unix epoch em MILISSEGUNDOS.
    // - Fuso horário: UTC.
    // - Opcionalmente, clientes podem rejeitar timestamps muito no futuro
    //   ou menores que o último checkpoint aceito.
    int64 timestamp = 3;

    // Assinatura ECDSA do Controller sobre o checkpoint.
    // - Algoritmo: ECDSA com curva secp256k1 sobre SHA-256.
    // - Formato dos bytes: 64 bytes (r || s), cada um em big-endian.
    // - Mensagem assinada: serialização protobuf canônica de
    //   (block_height, global_root_hash, timestamp).
    // - Clientes devem validar a assinatura contra a chave pública do Controller.
    bytes producer_signature = 4; // Assinatura ECDSA do Controller
}
```

### 5.2 Códigos de Erro

| Código gRPC           | Significado          | Ação do Cliente                   |
| :-------------------- | :------------------- | :-------------------------------- |
| `NOT_FOUND`           | Tenant não existe.   | Reportar erro de negócio.         |
| `FAILED_PRECONDITION` | `TOPOLOGY_STALE`.    | Atualizar Epoch e tentar de novo. |
| `UNAVAILABLE`         | Stamp em manutenção. | Tentar outro Stamp ou falhar.     |

## 6. Persistência e Modelo de Dados

A API é **Stateless**. Ela não persiste dados próprios, apenas lê do _Topology
Store_.

## 7. Resiliência e Continuidade

- **Stateless Scaling:** Pode escalar de 1 a N réplicas via HPA (CPU/Memory).
- **Graceful Degradation:** Em caso de falha do Store, retorna o último erro
  conhecido para que os clientes usem seus caches locais (se válidos).

## 8. Observabilidade

| Métrica                        | Tipo      | Descrição                                  |
| :----------------------------- | :-------- | :----------------------------------------- |
| `grpc_server_handled_total`    | Counter   | Total de requests RPC (por método/status). |
| `grpc_server_handling_seconds` | Histogram | Latência de resposta. Meta P99 < 50ms.     |
| `active_db_connections`        | Gauge     | Conexões abertas com o Store.              |

## 9. Dependências Explícitas

- **Topology Store:** Dependência crítica (Hard Dependency). Se o Store cair, a
  API falha (mas caches clientes mitigam).
- **Heimdall:** Para validação de tokens JWT (Public Keys).

## 10. Governança e Operação

- **Acesso:**
  - **Leitura:** Sidecars, SDKs (via mTLS e Token Scope `topology:read`).
  - **Escrita:** Não permitida via esta API (User do banco é Read-Only).
- **TLS:** Obrigatório (Server-Side TLS e mTLS).
