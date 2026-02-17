# HUG-000 / STORY-001: Core Engine (Stateless Motor)

**Epic:** HUG-000 — Fundação Huginn
**Story Type:** Core Implementation
**Status:** Draft
**Autor:** Payment Platform Team
**Estimativa:** 55 story points
**Prioridade:** P0

---

## Objetivo

Implementar o **Huginn Core Engine**, o motor stateless que processa transações de pagamento. Inclui:
- Máquina de estados de transação (Authorization → Capture → Settlement)
- Integração com Yggdrasil Sidecar via gRPC
- Execução de regras JSON
- Persistência atômica via Journal (WAL)
- Observabilidade completa (OpenTelemetry)

---

## Máquina de Estados — Transação

```mermaid
stateDiagram-v2
    [*] --> Pending: Authorization request received

    Pending --> Authorized: Sidecar.Persist(authorization)
    Pending --> Declined: Rules engine denied

    Authorized --> Captured: Capture request received + validate STAN
    Authorized --> Reversed: Reversal request received

    Captured --> Settled: Settlement batch closes

    Reversed --> [*]
    Settled --> [*]
    Declined --> [*]

    note right of Pending
        P99 latency: < 100ms
        Includes: Rules eval, BIN lookup, OPA check
    end note

    note right of Authorized
        Transaction lives in:
        - Sidecar L1 cache (30min)
        - Journal table (permanent)
    end note
```

---

## Core Components

### 1. TransactionEngine (Stateless)

```go
type TransactionEngine struct {
    sidecarClient   yggdrasil.Client      // gRPC localhost:50051
    rulesEngine     *RulesEngine
    binLookup       *BinLookupService      // Mimir fallback
    opaClient       *opa.Client
    tracer          trace.Tracer
    // NO MUTABLE STATE
}

func (e *TransactionEngine) Authorize(ctx context.Context, req *AuthorizeRequest) (*AuthorizeResponse, error) {
    // 1. Validate input
    if err := validateRequest(req); err != nil {
        return nil, err
    }

    // 2. Fetch rules (signed JSON)
    rules, err := e.sidecarClient.GetRules(ctx, req.MerchantID)
    if err != nil {
        return nil, fmt.Errorf("failed to fetch rules: %w", err)
    }

    // 3. Evaluate rules
    decision := e.rulesEngine.Evaluate(rules, req)
    if !decision.Approved {
        return &AuthorizeResponse{
            Approved: false,
            ResponseCode: decision.ResponseCode,
            Reason: decision.Reason,
        }, nil
    }

    // 4. BIN lookup (with Mimir fallback)
    binInfo, err := e.binLookup.GetBankInfo(ctx, req.PAN[:6])
    if err != nil {
        log.Warn("BIN lookup failed, using cache", "bin", req.PAN[:6])
        binInfo, _ = e.sidecarClient.GetCachedBIN(ctx, req.PAN[:6])
    }

    // 5. OPA policy check
    allowed, err := e.opaClient.CheckPolicy(ctx, "transaction.authorize", map[string]interface{}{
        "bin_info": binInfo,
        "amount": req.AmountCents,
        "mcc": req.MCC,
    })
    if !allowed {
        return &AuthorizeResponse{Approved: false, ResponseCode: "55"}, nil
    }

    // 6. Persist to Journal (atomic)
    txID, err := e.sidecarClient.PersistAuthorization(ctx, &PersistenceRequest{
        Type: "AUTHORIZATION",
        Data: req,
        Timestamp: time.Now(),
    })
    if err != nil {
        return nil, fmt.Errorf("persistence failed: %w", err)
    }

    return &AuthorizeResponse{
        Approved: true,
        ResponseCode: "00",
        TransactionID: txID,
        LatencyMs: elapsed,
    }, nil
}
```

### 2. RulesEngine (JSON Evaluation)

```go
type RulesEngine struct {
    signatureValidator *svalinn.Validator
}

func (e *RulesEngine) Evaluate(rules *SignedRules, tx *Transaction) *Decision {
    // 1. Validate signature
    if !e.signatureValidator.Verify(rules) {
        return &Decision{Approved: false, Reason: "invalid_rules_signature"}
    }

    // 2. Iterate rules in order
    for _, rule := range rules.Rules {
        if rule.MatchCondition(tx) {
            return rule.GetDecision()
        }
    }

    // 3. Default: approve (if no matching rule)
    return &Decision{Approved: true, ResponseCode: "00"}
}
```

### 3. BinLookupService (with Fallback)

```go
type BinLookupService struct {
    mimirClient    mimir.Client
    sidecarClient  yggdrasil.Client
    timeout        time.Duration  // 5ms
}

func (s *BinLookupService) GetBankInfo(ctx context.Context, bin string) (*BankInfo, error) {
    // 1. Try Mimir with timeout
    ctx, cancel := context.WithTimeout(ctx, s.timeout)
    defer cancel()

    binInfo, err := s.mimirClient.GetBankInfo(ctx, bin)
    if err == nil {
        return binInfo, nil
    }

    if errors.Is(err, context.DeadlineExceeded) {
        // 2. Fallback to cache
        log.Warn("BIN lookup timeout, falling back to cache", "bin", bin)
        return s.sidecarClient.GetCachedBIN(context.Background(), bin)
    }

    return nil, err
}
```

### 4. Sidecar Integration (gRPC)

```go
// Calls to Sidecar MUST be async/non-blocking to prevent blocking Huginn
type YggdrasilClient interface {
    GetRules(ctx context.Context, merchantID string) (*Rules, error)
    PersistAuthorization(ctx context.Context, req *PersistenceRequest) (string, error)
    GetCachedBIN(ctx context.Context, bin string) (*BankInfo, error)
    GetTransaction(ctx context.Context, txID string) (*Transaction, error)
    ReplayTransactionLog(ctx context.Context, since time.Time) (<-chan *TransactionEvent, error)
}
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Authorization Processing
  As a Payment System
  I want to process authorizations stateless
  So that transactions scale horizontally

Scenario: Successful authorization with all steps
  Given a valid AuthorizeRequest
  When Huginn processes it
  Then rules are fetched and evaluated
  Then BIN lookup succeeds (or uses cache)
  Then OPA policy allows transaction
  Then transaction persisted to Journal
  Then response.approved = true, response_code = "00"
  And latency < 100ms (P99)

Scenario: Authorization fails rules evaluation
  Given a rule that denies transactions for non-BR cards
  And a request with international card (BIN not in Brazil)
  When Huginn evaluates rules
  Then decision.approved = false
  Then response_code = rule.responseCode
  And transaction NOT persisted (declined transactions don't persist)

Scenario: BIN lookup fails, fallback to cache
  Given Mimir is unreachable (timeout)
  When Huginn calls BinLookupService
  Then it waits maximum 5ms
  Then falls back to Sidecar cache
  Then continues authorization with cached BIN
  And logs warning "BIN lookup timeout"

Scenario: OPA policy denies authorization
  Given OPA policy: "deny international transactions"
  And a request with international BIN
  When Huginn checks policy
  Then OPA returns false
  Then transaction is declined with response_code = "55"

Scenario: Sidecar persistence succeeds
  Given all authorization checks pass
  When Huginn calls sidecarClient.PersistAuthorization()
  Then transaction is written to Journal (WAL)
  Then transactionID is returned
  Then transaction is readable from Sidecar immediately

Scenario: Statelessness enforced
  Given Huginn Pod 1 processes a transaction
  When transaction is authorized
  Then no state is stored in Huginn memory
  And Pod 2 can call Capture for same transaction
  And Pod 2 retrieves transaction state from Sidecar
```

---

## State Machine — Detailed

```
Authorization Request
    ↓
[Input Validation]
    ├─ VALID? → continue
    └─ INVALID? → response_code=30, return

[Fetch Rules from Sidecar]
    ├─ SUCCESS? → continue
    └─ ERROR? → response_code=96 (system error), return

[Evaluate Rules (JSON)]
    ├─ APPROVED? → continue
    └─ DENIED? → response_code from rule, return

[BIN Lookup (Mimir with 5ms timeout)]
    ├─ SUCCESS? → continue
    ├─ TIMEOUT? → use Sidecar cache, continue
    └─ ERROR? → use Sidecar cache, continue

[OPA Policy Check]
    ├─ ALLOWED? → continue
    └─ DENIED? → response_code=55, return

[Persist to Journal (Atomic)]
    ├─ SUCCESS? → response_code=00, AUTHORIZED state
    └─ ERROR? → response_code=96, return

Return AuthorizeResponse to client
```

---

## OpenTelemetry Instrumentation

```go
// Every authorize call creates a span
span := tracer.Start(ctx, "transaction.authorize",
    trace.WithAttributes(
        attribute.String("transaction.id", txID),
        attribute.String("transaction.mti", "1200"),
        attribute.String("merchant.id", req.MerchantID),
        attribute.Int64("amount_cents", req.AmountCents),
    ))
defer span.End()

// Sub-spans for each major step
rulesSpan := tracer.Start(ctx, "rules.evaluate")
decision := e.rulesEngine.Evaluate(rules, req)
rulesSpan.End()

binSpan := tracer.Start(ctx, "bin.lookup")
binInfo := e.binLookup.GetBankInfo(ctx, req.PAN[:6])
binSpan.End()

// Metrics
authCounter.Add(ctx, 1, metric.WithAttributes(
    attribute.String("response_code", decision.ResponseCode),
    attribute.String("result", "approved|declined"),
))

latencyHistogram.Record(ctx, elapsed.Milliseconds())
```

---

## Testes

### Unit Tests
- ✅ RulesEngine: cada tipo de rule avaliado
- ✅ BinLookupService: fallback logic
- ✅ OPA integration: policy enforcement
- ✅ TransactionEngine: state machine transitions

### Integration Tests (Testcontainers)
- ✅ Authorization end-to-end com Yggdrasil mock
- ✅ Rules fetch + evaluate + persist
- ✅ BIN lookup timeout handling
- ✅ Circuit breaker Sidecar

### Load Tests (Gatling)
- ✅ > 1.000 TPS per Pod
- ✅ P99 latency < 100ms
- ✅ Memory stable (no leaks)
- ✅ CPU < 80% at peak

---

## Implementation Checklist

- [ ] TransactionEngine implemented (Stateless)
- [ ] RulesEngine JSON evaluation
- [ ] BinLookupService with Mimir fallback
- [ ] Sidecar gRPC client (async)
- [ ] OPA integration
- [ ] Journal persistence (atomic)
- [ ] OpenTelemetry spans + metrics
- [ ] Circuit breaker for Sidecar
- [ ] Unit tests 95% coverage
- [ ] Integration tests with Testcontainers
- [ ] Load tests > 1.000 TPS

---

**Próxima Story:** STORY-002 (API REST)
