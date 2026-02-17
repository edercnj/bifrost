# FOR-000 / STORY-003: Settlement Engine

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 2.5 semanas | **Bloqueado por:** STORY-001, STORY-002

## 1. Objetivo

Implementar **settlement engine** que calcula taxas (MDR, interchange), determina datas de pagamento (D+N), e cria agenda de recebíveis:
1. Aplicar Fee Profile (MDR %, interchange) do lojista
2. Calcular net amount (bruto - fees)
3. Agendar pagamento conforme D+N (D+1, D+30, etc)
4. Suportar antecipação com desconto
5. Gerar payables para cada data de pagamento

---

## 2. Especificação

### 2.1 Fee Profile Contract

```protobuf
message FeeProfile {
  string fee_profile_id = 1;
  string merchant_id = 2;
  map<string, FeeRule> fee_rules = 3;  // key: "VISA_DEBIT", "MC_CREDIT"
  string settlement_tier = 4;           // "STANDARD" (D+30), "PREMIUM" (D+1)
  bool enable_anticipation = 5;
  double anticipation_discount_pct = 6; // 1.5% = 0.015
  int64 effective_date = 7;
}

message FeeRule {
  string card_brand = 1;
  string card_type = 2;                // "DEBIT", "CREDIT"
  double mdr_percent = 3;              // 1.5 = 1.5%
  int64 interchange_cents = 4;         // Fixed fee in cents
}
```

### 2.2 Settlement Calculation

```
Transaction: R$ 100.00 (10000 cents)
Fee Profile:
  - Visa Debit: MDR 1.5% + R$ 0.10 interchange
  - Tier: STANDARD (D+30)

Calculation:
  1. Gross Amount: 10000 cents
  2. MDR: 10000 * 0.015 = 150 cents
  3. Interchange: 10 cents
  4. Total Fees: 160 cents
  5. Net Amount: 10000 - 160 = 9840 cents
  6. Payment Date: T+30 (30 days from transaction)

Ledger Posting:
  Debit: MERCHANT_RECEIVABLE 9840 cents
  Credit: BIFROST_REVENUE 160 cents (fees)
```

### 2.3 Settlement Schedule

```java
public enum SettlementTier {
  STANDARD,    // D+30 (30 days)
  PREMIUM,     // D+1 (next business day)
  EXPRESS,     // D+0 (same day, high fees)
  CUSTOM       // Negotiated
}

public record SettlementSchedule(
  SettlementTier tier,
  int daysOffset,                    // 1, 30, custom
  String description                 // "Next business day", "30 days"
) {}
```

### 2.4 Anticipation

```
Scenario: Merchant requests anticipation
  Original settlement date: 2026-03-19 (D+30)
  Anticipation request date: 2026-02-20
  Days early: 27 days
  Anticipated payment date: 2026-02-20 (today)

Discount calculation:
  Anticipation discount rate: 1.5% per 30 days
  Days early / 30 * 1.5% = 27 / 30 * 1.5% = 1.35%

Receivable (before anticipation): 9840 cents
Anticipation discount: 9840 * 0.0135 = 132.84 cents ≈ 133 cents
Net anticipated amount: 9840 - 133 = 9707 cents
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Settlement Engine

Scenario: Apply MDR and calculate net amount
  Given a transaction of R$ 100.00
    And fee profile with MDR=1.5% + R$ 0.10 interchange
  When settlement is calculated
  Then net amount = R$ 98.40
    And fees posted to ledger (debit MERCHANT, credit BIFROST)

Scenario: D+30 settlement schedule
  Given transaction on 2026-02-17
    And merchant has STANDARD tier (D+30)
  When settlement date is calculated
  Then payment_date = 2026-03-19
    And status = SCHEDULED

Scenario: Anticipation with discount
  Given receivable of R$ 1000.00
    And merchant requests anticipation (27 days early)
    And discount rate is 1.5% per 30 days
  When anticipation is applied
  Then discount = R$ 13.50
    And anticipated amount = R$ 986.50

Scenario: Multiple fee rules per brand
  Given Visa Debit (1.5% MDR), Visa Credit (2.0% MDR)
    And transaction is CREDIT
  When settlement calculates
  Then 2.0% MDR is applied (not 1.5%)
    And correct net amount is calculated
```

---

## 4. Sub-tarefas

- [ ] 4.1: Implement Fee Profile model + repository
- [ ] 4.2: MDR + Interchange calculation
- [ ] 4.3: Settlement tier mapping (D+1, D+30, custom)
- [ ] 4.4: Payment date calculation (business days)
- [ ] 4.5: Payable aggregation (per merchant/per date)
- [ ] 4.6: Anticipation discount calculation
- [ ] 4.7: Ledger postings (balanced entries)
- [ ] 4.8: Testes com diferentes fee profiles
- [ ] 4.9: Integration with Vanir (fee profiles)
- [ ] 4.10: Dashboard: merchant receivables schedule

---

## 5. Observabilidade

| Métrica | Tipo | Descrição |
|---------|------|-----------|
| `forseti.fee.calculated` | Counter | Taxas calculadas |
| `forseti.settlement.time` | Histogram | Tempo até pagamento |
| `forseti.anticipation.requests` | Counter | Solicitações de antecipação |
