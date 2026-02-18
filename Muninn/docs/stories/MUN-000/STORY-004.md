# MUN-000 / STORY-004: Panic Mode + Recovery

**Epic:** MUN-000 — Fundação Muninn | **Status:** Draft | **Estimativa:** 1.5 semanas | **Bloqueado por:** STORY-001, STORY-003

## 1. Objetivo

Implementar **panic mode** — estado crítico onde o SDK não consegue conectar a nenhuma célula, certificado expirou, ou validação de segurança falhou. O SDK deve:
1. Detectar condições críticas (all cells down, cert expired, SPKI mismatch)
2. Ativar panic mode: bloquear operações, iniciar retry contínuo (até 72h)
3. Persistir estado em journal
4. Enviar alertas (push notification, telemetria)
5. Recuperação graceful quando conectividade volta

---

## 2. Especificação

### 2.1 Condições Que Ativam Panic Mode

```rust
enum PanicCondition {
  ALL_CELLS_UNREACHABLE,           // Router: nenhuma célula responde por 5min
  CERTIFICATE_EXPIRED,             // Security: cert venceu, nenhum novo recebido
  SPKI_VALIDATION_FAILED,          // Security: SPKI não bate (tampering?)
  NO_TOPOLOGY_MAP,                 // Journal: não consegue fetch topology
  JOURNAL_FULL,                    // Journal: 50k entries + não consegue enviar
}
```

### 2.2 Recovery Logic

```
┌────────────────────────────────┐
│ PANIC_MODE Activated           │
├────────────────────────────────┤
│ Retry Loop: Exponential Backoff│
│ Attempt 1: 10s (imediato)      │
│ Attempt 2: 30s                 │
│ Attempt 3: 2min                │
│ Attempt 4: 10min               │
│ Attempt 5-∞: 30min             │
│                                │
│ Max Duration: 72h              │
│ (ADR-MUN-001)                  │
└────────────┬───────────────────┘
             │
    ┌────────▼─────────┐
    │ Each attempt:    │
    │ 1. Fetch topology│
    │ 2. Try cells     │
    │ 3. Send queued   │
    │    journal       │
    └────────┬─────────┘
             │
        ┌────▼──────┐
        │ Success?  │
        └─┬────────┬┘
          │        │
      YES │        │ NO
         ▼         ▼
    EXIT PANIC  CONTINUE
    LOOP SLEEP  (max 72h)
```

### 2.3 User Notification

```
Tier 1 (Internal): Log + Metrics
  - Log: ERROR "Panic mode activated: ALL_CELLS_UNREACHABLE"
  - Metric: counter muninn.panic_mode.activations{reason="all_cells"}

Tier 2 (User): Push Notification (optional)
  - "Offline mode: Transactions are queued. Connection will be retried."
  - Action: "Retry Now" button

Tier 3 (Operations): Alerting
  - If >100 devices in panic mode for >1h → Page on-call
  - Alert: "20% of devices in panic mode due to HOME_CELL_DOWN"
```

### 2.4 State Machine

```mermaid
stateDiagram-v2
  [*] --> NORMAL: App boots

  NORMAL --> NORMAL: Transações OK

  NORMAL --> DEGRADED: 1+ células down
  DEGRADED --> NORMAL: Recuperada

  NORMAL --> PANIC: Critical condition
  DEGRADED --> PANIC: Backup também down

  PANIC --> RECOVERY: Retry 1/2/3...
  RECOVERY --> RECOVERY: Tentativas contínuas

  RECOVERY --> NORMAL: Sucesso!
  RECOVERY --> TIMEOUT: 72h elapsed

  TIMEOUT --> DISABLED: User deve reinstalar app

  DISABLED --> [*]
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Panic Mode Recovery

Scenario: All cells unreachable - activate panic mode
  Given home cell + all spares are down
  When SDK tries router 3 times (5s timeout each)
  Then panic mode is activated
    And LOG shows "Panic mode: ALL_CELLS_UNREACHABLE"
    And counter muninn.panic_mode.activations increases
    And retry loop starts with 10s delay

Scenario: Certificate expired - panic mode
  Given certificate has expired (cert_expires_at < now)
    And no new cert from backend
  When SDK tries to use cert
  Then panic mode is activated
    And LOG shows "Panic mode: CERTIFICATE_EXPIRED"
    And retry attempts to fetch new cert

Scenario: Recovery attempt succeeds
  Given panic mode active for 2 minutes
    And home cell comes back online
  When next retry attempt fires (at 2min mark)
  Then connection to home cell succeeds
    And journal entries are flushed
    And panic mode is exited
    And transactional flow resumes

Scenario: Timeout after 72 hours
  Given panic mode has been active for exactly 72h
  When next retry is scheduled
  Then recovery is ABORTED
    And user is notified: "Network unavailable. Reinstall app."
    And device enters DISABLED state
    And no further retry attempts

Scenario: Push notification on panic activation
  Given push notification service configured
  When panic mode is activated
  Then device receives push: "Offline mode activated"
    And notification has "Retry Now" action button
    And clicking action forces immediate retry attempt

Scenario: Journal persistence across panic mode
  Given 1000 PENDING entries in journal during panic
  When device is rebooted
  Then panic mode state is recovered from persistent storage
    And journal entries are still there
    And retry loop continues from same state
```

---

## 4. Sub-tarefas

- [ ] 4.1: Implement PanicMode state machine (C++ core)
- [ ] 4.2: Recovery retry scheduler (exponential backoff + 72h limit)
- [ ] 4.3: Condition detection (all cells down, cert expired, etc)
- [ ] 4.4: Push notification integration (Firebase Cloud Messaging)
- [ ] 4.5: Persistent storage of panic state (SQLite)
- [ ] 4.6: Recovery on app restart (auto-resume retry)
- [ ] 4.7: Telemetry + alerting (OTel metrics)
- [ ] 4.8: User notification UI (local banner)
- [ ] 4.9: Tests: 72h offline simulation
- [ ] 4.10: Docs: user-facing guidance

---

## 5. Dependências

- **Bloqueia:** STORY-008 (Observability metrics)
- **Depende de:** STORY-001 (Router activation detection)
- **Depende de:** STORY-003 (Journal state persistence)

---

## 6. Referência: ADR-MUN-001

> **72-Hour Recovery Guarantee**
>
> The SDK will attempt to recover for up to 72 hours before escalating to the user.
> This gives sufficient time for temporary backend outages to resolve while
> preventing device state from becoming permanently corrupted.
