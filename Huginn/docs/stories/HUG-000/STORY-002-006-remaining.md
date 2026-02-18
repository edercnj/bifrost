# HUG-000 / STORY-002 through STORY-006

---

## STORY-002: API REST (Authorization, Capture, Reversal)

**Estimativa:** 34 story points | **Prioridade:** P0

### Objetivo
Implementar REST API para Huginn:
- `POST /api/v1/authorize` — Processa autorização
- `POST /api/v1/capture` — Captura autorização previamente autorizada
- `POST /api/v1/reversal` — Estorna transação

### Endpoints

```go
// POST /api/v1/authorize
type AuthorizeRequest struct {
  PAN string `json:"pan" validate:"required,creditcard"`
  Amount int64 `json:"amount_cents" validate:"required,min=1"`
  MerchantID string `json:"merchant_id" validate:"required,len=15"`
  TerminalID string `json:"terminal_id" validate:"required,len=8"`
  // ... outros campos ISO
}

type AuthorizeResponse struct {
  Approved bool `json:"approved"`
  ResponseCode string `json:"response_code"`
  TransactionID string `json:"transaction_id"`
  LatencyMs int64 `json:"latency_ms"`
}

// POST /api/v1/capture
type CaptureRequest struct {
  TransactionID string `json:"transaction_id"` // Da authorize response
  Amount int64 `json:"amount_cents"` // Pode ser parcial
}

// POST /api/v1/reversal
type ReversalRequest struct {
  TransactionID string `json:"transaction_id"`
  Reason string `json:"reason"` // "user_requested", "timeout", etc.
}
```

### Idempotência

Implementar idempotência via Idempotency-Key header:

```
POST /api/v1/authorize
Idempotency-Key: uuid-123

Response:
{
  "transaction_id": "tx-001",
  "idempotency_key": "uuid-123"
}
```

Se requisição é retentada com mesmo Idempotency-Key, retorna resposta cached (sem reprocessar).

### Testes
- ✅ Requests validadas (PAN, amount, merchant)
- ✅ Responses em JSON com status codes HTTP
- ✅ Idempotência funciona
- ✅ Rate limiting (opcional, via gateway)

---

## STORY-003: Mimir Integration (BIN Lookup)

**Estimativa:** 21 story points | **Prioridade:** P1

### Objetivo
Integrar com **Mimir** (card issuer lookup service). Se Mimir indisponível, usar cache local.

### Mimir Contract

```protobuf
service BINLookup {
  rpc GetBankInfo(BINRequest) returns (BankInfo);
}

message BINRequest {
  string bin = 1;  // Primeiros 6 dígitos do PAN
}

message BankInfo {
  string bank_name = 1;
  string country = 2;
  bool is_debit = 3;
  bool is_international = 4;
}
```

### Fallback Logic

- TRY: Mimir.GetBankInfo() com timeout 5ms
- CATCH timeout/error: Usar Sidecar cache (TTL 24h)
- CATCH cache vazio: Use default (pode deny se regra exigir BIN)

### Testes
- ✅ BIN lookup sucesso
- ✅ BIN lookup timeout (< 5ms)
- ✅ BIN lookup error (Mimir offline)
- ✅ Cache fallback funciona
- ✅ Cache TTL respeitado

---

## STORY-004: OPA Integration (Policy-based Authorization)

**Estimativa:** 34 story points | **Prioridade:** P1

### Objetivo
Integrar com **OPA** (Open Policy Agent) para decisões de autorização baseadas em políticas.

### OPA Policies

```rego
package transaction.authorize

# Deny international cards
deny["international_card"] {
  bin_info.is_international == true
  not input.merchant.allows_international
}

# Deny if amount exceeds limit
deny["amount_exceeds_limit"] {
  input.amount_cents > input.merchant.daily_limit_cents
  input.merchant.daily_limit_cents > 0
}

# Allow if all checks pass
allow {
  count(deny) == 0
}
```

### Usage in Huginn

```go
// Call OPA before persisting
allowed, err := e.opaClient.Query(ctx, "data.transaction.authorize.allow", &QueryInput{
  BinInfo: binInfo,
  Amount: req.AmountCents,
  Merchant: merchantConfig,
})

if !allowed {
  return DeclineTransaction("OPA_DENIED")
}
```

### Testes
- ✅ OPA policies avaliadas corretamente
- ✅ Multiple rules conjunction (AND)
- ✅ OPA timeout/error handling
- ✅ Dynamic policy reloading (hot config)

---

## STORY-005: Circuit Breaker for Sidecar

**Estimativa:** 21 story points | **Prioridade:** P1

### Objetivo
Implementar circuit breaker explícito para proteger Huginn de falhas persistentes do Sidecar.

### States

```go
type CircuitBreaker struct {
  state State  // CLOSED, OPEN, HALF_OPEN
  failureCount int
  lastFailureTime time.Time
  timeout time.Duration  // 30 segundos
}

// CLOSED → OPEN: Quando failureCount >= 5
// OPEN → HALF_OPEN: Após timeout
// HALF_OPEN → CLOSED: Se request sucede
// HALF_OPEN → OPEN: Se request falha
```

### Behavior

```
CLOSED: Sidecar respondendo normalmente
  ├─ Success: failureCount reset to 0
  └─ Failure: failureCount++

OPEN: Sidecar não respondendo
  ├─ Rejeita requisições rapidamente (fast-fail)
  └─ Após 30s: transition to HALF_OPEN

HALF_OPEN: Tentando recuperar
  ├─ 1 requisição testa conexão
  ├─ Se sucede: transition to CLOSED
  └─ Se falha: transition to OPEN (reset timeout)
```

### Metrics

```
circuit_breaker_state (gauge)
  labels: [state]  # CLOSED=0, OPEN=1, HALF_OPEN=0.5

circuit_breaker_failures_total (counter)
  labels: [trigger_reason]  # "timeout", "connection_refused"

circuit_breaker_transitions_total (counter)
  labels: [from, to]  # "CLOSED→OPEN", etc.
```

### Testes
- ✅ Circuit breaker transitions correctly
- ✅ Fast-fail in OPEN state
- ✅ Recovery in HALF_OPEN
- ✅ Concurrent requests handled safely

---

## STORY-006: Observabilidade (Metrics, SLIs, SLOs)

**Estimativa:** 34 story points | **Prioridade:** P1

### Objetivo
Implementar observabilidade completa:
- **Métricas OpenTelemetry** (Transactions, latency, errors)
- **SLIs** (Service Level Indicators)
- **SLOs** (Service Level Objectives)
- **Dashboards Grafana**

### Métricas Obrigatórias

```
huginn.transactions_total (counter)
  labels: [response_code, merchant_id, result]

huginn.transaction_duration_ms (histogram)
  labels: [operation, response_code]
  buckets: [10, 50, 100, 200, 500]

huginn.sidecar_calls_total (counter)
  labels: [method, status]

huginn.bin_lookup_duration_ms (histogram)
  labels: [source]  # "mimir" | "cache"

huginn.circuit_breaker_state (gauge)
  labels: [state]
```

### SLIs

| SLI | Métrica | Target |
|-----|---------|--------|
| **Error Rate** | errors / total | < 0.1% |
| **Latency P99** | p99(latency) | < 100ms |
| **Availability** | successful / total | > 99.9% |
| **BIN Lookup Success** | cache_hits / (cache_hits + cache_misses) | > 95% |

### SLOs (30-day)

```yaml
slos:
  - name: "transaction_success_rate"
    indicator: "huginn.transactions_total{result='approved'} / huginn.transactions_total"
    target: 99.9%
    window: "30d"

  - name: "latency_p99"
    indicator: "histogram_quantile(0.99, huginn.transaction_duration_ms)"
    target: "100ms"
    window: "30d"

  - name: "availability"
    indicator: "(total - errors) / total"
    target: 99.99%
    window: "30d"
```

### Alertas

```yaml
alerts:
  - name: "HighErrorRate"
    condition: "huginn.transactions_total{result='declined'} > 1000 over 5m"
    severity: "critical"

  - name: "HighLatency"
    condition: "histogram_quantile(0.99, huginn.transaction_duration_ms) > 150"
    severity: "warning"

  - name: "CircuitBreakerOpen"
    condition: "huginn.circuit_breaker_state{state='OPEN'} > 0"
    severity: "critical"

  - name: "SLO_Violation"
    condition: "huginn.transactions_total{result='approved'} < (target * 0.95)"
    severity: "page"
```

### Dashboards Grafana

1. **Huginn Health** — Error rate, latency P99, availability
2. **Transaction Breakdown** — Por response code, merchant, terminal
3. **Sidecar Health** — Circuit breaker state, call latency, failures
4. **BIN Lookup** — Cache hit rate, Mimir vs cache sources
5. **Resource Usage** — CPU, memory, goroutines

### Testes
- ✅ Métricas coletadas corretamente
- ✅ Dashboards carregam sem erro
- ✅ Alertas disparam corretamente
- ✅ SLO tracking funciona

---

## Summary

| Story | Title | Points | Blocker |
|-------|-------|--------|---------|
| **001** | Core Engine | 55 | — |
| **002** | API REST | 34 | 001 |
| **003** | Mimir Integration | 21 | 001 |
| **004** | OPA Integration | 34 | 001 |
| **005** | Circuit Breaker | 21 | 001 |
| **006** | Observability | 34 | 001 |
| **TOTAL** | HUG-000 Epic | **199** | — |

---

**Próxima:** Deploy em Staging + Smoke Tests
