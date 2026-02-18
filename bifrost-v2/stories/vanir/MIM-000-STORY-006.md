# MIM-000 / STORY-006: Observabilidade & SLIs/SLOs

**Epic:** MIM-000 — Fundação Mimir
**Status:** Draft
**Priority:** P2
**Blocked By:** STORY-001, STORY-002, STORY-005
**Author:** Bifrost Payments Team

---

## Objetivo

Implementar **observabilidade completa** do Mimir com:
- **OpenTelemetry** (Traces, Metrics, Logs)
- **SLIs/SLOs** (Service Level Indicators/Objectives)
- **Dashboards** (Grafana)
- **Alertas** (Prometheus AlertManager)

---

## Contexto

Mimir é crítico para autorização de transações. Performance e confiabilidade devem ser mensuráveis e alertáveis.

**SLOs de Mimir:**
- BIN Lookup: < 5ms P99 (RULE-MIM-01)
- Cache Hit Rate: > 95%
- Availability: > 99.95%
- Mandate Processing: > 99.9%

---

## Especificação

### 1. OpenTelemetry Metrics

**Dimensões:**
- `service.name`: "mimir"
- `service.version`: "${APP_VERSION}"
- `deployment.environment`: "dev|staging|prod"

**Métricas Obrigatórias:**

#### BIN Service
```
mimir.bin.lookup.duration (Histogram)
  attributes: [cache_layer, status]
  units: milliseconds
  buckets: [1, 2, 5, 10, 50, 100, 500]

mimir.bin.lookup.hits (Counter)
  attributes: [cache_layer]  # L1, L2, L3

mimir.bin.lookup.misses (Counter)
  attributes: [cache_layer]

mimir.bin.cache.size (UpDownCounter)
  attributes: [cache_layer]
```

#### EMV Tables
```
mimir.emv.aid.created (Counter)
mimir.emv.aid.updated (Counter)
mimir.emv.capk.imported (Counter)
mimir.emv.capk.rotated (Counter)
```

#### Mandate Processing
```
mimir.mandate.ingested.total (Counter)
  attributes: [source, status]  # source: VISA, MC, ELO

mimir.mandate.validation.duration (Histogram)
  attributes: [result]  # success, hmac_failure, parse_error

mimir.mandate.applied.total (Counter)
mimir.mandate.quarantined.total (Counter)
```

#### Parameter Load
```
mimir.package.published.total (Counter)
mimir.package.download.total (Counter)
  attributes: [version, terminal_count]

mimir.package.download.size (Histogram)
  units: bytes

mimir.package.rollout.percent (Gauge)
  attributes: [package_id]
```

#### CAPK Rollout
```
mimir.capk.rollout.duration (Histogram)
  attributes: [stage]  # CANARY, VALIDATING, SCALING_10, etc

mimir.capk.health.error_rate (Gauge)
  attributes: [capk_id]

mimir.capk.rollout.rollbacks (Counter)
```

### 2. Logging Estruturado

**JSON Format (Production):**
```json
{
  "timestamp": "2026-02-17T10:15:30.123Z",
  "level": "INFO",
  "logger": "com.bifrost.mimir.bin.BinService",
  "message": "BIN lookup completed",
  "span_id": "abc123def456",
  "trace_id": "xyz789uvw012",
  "service": "mimir",
  "bin": "411111",
  "cache_layer": "L1",
  "duration_ms": 2,
  "status": "hit"
}
```

### 3. Dashboards (Grafana)

#### Dashboard 1: "Mimir Overview"
- BIN Lookup Latency (P50, P95, P99)
- Cache Hit Rate (L1, L2)
- Mandate Ingestion Rate
- Error Rate
- Availability

#### Dashboard 2: "CAPK Rollout Status"
- Current Rollout Stage
- Rollout Percent
- Terminal Count per Stage
- Error Rate vs Threshold
- Time in Stage

#### Dashboard 3: "Parameter Load Distribution"
- Download Count by Version
- Download Size Distribution
- Rollout Progress Timeline
- Signature Validation Failures

### 4. SLOs & Alerts

```yaml
# Prometheus Recording Rules
groups:
- name: mimir_slos
  interval: 30s
  rules:
  - record: mimir:bin_lookup:p99
    expr: histogram_quantile(0.99, rate(mimir_bin_lookup_duration_ms[5m]))

  - record: mimir:cache_hit_rate:5m
    expr: |
      (
        sum(rate(mimir_bin_lookup_hits[5m]))
      ) / (
        sum(rate(mimir_bin_lookup_hits[5m])) +
        sum(rate(mimir_bin_lookup_misses[5m]))
      )

  - record: mimir:mandate_success_rate:5m
    expr: |
      sum(rate(mimir_mandate_applied_total[5m])) /
      (sum(rate(mimir_mandate_ingested_total[5m])) + 0.001)

  - record: mimir:availability:1h
    expr: |
      (1 - (increase(up{job="mimir"}==0[1h]) / 60))
```

```yaml
# Prometheus Alerts
groups:
- name: mimir_alerts
  rules:
  - alert: MimirBinLookupLatencyHigh
    expr: mimir:bin_lookup:p99 > 5
    for: 5m
    annotations:
      summary: "Mimir BIN lookup P99 > 5ms (SLA breach)"
      dashboard: "http://grafana/d/mimir-overview"

  - alert: MimirCacheHitRateLow
    expr: mimir:cache_hit_rate:5m < 0.95
    for: 10m
    annotations:
      summary: "Mimir cache hit rate < 95%"

  - alert: MimirMandateFailureRate
    expr: 1 - mimir:mandate_success_rate:5m > 0.001
    for: 5m
    annotations:
      summary: "Mimir mandate failure rate > 0.1%"

  - alert: MimirCapkRolloutUnhealthy
    expr: mimir_capk_health_error_rate > 0.001
    for: 2m
    annotations:
      summary: "CAPK rollout error rate > 0.1% (auto-rollback triggered)"

  - alert: MimirDown
    expr: up{job="mimir"} == 0
    for: 1m
    annotations:
      summary: "Mimir instance down"
      severity: "critical"
```

### 5. Distributed Tracing (Jaeger)

**Trace Spans:**

```
[root] mimir.bin.lookup
├── cache.l1.get
│   └── duration: 1ms (hit)
└── (no child spans if L1 hit)

[root] mimir.bin.lookup (L2 fallback)
├── cache.l1.get
│   └── duration: <1ms (miss)
├── cache.l2.get
│   └── duration: 12ms (hit)
└── cache.l1.set

[root] mimir.bin.lookup (L3 fallback)
├── cache.l1.get
│   └── duration: <1ms (miss)
├── cache.l2.get
│   └── duration: 45ms (miss)
├── db.query
│   └── duration: 150ms
├── cache.l2.set
│   └── duration: 2ms
└── cache.l1.set
    └── duration: <1ms
```

**Span Attributes:**
```
bin: "411111"
cache_layer: "L1|L2|L3"
status: "hit|miss|error"
duration_ms: <number>
issuer_name: "Banco do Brasil"
error.type: "CacheException" (if failed)
```

### 6. Health Checks

```java
@Liveness
@ApplicationScoped
public class MimirLivenessCheck implements HealthCheck {
    @Override
    public HealthCheckResponse call() {
        return HealthCheckResponse.up("mimir-alive");
    }
}

@Readiness
@ApplicationScoped
public class MimirReadinessCheck implements HealthCheck {
    @Inject BinService binService;
    @Inject DatabaseHealth dbHealth;
    @Inject DragonflyClient dragonfly;

    @Override
    public HealthCheckResponse call() {
        var status = HealthCheckResponseBuilder.up("mimir-ready");

        // Check database
        if (!dbHealth.isConnected()) {
            return status.down().build();
        }

        // Check Dragonfly
        if (!dragonfly.ping()) {
            return status.down().build();
        }

        // Quick sanity check: query a known BIN
        if (binService.lookupBin("411111").isEmpty()) {
            return status.down().build();
        }

        return status.build();
    }
}
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Mimir Observability & SLOs

  Scenario: BIN lookup latency SLO
    Given normal load (100 lookups/sec)
    When monitoramos por 5 minutos
    Then P99 latência < 5ms (RULE-MIM-01)
    And Grafana mostra métrica corretamente

  Scenario: Cache hit rate tracking
    Given cache L1 + L2 aquecido
    When rodamos 1000 lookups de BINs conhecidos
    Then hit_rate >= 95%
    And alert NÃO dispara

  Scenario: Cache hit rate alert
    Given cache vazio ou corrompido
    When hit_rate cai para 85%
    For 10 minutos
    Then alert "MimirCacheHitRateLow" dispara
    And Ops team notificada

  Scenario: Mandate failure rate alert
    Given 1000 mandates tentando ser ingestados
    When 15 falham (error_rate = 1.5% > SLO 0.1%)
    For 5 minutos
    Then alert "MimirMandateFailureRate" dispara

  Scenario: Trace span attributes capturados
    Given BIN lookup com L2 fallback
    When trace é coletado
    Then span contém:
      | bin | 411111 |
      | cache_layer | L2 |
      | status | miss (L1) + hit (L2) |
      | duration_ms | ~20 |

  Scenario: Health checks
    Given mimir-core pod starting
    When K8S executa liveness probe
    Then resposta é 200 OK

    When K8S executa readiness probe
    Then verifica DB connection
    Then verifica Dragonfly ping
    Then verifica sanity check (lookup BIN)
    And resposta é 200 OK se todos OK

  Scenario: Logs estruturados em JSON
    Given application rodando em produção
    When BIN lookup acontece
    Then log line contém:
      | timestamp | ISO 8601 |
      | level | INFO |
      | service | mimir |
      | trace_id | xyz789uvw012 |
      | span_id | abc123def456 |
      | bin | 411111 |
      | duration_ms | 2 |
```

---

## Sub-tarefas

- [ ] **TASK-001:** Implementar OpenTelemetry Meter (BIN metrics)
- [ ] **TASK-002:** Implementar OpenTelemetry Tracer (spans com attributes)
- [ ] **TASK-003:** Estruturar logs JSON (JSON console appender)
- [ ] **TASK-004:** Configurar OTLP exporter (grpc:4317)
- [ ] **TASK-005:** Implementar health checks (liveness + readiness)
- [ ] **TASK-006:** Prometheus recording rules (SLI derivations)
- [ ] **TASK-007:** Prometheus alerts (latency, cache, mandate, availability)
- [ ] **TASK-008:** Grafana Dashboard 1 (Mimir Overview)
- [ ] **TASK-009:** Grafana Dashboard 2 (CAPK Rollout Status)
- [ ] **TASK-010:** Grafana Dashboard 3 (Parameter Load)
- [ ] **TASK-011:** Jaeger trace visualization setup
- [ ] **TASK-012:** SLO dashboard (SLI values vs SLO targets)
- [ ] **TASK-013:** Testes (metrics emission, span attributes)

---

## Métricas Sumário

| SLI | SLO | Criticidade |
|-----|-----|------------|
| BIN Lookup P99 Latency | < 5ms | 🔴 CRITICAL |
| Cache Hit Rate | > 95% | 🟠 HIGH |
| Mandate Success Rate | > 99.9% | 🟠 HIGH |
| Availability | > 99.95% | 🔴 CRITICAL |
| CAPK Rollout Health | error_rate < 0.1% | 🔴 CRITICAL |

---

## Referências

- [MIM-000 Epic](./MIM-000.md)
- [STORY-001 (EMV Tables)](./STORY-001.md)
- [STORY-002 (BIN Service)](./STORY-002.md)
- [STORY-005 (CAPK Security)](./STORY-005.md)
- OpenTelemetry: https://opentelemetry.io/
- Prometheus: https://prometheus.io/
- Grafana: https://grafana.com/
- Jaeger: https://www.jaegertracing.io/
