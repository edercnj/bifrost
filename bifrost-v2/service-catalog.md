# Bifrost v2 Service Catalog

Bifrost v2 consolidates 11 original microservices into 7 core modules, maintaining all capabilities through sub-components and polyglot architecture.

## Core Modules (7)

| Módulo        | Tipo     | Linguagem          | Framework          | Banco de Dados        | Responsabilidade Principal                   |
| :------------ | :------- | :----------------- | :----------------- | :-------------------- | :-------------------------------------------- |
| **Huginn**    | Service  | Java 21            | Quarkus            | YugabyteDB            | Transaction Orchestration & Payment Logic     |
| **Muninn**    | SDK      | Polyglot (Python/Go/JS) | N/A          | SQLite (Journal)      | Smart Routing (CSLB), Offline Capabilities    |
| **Yggdrasil** | Service  | Java 21            | Quarkus            | YugabyteDB + immuDB   | Data Grid, Ledger, Sidecar Proxy (3 subcomponents) |
| **Vanir**     | Service  | Java 21 + Python   | Quarkus + FastAPI  | YugabyteDB            | Master Data Mgmt, Payment Protocols, Topology (absorbed Mimir & Heimdall) |
| **Svalinn**   | Service  | Java 21            | Quarkus            | Vault (Internal)      | PKI Authority, mTLS Identity, Consensus      |
| **Forseti**   | Service  | Java 21            | Quarkus            | YugabyteDB            | Financial Settlement & Clearing (2 subcomponents) |
| **Sindri / Brokkr** | Operator | Go 1.22   | Operator SDK       | Kubernetes API        | Global Provisioning & Local Scaling (merged operators) |

## Module Details

### Huginn — Transaction Orchestration
- **Purpose:** Central transaction engine for all payment types
- **Inputs:** ISO 8583, gRPC APIs, webhooks
- **Outputs:** Settlement ledger, audit logs, webhooks
- **Scale:** > 10k TPS per instance
- **Stateless:** All state in YugabyteDB

### Muninn — Smart Routing SDK
- **Purpose:** Client-side routing intelligence for offline/degraded scenarios
- **Components:**
  - Java client library
  - Python binding
  - Go binding
- **Offline Journal:** SQLite-backed transaction batching
- **Features:** CSLB, fallback routing, batch processing
- **Integration:** Embedded in acquirer systems

### Yggdrasil — Data Grid & Ledger
- **3 Sub-components:**
  1. **YGD-Cache:** In-memory grid (YugabyteDB backend) — hot data replication
  2. **YGD-Ledger:** Immutable audit log (immuDB backend) — compliance records
  3. **YGD-Proxy:** Sidecar proxy — request interception, caching, retry
- **Purpose:** Distributed data consistency, transaction immutability, transparent caching
- **Deployment:** Per-region or per-cell, sidecar pattern optional

### Vanir — Master Data & Protocols
- **3 Consolidated Components:**
  1. **Vanir-MDM (Java/Quarkus):** Merchant, Terminal, Acquirer master data, hierarchies
  2. **Vanir-Protocols (Python/FastAPI):** BIN tables, EMV parameters, CAPK certificates (formerly Mimir)
  3. **Vanir-Topology (Java/Quarkus):** Network topology, region discovery, endpoint distribution (formerly Heimdall)
- **Databases:**
  - YugabyteDB: Master data, topology index
  - S3/MinIO: CAPK certificates, BIN file distributions
- **APIs:**
  - REST for MDM and topology
  - FastAPI for protocol management
  - gRPC for Huginn integration

### Svalinn — Security & Consensus
- **Purpose:** PKI authority, cryptographic identity, distributed consensus
- **Components:**
  - mTLS certificate issuer
  - Key rotation authority
  - Raft consensus coordinator for leader election
- **Backend:** HashiCorp Vault
- **Features:**
  - Automatic certificate distribution
  - Consensus-based approval workflows
  - Audit trail of all security operations

### Forseti — Settlement & Clearing
- **2 Sub-components:**
  1. **Forseti-Settlement:** Daily/intraday clearing runs, balance calculations
  2. **Forseti-Clearing:** Chargeback handling, dispute resolution, reversal matching
- **Purpose:** Financial reconciliation, clearing house integration, regulatory compliance
- **Databases:** YugabyteDB (settlement records, audit trails)
- **Integrations:**
  - Central bank APIs (DICT, PIX)
  - Clearing houses (Cielo, Rede, etc.)
  - Internal ledger (Yggdrasil-Ledger)

### Sindri / Brokkr — Kubernetes Operators
- **Merged Operators:**
  - **Sindri:** Global infrastructure provisioning (multi-region stamp coordination)
  - **Brokkr:** Local cell management (per-region scaling, Pod management)
- **Technology:** Go 1.22 + Kubebuilder + Controller Runtime
- **CRDs:**
  - `Stamp` — physical infrastructure unit
  - `Cell` — logical tenant partition
  - `ServiceDeployment` — application rollout coordination
  - `FeatureFlag` — canary & gradual rollout
- **Purpose:** Infrastructure automation, declarative deployment, multi-region orchestration

## Technology Stack

### Languages & Frameworks
- **Java 21 (Eclipse Temurin 21.0.x)** — Primary for transactional services
- **Python 3.12** — Protocol parameters, ML-based routing (Muninn, Vanir-Protocols)
- **Go 1.22** — Kubernetes operators, edge agents
- **Polyglot SDKs** — Muninn available in Python, Go, Node.js, Ruby

### Databases
| Banco | Propósito | Módulo |
|-------|-----------|--------|
| **YugabyteDB 2.20.x** | Primary RDBMS, distributed SQL | Huginn, Vanir, Forseti, Yggdrasil |
| **immuDB 1.9.x** | Immutable audit ledger | Yggdrasil-Ledger |
| **SQLite** | Local journal (Muninn SDK) | Muninn |
| **Vault** | Secrets, PKI backend | Svalinn |
| **MinIO / S3** | CAPK certs, BIN files, large blobs | Vanir-Protocols |
| **Dragonfly 1.x** (optional) | Session cache, real-time notifications | Any (via Yggdrasil-Cache) |

### Messaging & Communication
- **RabbitMQ 3.13.x** — Async events (settlement notifications, disputes)
- **gRPC** — Inter-service, low-latency
- **REST + OpenAPI 3.0** — External integrations, SDKs

### Deployment & Orchestration
- **Kubernetes 1.30+** — Container orchestration
- **Kustomize** — Configuration management
- **Quarkus Native (GraalVM)** — Instant startup (< 100ms), low memory (< 128MB)
- **OpenTelemetry + Jaeger/Tempo** — Distributed tracing

### Security
- **mTLS:** All inter-service communication encrypted (Svalinn)
- **Vault:** Secrets management, PKI authority
- **SPIRE:** SVID issuance for workload identity
- **PSS (Pod Security Standards):** Kubernetes enforced `restricted` mode

## Consolidation Strategy (v1 → v2)

### Merged Components
| v1 Modules | v2 Module | Rationale |
|-----------|-----------|-----------|
| Mimir (BIN, EMV, CAPK) | Vanir-Protocols | Protocol parameters unified with master data |
| Heimdall (Topology) | Vanir-Topology | Network topology is part of infrastructure discovery |
| Vanir (MDM) | Vanir-MDM | Separate subsystem within Vanir for organizational clarity |

### Preserved Boundaries
| v1 Module | v2 Module | Reason |
|-----------|-----------|--------|
| Huginn | Huginn | Core transaction engine, critical path |
| Muninn | Muninn | External SDK, polyglot binding strategy |
| Yggdrasil | Yggdrasil (3-part) | Distinct concerns: cache, ledger, proxy |
| Svalinn | Svalinn | Security perimeter, sensitive operations |
| Forseti | Forseti (2-part) | Settlement vs. clearing have different SLAs |
| Sindri + Brokkr | Sindri/Brokkr | Operators are infrastructure layer, not business logic |

## Deployment Topology

```
┌─────────────────────────────────────────┐
│         Global Control Plane             │
│  (Sindri Operator, Svalinn PKI)          │
└─────────────────────────────────────────┘
              ▲
              │ gRPC
              │
     ┌────────┴────────┐
     │                 │
┌────▼─────┐     ┌────▼─────┐
│ Stamp 1   │     │ Stamp 2   │
│ (Region1) │     │ (Region2) │
│           │     │           │
│┌────────┐ │     │┌────────┐ │
││ Cell 1A ││     ││ Cell 2A ││
│├────────┤ │     │├────────┤ │
││ Cell 1B ││     ││ Cell 2B ││
│└────────┘ │     │└────────┘ │
│           │     │           │
│ Services: │     │ Services: │
│ - Huginn  │     │ - Huginn  │
│ - Vanir   │     │ - Vanir   │
│ - Forseti │     │ - Forseti │
│ - Brokkr  │     │ - Brokkr  │
└───────────┘     └───────────┘
```

## Development Profiles

### Local Development (Docker Compose)
```bash
docker-compose -f docker-compose.dev.yml up
# Includes: Huginn, Vanir, Yggdrasil, Forseti, YugabyteDB, immuDB, Vault, Jaeger
```

### Testing (In-Memory / H2)
```bash
mvn verify -Ptest
# Runs with H2 in PostgreSQL mode, no external dependencies
```

### Staging / Production
```bash
kubectl apply -k k8s/overlays/staging/
# Deploys full stack via Sindri/Brokkr operators on Kubernetes
```

## Roadmap

### v2.0 (Current)
- Consolidate 11 modules → 7 core modules
- Vanir absorbs Mimir + Heimdall
- Yggdrasil with 3 sub-components
- Forseti with settlement + clearing split

### v2.1 (Q2 2026)
- Muninn offline-first SDK for edge devices
- Yggdrasil-Proxy sidecar pattern maturity
- Advanced routing ML models in Muninn

### v2.2+ (H2 2026)
- Multi-currency support in Forseti
- Real-time FX in Huginn
- Decentralized identity (SPIFFE) expansion
- GraphQL layer for complex queries (Vanir)

## Service Dependencies

```
Huginn ──gRPC──> Yggdrasil, Vanir, Forseti, Svalinn
Vanir  ──gRPC──> Yggdrasil, Svalinn
Forseti ──gRPC──> Yggdrasil, Huginn, Svalinn
Yggdrasil ──────> YugabyteDB, immuDB
Svalinn ────────> Vault
Muninn (SDK)────> Huginn (embedded in clients)
Sindri/Brokkr──> Kubernetes API
```

## Naming Convention

- **Java Services:** PascalCase, Nordic Mythology (Huginn, Yggdrasil, Svalinn)
- **Sub-components:** `{Service}-{Function}` in kebab-case (e.g., `yggdrasil-cache`, `forseti-settlement`)
- **Operators:** Sindri (provisioner), Brokkr (localizer) — merged operator crate
- **APIs:** RESTful, versioned (`/api/v1/`, `/api/v2/`), OpenAPI documented
- **Packages:** `com.bifrost.{module}.*` (e.g., `com.bifrost.huginn.*`, `com.bifrost.vanir.protocols.*`)

## Performance Targets (SLA)

| Métrica | Target | Módulo |
|---------|--------|--------|
| Transaction Latency (p99) | < 100ms | Huginn |
| Settlement Processing | < 2s per batch | Forseti |
| Master Data Lookup | < 5ms (cached) | Vanir |
| Cache Hit Rate | > 98% | Yggdrasil |
| Operator Reconciliation | < 30s | Sindri/Brokkr |
| TPS (throughput) | > 10k | Huginn |

---

**Last Updated:** 2026-02-18  
**Version:** v2.0  
**Owner:** Bifrost Platform Team
