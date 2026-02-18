# FOR-000 / STORY-002: Clearing Engine

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 2 semanas | **Bloqueado por:** STORY-001

## 1. Objetivo

Implementar **clearing engine** que processa eventos de transação e prepara clearing para bandeiras:
1. Validar campos obrigatórios (RULE-FOR-03: 24h divergence detection)
2. Agrupar transações por bandeira/data/tipo
3. Calcular netting (débitos vs créditos por merchant)
4. Preparar batches para envio a Visa/Mastercard (IPM/BaseII)
5. Rastrear status de cada clearing

---

## 2. Especificação

### 2.1 Clearing Batch Structure

```protobuf
message ClearingBatch {
  string batch_id = 1;
  string card_brand = 2;           // "VISA", "MASTERCARD"
  string file_format = 3;          // "IPM", "BaseII"
  LocalDate settlement_date = 4;
  int64 total_transactions = 5;
  int64 total_amount_cents = 6;
  repeated ClearingEntry entries = 7;
  ClearingBatchStatus status = 8;  // PENDING, SENT, CONFIRMED
  Instant created_at = 9;
}
```

### 2.2 Validation Rules

```
1. Mandatory Fields Check
   - transactionId: NOT NULL, format UUID
   - merchantId: NOT NULL, 15 chars
   - amount: > 0 cents
   - cardBrand: IN ("VISA", "MASTERCARD")
   - processingCode: 6 digits

2. Amount Validation
   - Min: 1 centavo
   - Max: 999999999 centavos (R$ 9.999.999,99)

3. Card Expiry Validation
   - If card used: expiry > transaction date
```

### 2.3 Netting Algorithm

```
Given: 100 debit transactions + 5 credit transactions (same merchant)

Calculation:
  Total Debits = sum(debit amounts)
  Total Credits = sum(credit amounts)
  Net Amount = Total Debits - Total Credits

Example:
  Debits: R$ 1000.00 = 100000 cents
  Credits: R$ 100.00 = 10000 cents
  Net = 100000 - 10000 = 90000 cents (R$ 900.00)
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Clearing Engine

Scenario: Validate transaction fields
  Given a transaction with missing transactionId
  When clearing engine validates
  Then validation fails
    And error logged: "Missing transactionId"
    And transaction is REJECTED (not added to batch)

Scenario: Group by brand and date
  Given 150 Visa transactions on 2026-02-17
    And 100 Mastercard transactions on 2026-02-17
    And 50 Visa transactions on 2026-02-18
  When clearing runs
  Then 3 batches are created:
    - Batch 1: Visa, 2026-02-17, 150 txns
    - Batch 2: Mastercard, 2026-02-17, 100 txns
    - Batch 3: Visa, 2026-02-18, 50 txns

Scenario: Netting calculation
  Given 10 debits of R$ 100.00 each (1000000 cents total)
    And 2 credits of R$ 50.00 each (10000 cents total)
  When netting is applied
  Then net amount = 990000 cents (R$ 9900.00)
    And single ClearingBatch is created with net amount
    And detailed breakdown shows debits vs credits

Scenario: 24-hour divergence detection (RULE-FOR-03)
  Given clearing batch created at 2026-02-17 14:30
  When divergence is detected at 2026-02-17 16:00 (1.5h)
  Then divergence is reported within SLA (< 24h)
    And reconciliation process is triggered
```

---

## 4. Sub-tarefas

- [ ] 4.1: Implement validation logic
- [ ] 4.2: Implement grouping (by brand/date/type)
- [ ] 4.3: Implement netting algorithm
- [ ] 4.4: ClearingBatch repository
- [ ] 4.5: File format generation (IPM, BaseII)
- [ ] 4.6: File transmission to Visa/Mastercard APIs
- [ ] 4.7: Status tracking (sent, confirmed, rejected)
- [ ] 4.8: Testes com 10k+ transactions
- [ ] 4.9: Performance benchmark (< 5 min for 100k txns)

---

## 5. Output: Clearing Files

| Format | Extension | Purpose |
|--------|-----------|---------|
| IPM (Mastercard) | .ipm | Mastercard clearing request |
| BaseII (Visa) | .txt | Visa clearing request |
| CNAB 240 | .txt | Brazilian banking standard |
