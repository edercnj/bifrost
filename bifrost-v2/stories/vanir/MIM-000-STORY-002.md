# MIM-000 / STORY-002: BIN Service (High-Performance Lookup)

**Epic:** MIM-000 — Fundação Mimir
**Status:** Draft
**Priority:** P0 (SLA Critical)
**Blocked By:** STORY-001
**Author:** Bifrost Payments Team

---

## Objetivo

Implementar **BIN Service**, um serviço de baixa latência (< 5ms P99) para lookup de **BINs (Bank Identification Numbers)** com **cache hierárquico**:
- **L1:** In-memory cache (application)
- **L2:** Dragonfly (distributed Redis-compatible)
- **L3:** PostgreSQL (source-of-truth)

**RULE-MIM-01:** Latência P99 < 5ms

---

## Contexto

Um BIN (primeiros 6-8 dígitos do PAN) identifica o banco emissor do cartão:
- **Emissor:** "Banco do Brasil", "Caixa", "Itaú"
- **Produto:** Visa, Mastercard, Elo, Amex
- **Tipo:** Debit, Credit, Prepaid, Corporate
- **País:** ISO 3166 (BRA, USA, etc)
- **Risco:** para scoring de fraude

Durante autorização de transação, o Huginn consulta Mimir para:
1. Validar se BIN é válido
2. Rotear para bandeira correta
3. Aplicar regras de risco específicas do banco/produto
4. Aceitar/rejeitar offline

**Requisito:** Latência < 5ms P99 garante que BIN lookup não seja gargalo da autorização.

---

## Especificação

### 1. Data Model (PostgreSQL)

```sql
CREATE TABLE simulator.bin_records (
    id BIGSERIAL PRIMARY KEY,

    -- Identification
    bin VARCHAR(8) NOT NULL,              -- 6-8 digits, UNIQUE
    issuer_name VARCHAR(100) NOT NULL,    -- "Banco do Brasil"
    issuer_country VARCHAR(3) NOT NULL,   -- ISO 3166-1 alpha-3 "BRA"

    -- Card Product
    card_type VARCHAR(20) NOT NULL,       -- DEBIT, CREDIT, PREPAID, CORPORATE
    product_code VARCHAR(50) NOT NULL,    -- "Visa Electron", "Mastercard"
    card_brand VARCHAR(20) NOT NULL,      -- VISA, MASTERCARD, ELO, AMEX

    -- Features
    cde BOOLEAN NOT NULL DEFAULT false,   -- Co-branded Debit Eligible
    risk_level VARCHAR(20) NOT NULL DEFAULT 'MEDIUM',  -- LOW, MEDIUM, HIGH (STORY-001 missing field)
    issuer_id VARCHAR(50),                 -- Internal issuer reference (STORY-001 missing field)

    -- Velocity Fraud Check (JSONB for flexibility)
    velocity_check JSONB NOT NULL DEFAULT '{"enabled": false}',  -- STORY-001 missing field

    -- Metadata
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',  -- ACTIVE, DEPRECATED
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    created_by VARCHAR(100),
    updated_by VARCHAR(100)
);

CREATE UNIQUE INDEX uq_bin ON simulator.bin_records (bin) WHERE status = 'ACTIVE';
CREATE INDEX idx_bin_brand ON simulator.bin_records (card_brand, status);
CREATE INDEX idx_bin_issuer ON simulator.bin_records (issuer_country, status);
```

### 2. Microservice (Java 21 + Quarkus)

#### BinRecord DTO

```java
@RegisterForReflection
public record BinRecord(
    Long id,
    String bin,
    String issuerName,
    String issuerCountry,
    String cardType,
    String productCode,
    String cardBrand,
    boolean cde,
    String riskLevel,
    String issuerId,
    Map<String, Object> velocityCheck,
    String status,
    OffsetDateTime createdAt
) {}
```

#### BinRepository

```java
@ApplicationScoped
public class BinRepository implements PanacheRepository<BinEntity> {

    public Optional<BinRecord> findByBin(String bin) {
        return find("bin = ?1 and status = ?2", bin, "ACTIVE")
            .firstResultOptional()
            .map(BinEntityMapper::toDomain);
    }

    public List<BinRecord> findByBrand(String cardBrand) {
        return find("cardBrand = ?1 and status = ?2", cardBrand, "ACTIVE")
            .list()
            .stream()
            .map(BinEntityMapper::toDomain)
            .toList();
    }
}
```

#### BinService (L1 + L2 Cache)

```java
@ApplicationScoped
public class BinService {

    private static final Logger LOG = LoggerFactory.getLogger(BinService.class);
    private static final int L1_CACHE_SIZE = 10_000;
    private static final Duration L1_TTL = Duration.ofHours(24);

    @Inject
    BinRepository repository;

    @Inject
    @Named("dragonfly")
    DragonflyCache dragonfly;  // L2 cache

    private final LoadingCache<String, Optional<BinRecord>> l1Cache;

    public BinService() {
        this.l1Cache = CacheBuilder.newBuilder()
            .maximumSize(L1_CACHE_SIZE)
            .expireAfterWrite(L1_TTL)
            .recordStats()
            .build(new CacheLoader<String, Optional<BinRecord>>() {
                @Override
                public Optional<BinRecord> load(String bin) {
                    // Fallthrough: L1 miss -> try L2
                    return loadFromL2(bin);
                }
            });
    }

    /**
     * Lookup BIN com failover: L1 → L2 → L3
     * Target: < 5ms P99
     */
    public Optional<BinRecord> lookupBin(String bin) {
        try {
            return l1Cache.get(bin);
        } catch (Exception e) {
            LOG.error("L1 cache error for BIN {}, falling back to L3", bin, e);
            return repository.findByBin(bin);
        }
    }

    private Optional<BinRecord> loadFromL2(String bin) {
        try {
            var cached = dragonfly.get("bin:" + bin, BinRecord.class);
            if (cached.isPresent()) {
                return cached;
            }
        } catch (Exception e) {
            LOG.warn("L2 cache error for BIN {}", bin, e);
        }

        // L3: PostgreSQL
        var result = repository.findByBin(bin);

        // Async populate L2
        if (result.isPresent()) {
            dragonfly.set("bin:" + bin, result.get(), Duration.ofHours(24));
        }

        return result;
    }

    /**
     * Bulk lookup para inicializar L1 cache (e-commerce batch processing)
     */
    public Map<String, BinRecord> bulkLookup(List<String> bins) {
        return bins.stream()
            .collect(Collectors.toMap(
                bin -> bin,
                this::lookupBin,
                (a, b) -> a.or(() -> b),
                HashMap::new
            ));
    }

    /**
     * Invalidar caches quando BIN é atualizado
     */
    public void invalidateCache(String bin) {
        l1Cache.invalidate(bin);
        dragonfly.delete("bin:" + bin);
    }

    /**
     * Métricas de cache
     */
    public CacheStats l1Stats() {
        return l1Cache.stats();
    }
}
```

### 3. REST API Endpoints

#### GET /api/v1/mimir/bins/{bin}
Lookup de BIN individual

**Response (200 OK):**
```json
{
  "bin": "411111",
  "issuerName": "Banco do Brasil",
  "issuerCountry": "BRA",
  "cardType": "DEBIT",
  "productCode": "Mastercard Debit",
  "cardBrand": "MASTERCARD",
  "cde": true,
  "riskLevel": "LOW",
  "issuerId": "BANCO_DO_BRASIL_001",
  "velocityCheck": {
    "enabled": true,
    "dailyLimit": 100,
    "monthlyLimit": 1000
  },
  "status": "ACTIVE",
  "createdAt": "2026-01-01T00:00:00Z"
}
```

**Response (404 Not Found):**
```json
{
  "type": "/errors/bin-not-found",
  "status": 404,
  "detail": "BIN 999999 not found or inactive"
}
```

#### POST /api/v1/mimir/bins/bulk
Lookup em batch (usado para pré-aquecer cache)

**Request:**
```json
{
  "bins": ["411111", "534192", "655037"]
}
```

**Response (200 OK):**
```json
{
  "results": {
    "411111": {
      "issuerName": "Banco do Brasil",
      "cardBrand": "MASTERCARD"
    },
    "534192": {
      "issuerName": "Caixa",
      "cardBrand": "MASTERCARD"
    },
    "655037": {
      "issuerName": "Itaú",
      "cardBrand": "VISA"
    }
  },
  "notFound": []
}
```

### 4. gRPC Endpoints

```protobuf
service BinService {
    rpc LookupBin(LookupBinRequest) returns (BinRecordResponse);
    rpc BulkLookupBins(BulkLookupBinsRequest) returns (BulkLookupBinsResponse);
    rpc InvalidateCache(InvalidateCacheRequest) returns (google.protobuf.Empty);
    rpc GetCacheStats(google.protobuf.Empty) returns (CacheStatsResponse);
}

message LookupBinRequest {
    string bin = 1;
}

message BinRecordResponse {
    string bin = 1;
    string issuer_name = 2;
    string card_brand = 3;
    string card_type = 4;
    string risk_level = 5;
    map<string, string> velocity_check = 6;
    string status = 7;
}

message CacheStatsResponse {
    int64 l1_requests = 1;
    int64 l1_hits = 2;
    double l1_hit_rate = 3;
    int64 l1_size = 4;
    int64 l1_max_size = 5;
}
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: BIN Service Performance & Caching

  Scenario: Single BIN lookup respects P99 < 5ms SLA
    Given Dragonfly populated com 10M BINs
    And L1 cache aquecido com 80% dos lookups
    When requesto BIN "411111" 1000x
    Then latência P99 < 5ms
    And L1 hit rate > 95%

  Scenario: L2 (Dragonfly) fallback se L1 miss
    Given L1 cache com BINs: [111111, 222222]
    And Dragonfly com BINs: [111111, 222222, 333333]
    And PostgreSQL com todos 3 BINs
    When requesto BIN "333333" (L1 miss)
    Then latência < 50ms (L2 hit)
    And L1 é pre-aquecido com resultado

  Scenario: L3 (PostgreSQL) fallback se ambos miss
    Given L1 vazio, L2 vazio
    And PostgreSQL com BIN "444444"
    When requesto BIN "444444" (cold start)
    Then latência < 500ms (database roundtrip)
    And resultado é retornado corretamente

  Scenario: Cache invalidation propaga
    Given BIN "555555" em todos 3 caches
    When admin atualiza BIN "555555" via API
    Then API call dispara invalidateCache("555555")
    And L1 e L2 são limpos
    And próximo lookup refetch de PostgreSQL

  Scenario: Bulk lookup pré-aquece caches
    Given 1000 BINs solicitados via bulk lookup
    When envio POST /api/v1/mimir/bins/bulk
    Then resposta é 200 OK
    And L1 + L2 são preenchidos com resultados
    E próximos lookups são < 1ms (L1 hit)

  Scenario: BIN não encontrado
    Given BIN "999999" não existe
    When requesto BIN "999999"
    Then resposta é 404
    And erro é cacheado para evitar repeated L3 lookups
```

---

## Componentes Envolvidos

| Componente | Responsabilidade |
|-----------|------------------|
| PostgreSQL | Source-of-truth (L3) |
| Dragonfly | Cache distribuído (L2), invalidação pub/sub |
| Quarkus/Java | L1 cache (in-process), lógica de lookup |
| RabbitMQ | Notificação de mudanças BIN (opcional, para múltiplos instances) |

---

## Sub-tarefas

- [ ] **TASK-001:** Implementar Flyway migration (V2__bin_records.sql)
- [ ] **TASK-002:** Implementar JPA Entity (BinEntity) + Mapper
- [ ] **TASK-003:** Implementar BinRepository com Panache
- [ ] **TASK-004:** Implementar Guava LoadingCache (L1)
- [ ] **TASK-005:** Integração com Dragonfly (L2)
- [ ] **TASK-006:** REST endpoint GET /api/v1/mimir/bins/{bin}
- [ ] **TASK-007:** REST endpoint POST /api/v1/mimir/bins/bulk
- [ ] **TASK-008:** gRPC service (BinService.proto)
- [ ] **TASK-009:** OpenTelemetry metrics (cache hits, latency histogram)
- [ ] **TASK-010:** Testes unitários + integração (latency benchmarks)
- [ ] **TASK-011:** Smoke tests (load test 10M BINs)

---

## Métricas & Observabilidade

### OpenTelemetry Metrics

```java
@ApplicationScoped
public class BinMetrics {
    @Inject Meter meter;

    private final LongHistogram binLookupDuration;
    private final LongCounter binLookupHits;
    private final LongCounter binLookupMisses;
    private final LongUpDownCounter l1CacheSize;

    BinMetrics(Meter meter) {
        this.binLookupDuration = meter.histogramBuilder("mimir.bin.lookup.duration")
            .setUnit("ms")
            .ofLongs()
            .build();

        this.binLookupHits = meter.counterBuilder("mimir.bin.lookup.hits")
            .build();

        this.binLookupMisses = meter.counterBuilder("mimir.bin.lookup.misses")
            .build();

        this.l1CacheSize = meter.upDownCounterBuilder("mimir.bin.l1_cache.size")
            .build();
    }
}
```

### SLOs

| SLI | SLO | Medição |
|-----|-----|---------|
| Latência P99 | < 5ms | `histogram_quantile(0.99, mimir_bin_lookup_duration)` |
| Hit Rate L1 | > 95% | `mimir_bin_lookup_hits / (mimir_bin_lookup_hits + mimir_bin_lookup_misses)` |
| Availability | > 99.95% | Uptime de L2 (Dragonfly) + L3 (PostgreSQL) |

---

## Arquitetura Física

```mermaid
graph LR
    Client["Client<br/>(Huginn Authorizer)"]

    subgraph "BIN Service"
        Rest["REST Layer<br/>(JAX-RS)"]
        gRPC["gRPC Layer"]
        Service["BinService<br/>(Lookup Logic)"]
        L1["L1 Cache<br/>(Guava<br/>10K entries)"]
    end

    L2["Dragonfly<br/>(Redis)<br/>L2 Cache"]
    L3["PostgreSQL<br/>(Source Truth)"]
    RMQ["RabbitMQ<br/>(Invalidation)"]

    Client -->|REST or gRPC| Rest
    Client -->|gRPC| gRPC
    Rest --> Service
    gRPC --> Service

    Service -->|Query| L1
    L1 -->|Miss| L2
    L2 -->|Miss| L3
    L3 -->|Update| RMQ
    RMQ -->|Invalidate| L1
    RMQ -->|Invalidate| L2

    style L1 fill:#4A90E2,color:#fff
    style L2 fill:#F5A623,color:#000
    style L3 fill:#7ED321,color:#000
```

---

## Referências

- [STORY-001 (EMV Tables)](./STORY-001.md)
- [MIM-000 Epic](./MIM-000.md)
- Guava Caching: https://github.com/google/guava/wiki/CachesExplained
- Dragonfly: https://www.dragonflydb.io/
