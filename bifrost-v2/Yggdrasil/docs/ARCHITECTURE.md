# Yggdrasil — Architecture Overview (v2)

> **Versão:** 2.0 | **Data:** Fevereiro 2026
> **Migrado de:** Yggdrasil v1 (8 documentos de componentes + 1 K8s spec)
> **Simplificação:** 7 sub-componentes → 3 sub-componentes
> **Referência global:** PLATFORM-ARCHITECTURE.md

## 1. Sumário Executivo

O **Yggdrasil v2** é a plataforma de dados distribuída do Bifrost: grid de dados verificável, ledger imutável, proxy sidecar de borda. Consolida o modelo de consenso global com o acesso verificável de dados regionais.

Arquitetura transforma de 7 componentes especializados (Sidecar, Cache, Core, Store, Streamer, Topology, Controller, API) em **3 componentes integrados** alinhados com responsabilidades do sistema:

1. **Sidecar** — Agente de dados na borda (proxy, cache L1/L2, verificação)
2. **Data Engine** — Núcleo de ledger imutável e streaming verificável
3. **Store Controller** — Orquestrador de estado global e topologia

---

## 2. Componentes v2 (Simplificado)

### 2.1 Sidecar

**Absorveu:** yggdrasil-sidecar + yggdrasil-cache + sidecar-injection spec

**Tipo:** Sidecar Container (Vert.x-based Java)

**Responsabilidades:**
- **Roteamento Inteligente:** Resolve tenant → shard usando mapa de topologia verificado
- **Cache Tiered (L1+L2):** Caffeine (in-process, 60s TTL) + DragonflyDB (regional, 1h TTL)
- **Verificação Merkle:** Valida provas criptográficas de inclusão antes de servir dados críticos
- **Stand-in Processing (SiP):** Buffer WAL criptografado em disco local quando banco indisponível
- **mTLS + Injeção K8s:** Mutating Webhook do Brokkr injeta container, secrets, PVCs automaticamente

**Interfaces:**
- **Entrada:** gRPC loopback `localhost:50052` para aplicação (Huginn)
- **Saída:** TCP/RESP3 para DragonflyDB (L2), YSQL para YugabyteDB (L3), gRPC para Topology Service

**Métricas-chave:**
- `ygg_sidecar_cache_hit_ratio` (meta > 95% L1)
- `ygg_sidecar_sip_active` (1 = em modo offline)
- `ygg_sidecar_topology_version` (epoch atual)

### 2.2 Data Engine

**Absorveu:** yggdrasil-core + yggdrasil-streamer (CDC + Merkle prover)

**Tipo:** Java 21 / Quarkus Service (Deployment)

**Responsabilidades:**
- **Ledger Imutável (immuDB):** Append-only log de block headers (altura, merkle root, assinatura)
- **Árvore Merkle Esparsa (SMT):** Gera provas de inclusão eficientes para qualquer dado
- **Change Data Capture (Debezium):** Consome WAL do YugabyteDB, pega provas do Ledger, emite envelopes assinados
- **Replicação Verificável:** Publica `SignedEnvelope` (Data + MerklePath + GlobalRoot) no RabbitMQ
- **SiP Fallback (Streamer):** Checkpoint de LSN em disco quando DB indisponível; auto-recovery ao reiniciar

**Interfaces:**
- **Entrada:** CDC do YugabyteDB, Ledger Reader (immuDB)
- **Saída:** RabbitMQ (signed events), immuDB (block headers)

**Métricas-chave:**
- `streamer_replication_lag_ms` (meta < 500ms para drenagem de Stamp)
- `streamer_wal_offset_lag` (bytes atrasados)

### 2.3 Store Controller

**Absorveu:** yggdrasil-store + yggdrasil-topology + yggdrasil-controller + yggdrasil-api

**Tipo:** Java 21 / Quarkus Service (Deployment) + StatefulSet YugabyteDB + Nginx CDN

**Responsabilidades:**
- **World State (YugabyteDB):** SQL distribuído com 2 clusters (Global + Regional por Stamp)
- **Topology Management:** Mapa de Shard Leaders, Placement Rules (qual Tenant → qual Stamp), versioning
- **Consensus Orchestrator:** Recebe Block Headers do Streamer, comita no Ledger, atualiza World State
- **Trust Anchor Distribution (Topology API):** Serve `SignedCheckpoint` (Merkle root assinado) via gRPC + Nginx CDN
- **REST API Opcional:** Para operações administrativas (criar Stamp, atualizar regras)

**Interfaces:**
- **Entrada:** gRPC (PublishHeader do Sidecar), RabbitMQ events, comandos administrativos (REST/gRPC)
- **Saída:** immuDB (commit headers), YugabyteDB (World State update), Topology gRPC/HTTP

**Métricas-chave:**
- `ygg_controller_stamps_active` (total sob gerenciamento)
- `ygg_controller_ledger_commits` (headers comitados com sucesso)
- `ygg_block_height` (altura na cadeia global)

---

## 3. Fluxos Dinâmicos

### 3.1 Escrita Verificável (Write Path)

```
App → Sidecar → [Cache L1/L2 Check] → YugabyteDB Write
                                   ↓
                            WAL Change Event
                                   ↓
                        Data Engine (Streamer)
                        ├─ Fetch Merkle Proof
                        ├─ Get Global Root
                        └─ Emit SignedEnvelope
                                   ↓
                            RabbitMQ Fanout
                                   ↓
                    [Regional Sidecars Consume]
                    → Verify Proof vs Root
                    → Update Local Cache
                    → Apply to Local DB
```

### 3.2 Roteamento com Topologia (Discovery)

```
Sidecar GET /topology/checkpoint
    ↓
Topology API
    ├─ Return LastSignedCheckpoint (Merkle Root + Signature)
    └─ Cache-Control: public, max-age=30, stale-while-revalidate=300
    ↓
[Nginx Internal CDN retorna em memória]
    ↓
Sidecar Verifies Signature
    ├─ Accept → UpdateCache (30s)
    ├─ Tampered? → Panic Mode (usa mapa anterior, exponential backoff)

Client Query GET /topology/map[tenant_id]
    ↓
[Cache HIT: 99.9% no Nginx]
    ├─ Shard Address, Epoch
    └─ Sidecar [Cache] → YugabyteDB direct
```

### 3.3 Recuperação SiP (Stand-in Processing)

```
[DB Fail] → Sidecar
    ├─ Accept writes to WAL (PVC criptografado)
    ├─ Return 202 Buffered
    └─ Storage quota: 70% warn, 90% hard limit
    ↓
[DB Recovers] → Health OK x3 cycles
    ├─ Start drain (FIFO + adaptive rate limiting 100→2000 TPS)
    ├─ Idempotent INSERT (RequestID dedup)
    └─ Move failed records to DLQ
    ↓
[WAL Empty] → Online
```

---

## 4. Interfaces & Contratos

### 4.1 Sidecar ← Application (loopback gRPC)

```protobuf
service YggdrasilDataService {
  rpc ExecuteTransaction(TransactionRequest) returns (TransactionResponse);
  rpc GetEntityState(EntityKey) returns (EntityValue);
  rpc HealthCheck(Empty) returns (HealthStatus);
}
```

### 4.2 Streamer ← Ledger (signed envelopes)

```protobuf
message SignedEnvelope {
  uint64 block_height = 1;
  bytes global_root_hash = 2;  // SHA-256, 32 bytes
  bytes producer_signature = 3; // ECDSA secp256k1 sobre root

  bytes tx_hash = 4;            // SHA-256 do payload
  repeated bytes merkle_path = 5; // Caminho folha→raiz
  uint32 leaf_index = 6;        // Índice na árvore

  bytes payload = 7;            // Dados reais (Merchant, Shard, etc.)
}
```

### 4.3 Topology API → Checkpoint (mTLS + cached)

```protobuf
service TopologyService {
  rpc GetLatestCheckpoint(Empty) returns (SignedCheckpoint);
  rpc GetStampForTenant(TenantId) returns (StampLocation);
}

message SignedCheckpoint {
  uint64 block_height = 1;
  bytes global_root_hash = 2;      // A "Verdade"
  int64 timestamp = 3;              // Unix ms
  bytes producer_signature = 4;     // Assinatura Controller
}
```

---

## 5. Dependências

| Componente | Dependência | Criticidade | Mitigação |
|-----------|-----------|-----------|-----------|
| **Sidecar** | YugabyteDB (L3) | Alta | Cache L1/L2 serve dados quentes |
| **Sidecar** | Topology API | Alta | Circuit breaker + cache local (5min) |
| **Data Engine** | immuDB Ledger | Crítica | Fallback SiP (buffer local) |
| **Data Engine** | RabbitMQ (replication) | Alta | Backpressure + retenção WAL |
| **Store Controller** | Svalinn (key rotation) | Crítica | Cached keys até expiração |
| **Store Controller** | YugabyteDB | Crítica | Switchover automático (3 AZs) |

---

## 6. Diferenças v1 → v2

| Aspecto | v1 (7 componentes) | v2 (3 componentes) |
|--------|-----------------|-----------------|
| **Sidecar** | Simples proxy | Incluí cache L1/L2 + verificação Merkle |
| **Cache** | Separado (Dragonfly) | Integrado no Sidecar (Dragonfly L2) |
| **Core/Ledger** | Apenas parser | Integrado em Data Engine (immuDB ledger) |
| **Streamer** | Replicador dumb | Integrado em Data Engine (Merkle prover) |
| **Topology** | Gateway de leitura | Consolidado em Store Controller |
| **Controller** | Consensus writer | Consolidado em Store Controller (orchestrator) |
| **API** | REST/gRPC separado | Consolidado em Store Controller |

---

## 7. Deployment

### 7.1 Kubernetes Topology

```
Stamp-MGMT (Control Plane Global)
├─ Yggdrasil Data Engine (2 replicas, Deployment)
├─ Store Controller (2 replicas, Deployment)
│  ├─ immuDB (3 nós, StatefulSet + multi-AZ)
│  ├─ YugabyteDB Global (3 masters + 5 tservers, StatefulSet)
│  ├─ YugabyteDB Regional (replica per Stamp)
│  └─ Nginx Internal CDN (2 replicas, Deployment)
├─ RabbitMQ (3 nós, StatefulSet)
└─ Brokkr Webhook (admission controller)

Stamp-Regional (cada Stamp)
├─ Sidecar (injected per pod)
├─ YugabyteDB Regional (tservers, co-located)
└─ OpenTelemetry Collector

```

### 7.2 Configuração Quarkus

**Data Engine:**
```properties
quarkus.datasource.db-kind=postgresql
quarkus.datasource.jdbc.url=${DB_URL}
simulator.ledger.endpoint=${IMMUDB_URL:grpc://immudb:3323}
simulator.rabbitmq.hosts=${RABBITMQ_HOST:rabbitmq:5672}
simulator.streamer.wal-retention-days=7
quarkus.otel.enabled=true
```

**Store Controller:**
```properties
quarkus.datasource.db-kind=postgresql
simulator.topology.refresh-rate=30s
simulator.controller.port=50053
quarkus.grpc.server.port=50053
quarkus.http.port=8080
```

**Sidecar:**
```properties
simulator.sidecar.grpc-port=50052
simulator.cache.l1-ttl-seconds=60
simulator.cache.l2-endpoint=${DRAGONFLY_ENDPOINT:dragonfly:6379}
simulator.sip.enabled=true
simulator.sip.buffer-dir=/var/lib/yggdrasil/sip
```

---

## 8. Observabilidade

### 8.1 Métricas Críticas (OpenTelemetry)

| Nome | Tipo | Alerta |
|------|------|--------|
| `yggdrasil_block_seal_latency_ms` | Histogram | P99 > 500ms |
| `yggdrasil_merkle_proof_latency_ms` | Histogram | P99 > 50ms |
| `yggdrasil_cache_hit_ratio` | Gauge | L1 < 50%, L2 < 80% |
| `yggdrasil_sip_buffer_size` | Gauge | > 1000 |
| `yggdrasil_ledger_sync_lag_blocks` | Gauge | > 10 |
| `yggdrasil_verification_failures` | Counter | > 0 |

### 8.2 SLIs/SLOs

| SLI | SLO | P50 | P99 |
|-----|-----|-----|-----|
| Read latency | < 10ms | 2ms | 10ms |
| Write latency | < 50ms | 10ms | 50ms |
| Merkle proof validity | 100% | — | — |
| Replication lag | < 30s | 1s | 30s |
| Throughput | > 50K TPS | 75K | 50K |

---

## 9. Segurança

- **Zero Trust em Dados:** Sidecar verifica provas Merkle antes de aceitar topologia
- **mTLS Obrigatório:** Todos os canais inter-serviço
- **Dados Sensíveis:** Nunca em logs/traces/métricas
- **SiP Encryption:** AES-256-GCM para WAL em disco
- **Kubernetes PSS:** Modo `restricted` obrigatório

---

## 10. Referência de Espaço de Nomes (YugabyteDB)

| Database | Schema | Proprietário | Tipo |
|----------|--------|------------|------|
| `bifrost_meta` | `yggdrasil` | Yggdrasil | Topology maps, Stamps, Shards |
| | `vanir` | Vanir (Yggdrasil replica) | Master data (merchants, terminals) |
| | `svalinn` | Svalinn | PKI, certificate logs |
| | `sindri` | Sindri | Terraform locks, leader leases |
| | `heimdall` | Heimdall | Topology version history |
| `bifrost_process` | `huginn` | Huginn | Hot transactional data (partitioned) |
| (regional) | `forseti` | Forseti | Financial ledger & settlement |
| | `vanir` | Vanir (local replica) | Read-only copy of master data |

---

## 11. Matriz de ADRs Afetadas

| ADR | Impacto v2 |
|-----|-----------|
| ADR-DATA-001 (Data Mesh Sidecar) | Consolidado: Sidecar inclui cache + verificação |
| ADR-DATA-002 (YugabyteDB) | Inalterado |
| ADR-DATA-020 (Tiered Caching) | Integrado no Sidecar |
| ADR-DATA-021 (Topology Service) | Consolidado em Store Controller |
| ADR-DATA-022 (Controller Pattern) | Consolidado em Store Controller |
| ADR-DATA-023 (Internal CDN) | Nginx agora em Store Controller |

---

## 12. Caminho de Migração (v1 → v2)

1. **Deploy em Paralelo:** Rodar v1 e v2 lado-a-lado
2. **Canary:** 10% do tráfego para v2 Sidecars
3. **Validação:** Comparar provas Merkle (v1 ≠ v2, apenas verificar disponibilidade)
4. **Cutover:** 100% para v2
5. **Cleanup:** Desligar componentes v1

---

## Referências

- PLATFORM-ARCHITECTURE.md (visão global Bifrost)
- Regra 05 (Arquitetura Celular & Hexagonal)
- Regra 07 (Infraestrutura K8s)
- Regra 21 (Segurança)
- OpenTelemetry Docs (observabilidade)
