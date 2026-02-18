# Vanir — Architecture Overview (v2)

> **Versão:** 2.0 | **Última atualização:** Fevereiro 2026
> **Consolidação:** Vanir v1 + Mimir v1 + Heimdall v1 (3 módulos → 1)
> **Estratégia de absorção:** 3 arquivos ARCHITECTURE-OVERVIEW.md + 9 componentes + 1 flows consolidados em um único documento
> **Referência global:** [PLATFORM-ARCHITECTURE.md](../../PLATFORM-ARCHITECTURE.md)

---

## 1. Sumário Executivo

O **Vanir v2** é o **Hub de Dados Mestre + Centro de Protocolos de Pagamento + Publicador de Topologia** da plataforma Bifrost. Consolida três domínios independentes em um único microsserviço com três portas de saída distintas:

1. **Master Data Hub (ex-Vanir v1):** Autoridade sobre Merchants, Devices/Terminais, Produtos, Regras de Placement
2. **Payment Protocol Center (ex-Mimir v1):** Custódia de BINs, AIDs, CAPKs, TACs, Kernels EMV
3. **Topology Publisher (ex-Heimdall v1):** Gerador de mapas de topologia assinados para distribução global via CDN

Implementa o padrão **Oracle** (entrada de usuário → processamento determinístico → saída para blockchain global) e garante que todos os participantes da rede tenham uma **fonte única de verdade** para configuração, roteamento e autenticação.

---

## 2. Domínios Internos

### 2.1 Master Data (ex-Vanir)

**Responsabilidades:**
- Gestão de ciclo de vida de Merchants (cadastro, ativação, suspensão, término)
- Associação de Devices/Terminais e validação de identidade criptográfica
- Configuração de Activation Policies (quais produtos estão habilitados)
- Cálculo de Placement Rules para decisão de Home Stamp por região
- Replicação de dados para múltiplos Stamps (Event-Driven)

**Entidades Chave:**
- **Merchant:** Entidade de negócio (titular do CNPJ ou CPF). Status: Pending → Active → Suspended → Terminated.
- **Store:** Loja física (filial de um Merchant). Pode operar múltiplos Terminais.
- **Terminal:** Dispositivo de pagamento (POS, Smartphone, SoftPOS). Possui certificado X.509 único.
- **ActivationPolicy:** Define quais produtos (Crédito, Débito, PIX, Voucher) estão habilitados e janelas temporais.
- **PlacementRule:** Regra que determina o Home Stamp baseado em País/Região/MCC.

**Fluxos Críticos:**
- **Onboarding:** Validação KYB (Receita Federal) → Decisão de Home Stamp → Emissão de Certificados (Svalinn)
- **Suspensão:** Mudança de status → Bulk Revocation de certificados → Notificação aos Stamps (< 5s P99)
- **Re-homing:** Migração de Merchant de um Stamp para outro sem downtime perceptível

### 2.2 Payment Protocols (ex-Mimir)

**Responsabilidades:**
- Gestão centralizada de BINs (6-8 primeiros dígitos do PAN) com informações de emissor, país, tipo de produto
- Manutenção de AIDs (Application Identifiers) para cada bandeira, com suporte a 8 kernels EMV
- Armazenamento de CAPKs (Certification Authority Public Keys) com validade e revogação
- Configuração de TACs (Terminal Action Codes) para risco e Floor Limits
- Ingestão de Mandates de Card Schemes (Visa, Mastercard, Elo, Amex)
- **BIN Lookup Performance:** < 5ms P99 (com cache L1 + L2)

**Tabelas Gerenciadas:**
- **AIDs:** Application Identifier, kernels, contactless support, priority
- **CAPKs:** Índice, chave pública, expiração, status de revogação
- **BINs:** Faixas de BIN, informações de emissor, país, tipo de produto (debit/credit/prepaid/commercial)
- **TACs:** Terminal Action Codes para cada kernel (bitmaps de decisão)
- **Kernel Configs:** Parâmetros por kernel EMV (K1-K7 + KC para Elo)

**Ingestão de Dados:**
- **Mimir Ingester:** Pipeline Python/Airflow que consome CSVs/XMLs de bandeiras e normaliza para BD
- **Idempotência:** Checksum MD5 para evitar duplicação de arquivos já processados
- **Vault Integration:** Credenciais SFTP armazenadas em HashiCorp Vault

### 2.3 Topology Publishing (ex-Heimdall)

**Responsabilidades:**
- Geração de mapas de topologia estáticos (JSON assinados) que mapeiam Merchant → Cell
- Publicação em MinIO Global (no Stamp‑MGMT) como origin HTTP canônico
- Invalidação de cache CDN (Cloudflare) quando mudanças ocorrem
- Distribuição de CRLs (Certificate Revocation Lists) junto com mapas
- **Client-Side Load Balancing:** Delegação de roteamento ao Muninn SDK via assinatura ECDSA P-256

**Componentes:**
- **Heimdall Publisher:** Worker que consome eventos de infraestrutura (Brokkr) e placement (Vanir), regera mapas, assina e publica
- **Heimdall Origin:** MinIO Global + Ingress em Kubernetes no Stamp‑MGMT (origem canônica)
- **Heimdall Seed Servers:** Fallback via GeoDNS para bootstrapping e mitigação de falhas de CDN
- **Key Distribution:** Rotação de chaves sem atualizar binários do SDK (Chain of Trust)

**Modelo de Topologia:**
```json
{
  "meta": { "version": "v56-2025-11-27", "ttl": 3600 },
  "home_cell": { "id": "Cell-01", "region": "us-east-1", "endpoint": "https://cell01.bifrost.api" },
  "spare_cells": [{ "id": "Cell-02", "role": "failover" }],
  "integrity": { "alg": "ES256", "kid": "key-us-v1", "signature": "MEUCIQ..." }
}
```

---

## 3. Componentes e Deploy

### 3.1 vanir-core

**Tipo:** Java Service (Quarkus 3.17.x)
**Domínios:** Master Data + Payment Protocols + Topology
**Responsabilidade:** Motor de processamento de domínio para todos os 3 domínios

**Funcionalidades:**
- **Command Processor:** Consome comandos da API (RabbitMQ) e executa lógica de negócio
- **Placement Engine:** Calcula Home Stamp baseado em regras e capacidade de Stamps (Sindri)
- **Onboarding:** Validação KYB, emissão de certificados (Svalinn), replicação para Stamps
- **Suspensão/Revogação:** Bulk revocation assíncrona com retry exponencial
- **BIN Service:** Consultas de BIN com cache L1 (Caffeine) + L2 (Dragonfly)
- **Mandate Processor:** Validação e aplicação de mandates de bandeiras com auditoria

**Configuração Crítica:**
```properties
simulator.socket.port=8583
quarkus.datasource.jdbc.url=${DB_URL:jdbc:postgresql://localhost:5432/simulator}
quarkus.otel.enabled=true
```

### 3.2 vanir-api

**Tipo:** Java Service (Quarkus 3.17.x)
**Domínios:** Master Data + Payment Protocols
**Responsabilidade:** Gateway REST + gRPC para gestão e consulta de dados

**Interfaces:**
- **REST:** `/v1/merchants`, `/v1/terminals`, `/v1/tables` (Parameter Load)
- **gRPC:** `TopologyRegistry` (integração com Brokkr), `MimirService` (consultas de BIN)
- **GraphQL:** Plano de controle para operadores (Backoffice)

**Padrões:**
- **Caminho de Escrita:** Assíncrono (202 Accepted) → RabbitMQ → vanir-core
- **Caminho de Leitura:** Síncrono (GET) → Sidecar YugabyteDB → Cliente
- **Circuit Breaker:** SmallRye Fault Tolerance para chamadas ao Sidecar (timeout 5s)

### 3.3 vanir-controller

**Tipo:** Java Service (Quarkus 3.17.x + Debezium 2.5.x)
**Domínios:** Master Data + Payment Protocols + Topology
**Responsabilidade:** CDC (Change Data Capture) + Topology Publisher + Python Ingester

**Sub-componentes:**

#### 3.3.1 vanir-cdc-worker
- **Tail WAL:** Conecta ao Replication Slot do YugabyteDB
- **Transformação:** DB Row → CloudEvent (Protobuf)
- **Publicação:** RabbitMQ exchange `vanir.events` (routing keys: `merchant.created`, `merchant.suspended`, `capk.revoked`, etc.)
- **Checkpointing:** LSN salvo a cada batch para recuperação

#### 3.3.2 heimdall-publisher (Topology Worker)
- **Consumer:** Escuta eventos `CellUp` (Brokkr) e `HomeAssigned` (Vanir)
- **Builder:** Reconstrói mapa de topologia (JSON) incluindo Merchant → Cell
- **Signer:** ECDSA P-256 (SHA-256) via HashiCorp Vault (Transit Engine)
- **Publisher:** Upload para MinIO Global + Purge CDN (< 2s P99)
- **Assinatura:** Incluída em campo `integrity.signature`, validável no SDK via `heimdall-verifier-lib`

#### 3.3.3 mimir-ingester (Python Worker)
- **Extract:** SFTP (Visa VGR, Mastercard, Elo), API Upload, Webhooks de schemes
- **Transform:** Pandas normalization de CSVs/XMLs para parquet
- **Validate:** Schema validation, checksum check (idempotência)
- **Load:** YugabyteDB INSERT com transações, audit logging
- **Schedule:** Airflow DAG diária

---

## 4. Fluxos Dinâmicos

### 4.1 Fluxo de Onboarding (Master Data)

```
1. Operador / ERP → Vanir API: CreateMerchant (CNPJ, endereco, MCC)
2. Vanir API: Valida JSON Schema → Publica RabbitMQ: "merchant.create" (202 Accepted)
3. Vanir Core: Consome comando
4. Vanir Core: Valida CNPJ (Receita Federal)
5. Vanir Core: Placement Engine (ex: Sp → br-se1, Frankfurt → eu-central1)
6. Vanir Core: Persist Merchant (status=PENDING)
7. Vanir Core: Chama Svalinn.issueCertificates()
8. Vanir Core: Publica RabbitMQ: "merchant.activated"
9. Vanir CDC: Captura change, transforma em CloudEvent
10. Vanir CDC: Publica RabbitMQ: "merchant.activated" (evento de domínio)
11. Heimdall Publisher: Escuta "merchant.activated", reconstrói topology-map
12. Heimdall Publisher: Assina com Svalinn, publica MinIO (s3://topology-bucket/v1/{region}/{merchant_id}.json)
13. Heimdall Publisher: Invalida cache CDN (Cloudflare Purge)
14. Catalog Services (cada Stamp): Consome "merchant.activated", materializa localmente
15. Muninn SDK: GET /topology (próximo boot) → CDN / Seed → Valida assinatura → Usa mapa
```

### 4.2 Fluxo de Suspensão (Master Data)

```
1. Compliance team: Marca Merchant como fraudulent (manual ou Risk Engine)
2. Vanir API: PUT /v1/merchants/{id}/status → RabbitMQ: "merchant.suspend"
3. Vanir Core: Valida permissões (RBAC)
4. Vanir Core: UPDATE merchants SET status=SUSPENDED
5. Vanir Core: Chama Svalinn.bulkRevoke(merchant_id) → Revoga todos certificados
6. Vanir Core: Publica RabbitMQ: "merchant.suspended"
7. Vanir CDC: Captura change, transforma em CloudEvent
8. Heimdall Publisher: Reconstrói topology-map (remove Merchant de rotas)
9. Heimdall Publisher: Invalida cache CDN
10. Stamps: Consomem "merchant.suspended", invalidam cache L1/L2
11. Muninn SDK: GET /topology → Reconstrói mapa sem esse Merchant
```

### 4.3 Fluxo de BIN Lookup (Payment Protocols)

```
1. Huginn (autorizador): Recebe PAN "411111...", extrai BIN "411111"
2. Huginn: Chama Vanir gRPC: LookupBIN("411111")
3. Vanir API: Consulta cache L1 (Caffeine, 5 min)
   - HIT: Retorna em < 1ms
   - MISS:
     a. Consulta cache L2 (Dragonfly, 1h)
        - HIT: Popula L1, retorna em < 3ms
        - MISS:
          i. Consulta YugabyteDB: SELECT * FROM bin_ranges WHERE bin_low <= ? AND bin_high >= ?
          ii. Popula L2, popula L1
          iii. Retorna em < 10ms
4. Vanir API: Retorna BinInfo { scheme_id, issuer_name, country_code, product_type, routing_hints }
5. Huginn: Usa scheme_id para selecionar AID / Kernel
```

### 4.4 Fluxo de Publicação de Topologia (Topology)

```
1. Brokkr Operator: Detecta Cell-99 ativa → Publica RabbitMQ: "infrastructure.cell_up" { cell_id, endpoints }
2. Vanir API: Recebe atualização de placement → Publica RabbitMQ: "merchant.home_assigned" { merchant_id, cell_id }
3. Heimdall Publisher: Consome ambos os eventos
4. Heimdall Publisher: Reconstrói JSON de topologia (v57)
5. Heimdall Publisher: Chama Svalinn.sign(hash_json) → Retorna assinatura ECDSA
6. Heimdall Publisher: Upload MinIO: PUT /topology-bucket/v1/us-east-1/shard_{hash}/merchant-123.json
7. Heimdall Publisher: Invalida CDN: POST /api/v4/purge { paths: ["/topology-bucket/v1/*"] }
8. CDN: Invalida cache por tag (surrogate key: merchant-id-123)
9. Muninn SDK (próximo GET /topology): Busca CDN → Valida assinatura com keyring → Usa mapa
10. Seed Nodes (fallback): Sincronizam MinIO a cada 60s
```

### 4.5 Fluxo de Ingestão de Mandates (Payment Protocols)

```
1. Visa / Mastercard: Publica arquivo CSV/XML no SFTP ou via Webhook
2. Mimir Ingester (Airflow DAG diária): Detecta novo arquivo
3. Extract (Python): Baixa arquivo do SFTP com credenciais do Vault
4. Transform (Pandas): Normaliza CSV para formato padrão (BIN ranges, AIDs, CAPKs)
5. Validate (Python): Schema validation, checksum (MD5) para idempotência
6. Load (Python): INSERT ou UPDATE em YugabyteDB (transacional)
7. Audit: Log de cada insert/update com schema/checksum/operator
8. Vanir CDC: Captura changes de CAPK/AID/BIN
9. Vanir CDC: Publica RabbitMQ: "protocol.capk_created" ou "protocol.mandate_applied"
10. Heimdall Publisher: Reconstrói tabelas (se necessário) e invalida CDN
11. Terminal: Sincroniza tabelas com Parameter Load (GET /v1/tables/download)
```

---

## 5. Interfaces e Contratos

### 5.1 REST API (vanir-api)

**Master Data:**
```
POST   /v1/merchants                    → CreateMerchantRequest → 202 Accepted
GET    /v1/merchants/{id}               → MerchantResponse
PUT    /v1/merchants/{id}               → UpdateMerchantRequest → 200 OK
DELETE /v1/merchants/{id}               → 204 No Content (soft delete)

POST   /v1/merchants/{id}/terminals     → CreateTerminalRequest → 201 Created
GET    /v1/terminals/{tid}              → TerminalResponse
```

**Payment Protocols:**
```
GET    /v1/tables/check                 → { latest_version, has_update }
GET    /v1/tables/download              → Binary Protobuf package (AIDs, CAPKs, BINs)
GET    /v1/bins/lookup?bin=411111       → BinInfo (schema, issuer, country, product_type)
```

### 5.2 gRPC Services (vanir-core)

```protobuf
service VanirMasterDataService {
  rpc GetMerchant(GetMerchantRequest) returns (MerchantDTO);
  rpc ListMerchants(ListMerchantsRequest) returns (PaginatedMerchantsResponse);
}

service MimirProtocolService {
  rpc LookupBIN(LookupBINRequest) returns (BinInfo);
  rpc GetTablePackage(GetTablePackageRequest) returns (TablePackage);
  rpc ListCAPKs(ListCAPKsRequest) returns (ListCAPKsResponse);
}

service HeimdallTopologyRegistry {
  rpc RegisterCell(CellUpEvent) returns (RegisterResponse);
  rpc AssignHome(HomeAssignedEvent) returns (AssignResponse);
}
```

### 5.3 RabbitMQ Events

| Exchange | Routing Key | Payload | Produtor | Consumidor |
|----------|-------------|---------|----------|-----------|
| `vanir.commands` | `merchant.create` | CreateMerchantCommand | Vanir API | Vanir Core |
| `vanir.events` | `merchant.activated` | MerchantActivatedEvent | Vanir CDC | Stamps, Heimdall |
| `vanir.events` | `merchant.suspended` | MerchantSuspendedEvent | Vanir CDC | Stamps, Heimdall |
| `mimir.events` | `protocol.capk_created` | CapkCreatedEvent | Vanir CDC | Heimdall, Audit |
| `mimir.events` | `mandate.applied` | MandateAppliedEvent | Mimir Ingester | Audit |
| `heimdall.events` | `topology.published` | TopologyPublishedEvent | Heimdall Publisher | Muninn SDK (pull) |

### 5.4 Topologia JSON (Signed)

```json
{
  "$schema": "http://bifrost.io/schemas/topology-v2.json",
  "meta": { "version": "v56-2025-11-27", "ttl": 3600 },
  "home_cell": {
    "id": "Cell-01",
    "region": "us-east-1",
    "endpoint": "https://cell01.bifrost.api",
    "weight": 100
  },
  "spare_cells": [{ "id": "Cell-02", "role": "failover" }],
  "integrity": {
    "alg": "ES256",
    "kid": "key-us-v1",
    "signature": "MEUCIQ..."
  }
}
```

---

## 6. Dependências Explícitas

| Componente | Criticidade | Impacto da Falha | Mitigação |
|-----------|-------------|------------------|-----------|
| **YugabyteDB Global** | Crítica | Perda de persistência | Failover automático (multiregion) |
| **RabbitMQ** | Alta | CDC e replicação param | Buffer no Sidecar, retry com backoff |
| **HashiCorp Vault** | Crítica | Não consegue assinar mapas/certificados | Chaves pré-cacheadas (grace period 24h) |
| **MinIO Global** | Crítica | Falha na origem de topologia | Fallback via Seed Nodes |
| **Sindri** | Média | Não consegue verificar capacidade de Stamps | Cache local de Stamps (TTL 5min) |
| **Svalinn** | Média | Revogação falha | Retry com backoff exponencial |
| **Cloudflare CDN** | Baixa | Apenas latência/custo; mapas disponíveis via MinIO | Fallback automático a MinIO Origin |

---

## 7. Métricas e SLOs

### 7.1 Métricas Críticas

| Métrica | Tipo | SLO | Alerta Threshold |
|---------|------|-----|-----------------|
| `vanir_active_merchants` | Gauge | — | — |
| `vanir_bin_lookup_latency_ms` | Histogram | P99 < 5ms | > 10ms |
| `vanir_replication_lag_seconds` | Histogram | P99 < 5s | > 10s |
| `heimdall_topology_generation_seconds` | Histogram | < 2s | > 5s |
| `heimdall_signing_errors_total` | Counter | 0% | > 0 |
| `heimdall_cdn_purge_latency_seconds` | Histogram | < 3s | > 5s |
| `mimir_mandate_ingestion_total` | Counter | — | — |

### 7.2 SLOs

| Categoria | SLI | Meta | Janela |
|-----------|-----|------|--------|
| **Disponibilidade (API)** | Taxa de requisições com sucesso | 99.9% | 30 dias |
| **Latência (BIN Lookup)** | P99 de LookupBIN | < 5ms | 5 min |
| **Latência (Replicação)** | P99 de lag Vanir → Stamp | < 5s | 5 min |
| **Freshness (Topologia)** | Idade do mapa na CDN | < 5min | 5 min |
| **Integridade (Assinatura)** | Taxa de assinaturas válidas | 100% | 24h |

---

## 8. Arquitetura de Segurança

### 8.1 Assinatura de Topologia (ECDSA P-256)

- **Algoritmo:** ES256 (ECDSA com SHA-256)
- **Curva:** P-256 (segurança equivalente a RSA-3072, chaves menores para mobile)
- **Key Management:** Chaves regionais isoladas (BR, US, EU)
- **Rotação:** 24h grace period com chain of trust

### 8.2 Dados Sensíveis

| Dado | Pode Logar? | Pode Persistir? | Pode Expor na API? |
|------|------------|-----------------|-------------------|
| PAN | Mascarado (6+4) | Mascarado | Mascarado |
| PIN Block | ❌ NUNCA | ❌ NUNCA | ❌ NUNCA |
| CVV/CVC | ❌ NUNCA | ❌ NUNCA | ❌ NUNCA |
| CAPK | ✅ Sim | ✅ Sim | Apenas hash |
| BIN | ✅ Sim | ✅ Sim | ✅ Sim (no Parameter Load) |

---

## 9. Decisões Arquiteturais (ADRs)

| ID | Título | Decisão Resumida |
|----|--------|-----------------|
| ADR-VANIR-001 | Master Data Hub Centralizado | Vanir é source-of-truth único. Stamps são leitores (réplicas). Garante governança mas cria SPOF para cadastro. |
| ADR-MIMIR-002 | BIN Lookup < 5ms P99 | Cache L1 (Caffeine) + L2 (Dragonfly) obrigatório. YugabyteDB apenas como fallback. |
| ADR-HEIMDALL-003 | Client-Side Load Balancing | Topologia distribuída como JSON estático assinado. Muninn SDK faz roteamento local. Remove SPOF de LB. |
| ADR-HEIMDALL-004 | Integrity First, Confidentiality Second | JSON assinado > JSON encriptado. Atacante pode ler IPs (públicos) mas NÃO pode alterá-los. |
| ADR-MIMIR-005 | Python para ETL de Mandates | Uso de Python/Airflow/Pandas para ingestão de data science. Justificativa: ecossistema superior a Java para manipulação massiva. |
| ADR-VANIR-006 | Eventual Consistency para Stamps | P99 < 5s é suficiente. Não requer sync distribuída (2PC). Simplifica arquitetura drasticamente. |

---

## 10. Deployment e Operação

### 10.1 Build Profiles

| Ambiente | vanir-core | vanir-api | vanir-controller | Memória |
|----------|-----------|-----------|-----------------|---------|
| **Dev** | JVM | JVM | JVM | 512Mi |
| **Staging** | Native | Native | Native | 256Mi |
| **Prod** | Native | Native | Native | 256Mi |

### 10.2 Kubernetes (Kustomize)

```
k8s/base/
├── vanir-core/
│   ├── deployment.yaml (replicas: 2)
│   ├── service.yaml (gRPC + internal)
│   ├── configmap.yaml (rules, features)
├── vanir-api/
│   ├── deployment.yaml (replicas: 2)
│   ├── service.yaml (REST + gRPC)
├── vanir-controller/
│   ├── deployment.yaml (replicas: 1, CDC + Publisher)
│   ├── configmap.yaml (Debezium slots)
├── minio-global/
│   ├── statefulset.yaml (topology-bucket)
└── observability/
    ├── otel-collector-deployment.yaml
```

### 10.3 Health Checks

```yaml
livenessProbe:
  httpGet: /q/health/live
  initialDelaySeconds: 5
  periodSeconds: 10

readinessProbe:
  httpGet: /q/health/ready
  initialDelaySeconds: 3
  periodSeconds: 5

startupProbe:
  httpGet: /q/health/started
  initialDelaySeconds: 1
  periodSeconds: 2
  failureThreshold: 5 (< 100ms total para native)
```

---

## 11. Observabilidade (OpenTelemetry)

### 11.1 Spans Principais

```
vanir.merchant.onboarding (root)
├── vanir.placement.decision
├── svalinn.issue_certificates
├── vanir.persistence.save
└── heimdall.topology.rebuild
    ├── heimdall.signing.ecdsa
    └── minio.upload

vanir.bin.lookup
├── cache.l1.get (Caffeine)
├── cache.l2.get (Dragonfly)
└── db.query.select (YugabyteDB)
```

### 11.2 Métricas Obrigatórias

- `vanir_merchants_total` (gauge)
- `vanir_replication_lag_seconds` (histogram)
- `mimir_bin_cache_hit_ratio` (gauge, por tier)
- `heimdall_topology_generation_seconds` (histogram)
- `heimdall_signing_errors_total` (counter)

---

## 12. Roadmap (Fases Futuras)

1. **v2.1:** Suporte a Sealed Interfaces para múltiplos tipos de Rules Engine
2. **v2.2:** Cache distribuído (Redis Cluster) para BINs
3. **v2.3:** GraphQL API completa para Backoffice
4. **v3.0:** Separação de Topologia em microsserviço independente (Heimdall Standalone)

---

## Referências

- **Vanir v1 Architecture:** `/bifrost/Vanir/docs/ARCHITECTURE-OVERVIEW.md`
- **Mimir v1 Architecture:** `/bifrost/Mimir/docs/ARCHITECTURE-OVERVIEW.md`
- **Heimdall v1 Architecture:** `/bifrost/Heimdall/docs/ARCHITECTURE-OVERVIEW.md`
- **Platform Architecture:** `../../PLATFORM-ARCHITECTURE.md`
- **Bifrost Rules:** `../../.claude/rules/`
