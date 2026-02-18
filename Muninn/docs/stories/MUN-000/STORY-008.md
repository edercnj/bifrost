# MUN-000 / STORY-008: Observabilidade

**Epic:** MUN-000 — Fundação Muninn | **Status:** Draft | **Estimativa:** 1 semana | **Bloqueado por:** STORY-001 through STORY-007

## 1. Objetivo

Implementar instrumentação completa do SDK via OpenTelemetry:
1. **Traces (Distributed)**: cada transação cria span raiz com sub-spans
2. **Metrics (Prometheus)**: CSLB rate, failover rate, retry attempts, panic activations
3. **Logs (Structured)**: eventos em JSON com trace_id/span_id
4. **SLIs/SLOs**: latência p99 < 500ms, failover rate < 5%, panic mode < 1%

---

## 2. Especificação

### 2.1 Mandatory Metrics

| Métrica | Tipo | Tags | Target SLI |
|---------|------|------|-----------|
| `muninn.cslb.cell_selection` | Counter | cell_name, reason | Baseline |
| `muninn.cslb.failover_rate` | Gauge | cell_name | < 5% |
| `muninn.retry.attempts` | Histogram | cell_name, outcome | < 200ms p95 |
| `muninn.journal.entries` | Gauge | device_id | < 50k |
| `muninn.panic_mode.activations` | Counter | reason | < 1% |
| `muninn.transaction.latency` | Histogram | platform, result | < 500ms p99 |
| `muninn.certificate.rotation` | Counter | device_id, status | 100% success |
| `muninn.topology.refresh` | Counter | status, version | 99% success |

### 2.2 Span Attributes

```
Root span: transaction.submit
├── iso.mti: "1200"
├── iso.stan: "123456"
├── device_platform: "android"
├── merchant_id: "123456789012345"
│
├── Sub-span: router.select_cell
│   ├── selected_cell: "ubc-br-1"
│   ├── reason: "home_preferred"
│   └── jitter_ms: 5
│
├── Sub-span: security.tls_handshake
│   ├── tls_version: "1.3"
│   ├── handshake_time_ms: 45
│   └── spki_validation: "passed"
│
├── Sub-span: transaction.send
│   ├── http_status: 200
│   ├── latency_ms: 120
│   └── response_code: "00"
│
└── Sub-span: journal.persist
    ├── idempotency_key: "abc-123"
    ├── journal_size: 500
    └── storage_latency_ms: 2
```

### 2.3 SLOs

```
| SLI | Target | Method |
|-----|--------|--------|
| Transaction Latency p99 | < 500ms | Histogram distribution |
| Failover Rate | < 5% | counter{failover=true} / total |
| Panic Mode Activation | < 1% | counter / transactions |
| Certificate Rotation Success | > 99% | success / (success + failure) |
| Journal Sync Rate | > 99.5% | persisted / submitted |
| Device Attestation Success | > 98% | validated / total |
```

### 2.4 Logs

```json
{
  "timestamp": "2026-02-17T14:30:00.123Z",
  "level": "INFO",
  "logger": "com.bifrost.muninn.router",
  "message": "Cell selected for transaction",
  "trace_id": "abc123def456",
  "span_id": "789ghi012",
  "mdc": {
    "device_id": "dev-550e8400",
    "merchant_id": "123456789012345",
    "selected_cell": "ubc-br-1",
    "reason": "home_preferred",
    "jitter_ms": 5
  }
}
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Observability (CSLB, SLIs)

Scenario: Transaction trace with all sub-spans
  Given a transaction submission
  When SDK completes transaction
  Then a complete trace is created
    And root span has trace_id + span_id
    And all sub-spans (router, security, send, journal) are included
    And all attributes (mti, stan, cell_name, latency) are recorded

Scenario: Failover metric
  Given home cell is unavailable
  When SDK routes to spare cell
  Then counter muninn.cslb.failover_rate is incremented
    And gauge shows current failover percentage
    And SLI alert triggers if > 5%

Scenario: Panic mode activation metric
  Given all cells are unreachable
  When panic mode is activated
  Then counter muninn.panic_mode.activations is incremented
    And reason tag is set: "ALL_CELLS_UNREACHABLE"
    And OTel exporter sends metric to collector

Scenario: Latency SLO monitoring
  Given 1000 transactions processed
  When latency histogram is collected
  Then p99 is calculated: should be < 500ms
    And p95: should be < 300ms
    And Grafana dashboard shows distribution
    And alert triggers if p99 > 500ms

Scenario: Certificate rotation success metric
  Given 100 devices rotating certificates
  When rotation completes
  Then success rate is calculated
    And metric shows: "99.5% success rate"
    And 0 devices with rotation failures

Scenario: Device attestation validation
  Given Android with Play Integrity API
  When transaction is submitted
  Then attestation validation is recorded
    And metric: "muninn.device_attestation.validations" incremented
    And failure reasons tracked: "integrity_fail", "api_unavailable"
```

---

## 4. Dashboard Template (Grafana)

```
Title: Muninn SDK Observability
Panels:
  1. Cell Selection Rate (bar chart)
  2. Failover Rate (gauge)
  3. Transaction Latency p99 (timeseries)
  4. Panic Mode Activations (counter)
  5. Journal Entries per Device (heatmap)
  6. Certificate Rotation Success (stat)
  7. Retry Attempts Distribution (histogram)
  8. Device Attestation Success Rate (stat)
```

---

## 5. Sub-tarefas

- [ ] 5.1: Define OTel schema (protobuf for custom attributes)
- [ ] 5.2: Implement Tracer + Meter providers (C++ core)
- [ ] 5.3: Instrument Router module (CSLB metrics)
- [ ] 5.4: Instrument Security module (handshake latency, cert rotation)
- [ ] 5.5: Instrument Journal module (persistence latency)
- [ ] 5.6: Structured logging (JSON format + trace correlation)
- [ ] 5.7: OTel exporter configuration (gRPC endpoint)
- [ ] 5.8: SLO definitions (Prometheus recording rules)
- [ ] 5.9: Grafana dashboards + alerts
- [ ] 5.10: Integration with backend observability stack

---

## 6. Deliverables

- [ ] Prometheus metrics exported (OTLP format)
- [ ] Jaeger traces available for transaction debugging
- [ ] Grafana dashboard configured
- [ ] SLO alerts in alerting system
- [ ] Documentation: "Muninn Observability Guide"
- [ ] Sample queries for common investigations

---

## 7. Referência: SLI/SLO Framework

```
SLI (Service Level Indicator):
  Measurable metric: (successful requests) / (total requests)

SLO (Service Level Objective):
  Target: SLI >= 99.5% over 30-day window

SLA (Service Level Agreement):
  Contractual commitment: if SLI < 99.5%, credit applied
```
