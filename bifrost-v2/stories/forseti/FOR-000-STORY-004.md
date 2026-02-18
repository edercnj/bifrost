# FOR-000 / STORY-004: Reconciliation

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 2 semanas | **Bloqueado por:** STORY-001, STORY-003

## 1. Objetivo

Implementar **reconciliation engine** que compara transações internas (Bifrost) com arquivos de clearing das bandeiras (Visa, Mastercard), detecta divergências e inicia processo de resolução (RULE-FOR-03: < 24h).

---

## 2. Especificação

### 2.1 Reconciliation Flow

```
1. Bifrost Settlement
   ├─ Total: R$ 1,000,000
   └─ 10,000 transactions

2. Visa/Mastercard sends clearing file
   ├─ Total: R$ 999,500
   └─ 10,001 transactions (1 extra)

3. Reconciliation Engine
   ├─ Compare totals: R$ 1,000,000 vs R$ 999,500 → DIVERGENT
   ├─ Compare counts: 10,000 vs 10,001 → DIVERGENT
   └─ Generate reconciliation report

4. Investigation
   ├─ Find missing transactions
   ├─ Find duplicate transactions
   └─ Create adjustment entries
```

### 2.2 Divergence Types

```
Type 1: Amount Mismatch
  Bifrost: R$ 100.00
  Visa: R$ 99.50
  → Possible: Chargeback, adjustment, duplicate fee deduction

Type 2: Count Mismatch
  Bifrost: 100 txns
  Visa: 99 txns
  → Possible: Reversal, rejection, pending processing

Type 3: Missing Transactions
  Bifrost has txn that Visa doesn't
  → Possible: Still processing, rejected by Visa

Type 4: Extra Transactions
  Visa has txn that Bifrost doesn't
  → Possible: Manual adjustment by card brand
```

### 2.3 Reconciliation Report

```protobuf
message ReconciliationReport {
  string report_id = 1;
  string card_brand = 2;           // "VISA", "MASTERCARD"
  LocalDate settlement_date = 3;
  int64 bifrost_total_cents = 4;
  int64 brand_total_cents = 5;
  int64 difference_cents = 6;      // Can be negative
  int32 bifrost_count = 7;
  int32 brand_count = 8;
  ReconciliationStatus status = 9; // MATCHED, DIVERGENT, UNDER_REVIEW
  repeated DivergenceDetail divergences = 10;
  Instant created_at = 11;
}

message DivergenceDetail {
  string transaction_id = 1;
  string divergence_type = 2;      // "MISSING", "EXTRA", "AMOUNT_MISMATCH"
  int64 amount_difference = 3;
  string notes = 4;                // Investigation notes
}
```

### 2.4 Investigation & Adjustment

```
Divergence Found: Missing transaction XYZ worth R$ 50.00

Investigation:
  1. Check Bifrost ledger: YES, transaction is recorded
  2. Check Visa clearing file: NO, not present
  3. Possible reasons:
     - Still processing (wait 1 day)
     - Rejected by Visa (check rejection code)
     - Network glitch in file transmission

Resolution:
  - If still pending: monitor for next clearing cycle
  - If rejected: create reversal entry, notify merchant
  - If glitch: resubmit to Visa (API call)
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Reconciliation

Scenario: Totals match - no divergence
  Given Bifrost calculated: R$ 1,000,000
    And Visa clearing file shows: R$ 1,000,000
    And both have exactly 10,000 transactions
  When reconciliation runs
  Then status = MATCHED
    And no divergence report is created
    And merchant dashboard shows "✓ Reconciled"

Scenario: Amount divergence detected
  Given Bifrost: R$ 1,000,000
    And Visa: R$ 999,500 (R$ 500 missing)
  When reconciliation runs
  Then status = DIVERGENT
    And difference = -50000 cents (R$ 500)
    And reconciliation team is notified
    And investigation task is created

Scenario: Transaction count mismatch
  Given Bifrost: 10,000 transactions
    And Visa: 10,001 transactions (1 extra)
  When reconciliation runs
  Then divergence is created
    And extra transaction ID is identified
    And investigation notes: "Investigate extra txn: ABC-123"

Scenario: 24-hour SLA for divergence detection
  Given divergence detected at 2026-02-17 14:30
  When reconciliation report is generated
  Then timestamp shows < 24h from settlement date
    And alert is sent if not resolved within 24h
    And escalation to operations manager

Scenario: Missing transaction investigation
  Given bifrost has transaction XYZ, Visa doesn't
  When investigation starts
  Then check status:
    - If PENDING: monitor next cycle
    - If REJECTED: create reversal
    - If GLITCH: resubmit
```

---

## 4. Sub-tarefas

- [ ] 4.1: Implement reconciliation engine (compare totals/counts)
- [ ] 4.2: Divergence detection algorithms
- [ ] 4.3: Investigation workflow (task creation)
- [ ] 4.4: Adjustment entry creation (reversals, corrections)
- [ ] 4.5: Integration with Visa/Mastercard APIs (file fetch)
- [ ] 4.6: Reconciliation report generation
- [ ] 4.7: Notifications (email, Slack, dashboard)
- [ ] 4.8: SLA monitoring (< 24h resolution)
- [ ] 4.9: Testes com mock clearing files
- [ ] 4.10: Dashboard: reconciliation status per brand

---

## 5. Referência: RULE-FOR-03

> Divergências entre Bifrost e card brands DEVEM ser sinalizadas em < 24h.
> Visa BaseII e Mastercard IPM são processados diariamente.
> SLA: Relatório de reconciliação dentro de 24h da recepção do arquivo.
