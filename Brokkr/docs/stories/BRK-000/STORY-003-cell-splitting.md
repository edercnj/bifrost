# BRK-000 / STORY-003: Cell Splitting (Mitose)

**Epic:** BRK-000 — Fundação Brokkr
**Story Type:** Core Algorithm / Data Replication
**Status:** Draft
**Autor:** Platform Engineering
**Estimativa:** 55 story points
**Prioridade:** P0
**Blocked By:** STORY-001, STORY-002

---

## Objetivo

Implementar o algoritmo de **Mitose** (Cell Splitting) que divide uma Cell saturada em duas Cells iguais. O fluxo DEVE garantir:
- ✅ **Zero downtime** para a Cell original
- ✅ **Atomic data migration** (all-or-nothing)
- ✅ **Load balancing** automático via Heimdall
- ✅ **Rollback capability** se nova Cell falha

## Fluxo Detalhado

```mermaid
sequenceDiagram
    participant Monitor as Metrics Monitor
    participant Reconciler as Brokkr Reconciler
    participant Forge as The Forge
    participant OldCell as Cell-001 (Original)
    participant Heimdall as Heimdall (Discovery)
    participant DB as YugabyteDB
    participant NewCell as Cell-002 (New)

    Monitor->>Reconciler: TPS > threshold detected
    Reconciler->>Reconciler: Check cooldown period (RULE-BRK-03)
    Reconciler->>Reconciler: Check Stamp Cap not exceeded

    Note over Reconciler: Phase 1: Data Snapshot
    Reconciler->>DB: BEGIN SNAPSHOT (read-only view)
    DB-->>Reconciler: Snapshot LSN = N

    Note over Reconciler: Phase 2: Create New Cell
    Reconciler->>Forge: ProvisionCell(Cell-002, templateVersion...)
    Forge->>Forge: Execute atomic provisioning
    Forge-->>Reconciler: Cell-002 ready

    Note over Reconciler: Phase 3: Data Replication
    Reconciler->>DB: COPY schema.table FROM snapshot LSN=N TO Cell-002
    DB-->>Reconciler: Copy complete (X records migrated)
    Reconciler->>DB: START WAL REPLAY from LSN=N to Cell-002

    Note over Reconciler: Phase 4: Validation
    Reconciler->>NewCell: Verify schema integrity (table counts, row counts)
    NewCell-->>Reconciler: Schema OK

    Note over Reconciler: Phase 5: Traffic Switch (Gradual)
    Reconciler->>Heimdall: UpdateWeights(Cell-001=50%, Cell-002=50%)
    Heimdall-->>Reconciler: Weights updated

    Note over Reconciler: Phase 6: Monitor & Stabilize
    loop Health monitoring (5 minutes)
        Reconciler->>NewCell: Check TPS, errors, latency
        NewCell-->>Reconciler: Metrics OK
    end

    Reconciler->>Heimdall: UpdateWeights(Cell-001=0%, Cell-002=100%) [optional]
    Reconciler->>OldCell: status.mitosisState = "split_complete"
    Reconciler->>Reconciler: Log mitosis_success metric
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Cell Splitting (Mitose)
  As a Platform System
  I want to automatically split saturated Cells
  So that load is distributed without downtime

Scenario: Successful mitose with zero downtime
  Given a Cell-001 with TPS = 8500 (above 8000 threshold)
  When Brokkr detects saturation
  Then Cell-001 continues processing tráfego normally
  And Cell-002 is created (new Cell)
  And data is copied from Cell-001 → Cell-002
  And Heimdall gradually shifts 50% tráfego to Cell-002
  And Cell-001 experiences zero dropped transactions

Scenario: Mitose respects cooldown period
  Given Cell-001 completed mitose 5 minutes ago
  And TPS exceeds threshold again
  When autoscaler evaluates scaling decision
  Then it does NOT trigger immediate second mitose
  And waits for cooldownSeconds (300s) to expire
  And then allows next mitose

Scenario: Mitose respects Stamp Cap
  Given Stamp has maxCells = 3
  And currently 3 Cells exist
  And Cell-001 TPS exceeds threshold
  When autoscaler attempts mitose
  Then it creates NO new Cell (Stamp Cap reached)
  And logs warning "Cannot scale: maxCells reached"

Scenario: Rollback if new Cell fails validation
  Given Cell-002 created successfully
  And data copy completed
  When validation phase detects schema mismatch
  Then Cell-002 is deleted (rollback)
  And Cell-001 continues as-is
  And mitose_failed metric incremented

Scenario: Heimdall integration for gradual traffic shift
  Given Cell-001 and Cell-002 both healthy
  When mitose reaches traffic-switch phase
  Then Heimdall receives weight update: {cell-001: 50%, cell-002: 50%}
  And new transactions are routed to both Cells
  And monitoring confirms both Cells healthy
  Then weights can be adjusted to {cell-001: 0%, cell-002: 100%} [optional drain]
```

## Data Contracts

### Mitose Trigger

```yaml
# CellAutoscaler initiates mitose
type MitosisRequest struct {
  sourceCellName: "cell-001"
  targetCellTemplate: <CRD Cell Spec>
  replicationLSN: "12345678"  # PostgreSQL LSN for consistent snapshot
  snapshotTimestamp: "2026-02-17T10:30:00Z"
  expectedDataSize: "5Gi"
}
```

### Mitose Status

```yaml
status:
  mitosis:
    phase: "waiting" | "replicating" | "validating" | "traffic_shifting" | "complete" | "failed"
    sourceCell: "cell-001"
    targetCell: "cell-002"
    startedAt: "2026-02-17T10:30:00Z"
    completedAt: "2026-02-17T10:45:00Z"
    recordsMigrated: 5000000
    duration: "15m"
    failureReason: null  # or error message if failed
```

## Implementation Checklist

- [ ] Metrics monitoring (TPS threshold evaluation)
- [ ] Cooldown period tracking
- [ ] Stamp Cap validation
- [ ] Database snapshot + consistent replication
- [ ] New Cell provisioning via The Forge
- [ ] Data validation (schema, row counts)
- [ ] Heimdall integration (weight updates)
- [ ] Gradual traffic shift monitoring
- [ ] Rollback logic if validation fails
- [ ] OpenTelemetry instrumentation
- [ ] Integration tests with real YugabyteDB
- [ ] Load tests (verify zero downtime during split)

---

**Próxima Story:** STORY-004 (Metrics Server)
