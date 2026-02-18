# FOR-000 / STORY-007: Observabilidade

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 1 semana | **Bloqueado por:** STORY-001 through STORY-006

## 1. Objetivo

Implementar **observabilidade completa** com OpenTelemetry, SLIs e SLOs para monitorar settlement time, reconciliation accuracy, ledger integrity.

---

## 2. Mandatory Metrics

| Métrica | Tipo | Tags | SLO |
|---------|------|------|-----|
| `forseti.settlement.time` | Histogram | d_plus_n, status | p95 < 24h |
| `forseti.settlement.count` | Counter | status (scheduled/paid) | — |
| `forseti.fee.calculated` | Counter | mcc, fee_type | — |
| `forseti.reconciliation.divergence` | Counter | card_brand, match_status | < 5% divergence |
| `forseti.reconciliation.latency` | Histogram | card_brand | p95 < 2h |
| `forseti.ledger.postings` | Counter | account_type | All balanced |
| `forseti.payout.generation` | Counter | format (cnab/file) | 100% success |
| `forseti.chargeback.rate` | Gauge | merchant_segment | < 1% |
| `forseti.data_retention.cleanup` | Counter | pii_anonimized, deleted | Daily |

---

## 3. SLIs/SLOs

```
SLI: Settlement Time
  Definition: (settlements paid on time) / (total settlements)
  Target: 99% by settlement_date
  Measurement: per merchant, per tier

SLI: Reconciliation Accuracy
  Definition: (matched reconciliations) / (total reconciliations)
  Target: 99.5% (< 0.5% divergence)
  Measurement: daily, per card brand

SLI: Ledger Integrity
  Definition: (balanced postings) / (total postings)
  Target: 100% (all debits = credits)
  Measurement: real-time

SLI: LGPD Compliance
  Definition: (anonimized PII) / (expired PII)
  Target: 100% within 90 days
  Measurement: weekly audit
```

---

## 4. Traces

```
Root Span: settlement.process
├── settlement.calculate_fees
├── settlement.schedule_payment
├── settlement.post_ledger
└── settlement.notify_merchant

Root Span: reconciliation.run
├── reconciliation.fetch_clearing_file
├── reconciliation.compare_totals
├── reconciliation.identify_divergences
└── reconciliation.create_report

Root Span: payout.generate
├── payout.aggregate_payables
├── payout.format_cnab
├── payout.sign_file
└── payout.upload_to_bank
```

---

## 5. Dashboards

**Settlement Dashboard:**
- Settlement timeline (D+0, D+1, D+30)
- Total settled per day
- Settlement status: Scheduled/In Progress/Paid
- Anticipation requests: Approved/Pending/Rejected

**Reconciliation Dashboard:**
- Daily reconciliation status (Visa, Mastercard)
- Divergence rate over time
- Divergences by reason (missing, extra, amount)
- Time to resolution per divergence

**Ledger Dashboard:**
- Posting count (real-time)
- Account balances (debit/credit)
- Imbalance detection alert
- Audit trail (who posted what, when)

---

## 6. Alerting

| Alert | Condition | Severity | Action |
|-------|-----------|----------|--------|
| Settlement Delay | Settlement time > D+1.5 | P1 | Page on-call |
| Reconciliation Divergence | divergence > 1% | P2 | Notify finance team |
| Ledger Imbalance | debits != credits | P1 | Halt payout |
| Chargeback Rate | > 1.5% | P3 | Review merchant |
| LGPD Non-Compliance | expired PII not anonimized | P2 | Escalate |

---

## 7. Sub-tarefas

- [ ] 7.1: Define OTel schema (Forseti-specific)
- [ ] 7.2: Instrument settlement engine (SLIs)
- [ ] 7.3: Instrument reconciliation (accuracy metrics)
- [ ] 7.4: Ledger integrity monitoring (all balanced)
- [ ] 7.5: Structured logging (JSON, trace correlation)
- [ ] 7.6: Grafana dashboards (3 main dashboards)
- [ ] 7.7: Alert rules (Prometheus)
- [ ] 7.8: SLO tracking (error budgets)
- [ ] 7.9: Runbooks for common alerts
- [ ] 7.10: Automated remediation (where applicable)

---

## 8. KPIs for Management

```
Weekly Report:
  - Total settlement amount (R$)
  - % on-time settlement
  - Reconciliation match rate
  - Chargebacks
  - LGPD compliance score
  - Average settlement time

Monthly Report:
  - Revenue (from fees)
  - Cost of operation
  - Customer satisfaction (NPS)
  - Regulatory compliance (LGPD, CIP)
  - Risk metrics (chargebacks, fraud)
```

---

## 9. Performance Targets

| Operation | Target |
|-----------|--------|
| Settlement calculation (1000 txns) | < 1s |
| Reconciliation (10k transactions) | < 2h total |
| Ledger posting (per entry) | < 10ms |
| CNAB file generation | < 30s |
| Data export (DSR) | < 5min |
