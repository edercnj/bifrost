# FOR-000 / STORY-001: Domain Model (Clearing, Settlement, Reconciliation)

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 2 semanas | **Bloqueado por:** —

## 1. Objetivo

Implementar **domain model** completo com agregados imutáveis:
1. **Clearing Entity** — transação autorizada aguardando liquidação
2. **Settlement Entity** — liquidação com cálculo de taxas e data de pagamento
3. **Reconciliation Entity** — comparação com card brands
4. **Payable Entity** — valor a pagar ao lojista
5. **Ledger Entry** — lançamento contábil (imutável, append-only)

---

## 2. Agregados do Domain

### 2.1 Clearing Aggregate

```java
public record ClearingEntry(
  String clearingId,              // UUID
  String transactionId,            // De Huginn
  String merchantId,
  String cardBrand,                // "VISA", "MASTERCARD"
  long grossAmountCents,           // Valor bruto
  String currencyCode,             // "BRL"
  int processingCode,              // 000200 = purchase
  LocalDate transactionDate,
  ClearingStatus status,           // PENDING, CONFIRMED, REVERSED
  Instant createdAt
) {}

public enum ClearingStatus {
  PENDING,        // Aguardando clearing (banco/bandeira)
  CONFIRMED,      // Bandeira confirmou
  REJECTED,       // Bandeira rejeitou
  REVERSED,       // Estornado
  RECONCILED      // Reconciliado
}
```

### 2.2 Settlement Aggregate

```java
public record SettlementEntry(
  String settlementId,
  String transactionId,
  String merchantId,
  long netAmountCents,             // Valor líquido (bruto - fees)
  SettlementSchedule schedule,     // D+1, D+30, etc
  LocalDate paymentDate,           // Quando será pago
  SettlementStatus status,         // SCHEDULED, IN_FLIGHT, PAID
  Instant createdAt
) {}

public record SettlementSchedule(
  String type,                     // "D_PLUS_1", "D_PLUS_30"
  int daysOffset,                  // 1, 30, etc
  String tier,                     // "STANDARD", "PREMIUM"
) {}

public enum SettlementStatus {
  SCHEDULED,      // Agendado
  IN_FLIGHT,      // Em trânsito (batches de payout)
  PAID,           // Pago
  FAILED,         // Falha na transferência
  DISPUTED        // Em disputa (chargeback)
}
```

### 2.3 Reconciliation Aggregate

```java
public record ReconciliationEntry(
  String reconciliationId,
  String cardBrand,
  LocalDate settlementDate,
  long bifrostTotalCents,          // Total em Bifrost
  long brandTotalCents,            // Total em Visa/Mastercard
  long differenceCents,            // |bifrost - brand|
  ReconciliationStatus status,     // MATCHED, DIVERGENT, UNDER_REVIEW
  Map<String, Object> details,     // Divergences breakdown
  Instant createdAt
) {}

public enum ReconciliationStatus {
  MATCHED,           // Valores batem
  DIVERGENT,         // Divergência não-explicada
  UNDER_REVIEW,      // Em investigação
  RESOLVED           // Resolved + adjusted
}
```

### 2.4 Ledger Entry (Immutable, Append-Only)

```java
public record LedgerEntry(
  String entryId,                  // UUID (auto-generated)
  String transactionId,            // Referência
  LedgerAccount account,           // Qual conta (debit/credit)
  long amountCents,                // Valor
  String description,              // "Transaction authorization"
  Map<String, String> metadata,    // Tags: mcc, mid, tid
  Instant postedAt                 // Timestamp imutável
) {}

public enum LedgerAccount {
  ACQUIRER_LIABILITY,              // Adquirente deve
  MERCHANT_RECEIVABLE,             // Lojista vai receber
  BIFROST_REVENUE,                 // Revenue de Bifrost
  CARD_INTERCHANGE,                // Taxa de interchange
  SETTLEMENT_PAYABLE,              // Valor a pagar
  CHARGEBACK_REVERSAL,             // Estorno
  SUSPENSE                         // Conta de suspensão (em investigação)
}
```

### 2.5 Payable Aggregate

```java
public record Payable(
  String payableId,
  String merchantId,
  LocalDate settlementDate,        // Quando será pago
  long totalAmountCents,           // Total de todas as transações
  long feesCents,                  // Taxas deductadas
  long netAmountCents,             // = total - fees
  PayableStatus status,            // SCHEDULED, IN_BATCH, PAID
  List<String> transactionIds,     // Referências
  Instant createdAt
) {}

public enum PayableStatus {
  SCHEDULED,
  IN_BATCH,     // Inclusion em arquivo CNAB
  PAID,
  FAILED
}
```

---

## 3. Domain Events

```java
public sealed interface SettlementDomainEvent {
  Instant occurredAt();
}

public record TransactionAuthorizedEvent(
  String transactionId,
  String merchantId,
  long amountCents
) implements SettlementDomainEvent { /* ... */ }

public record ClearingConfirmedEvent(
  String clearingId,
  String transactionId
) implements SettlementDomainEvent { /* ... */ }

public record SettlementCalculatedEvent(
  String settlementId,
  long netAmountCents,
  LocalDate paymentDate
) implements SettlementDomainEvent { /* ... */ }

public record ReconciliationDiverenceDetectedEvent(
  String reconciliationId,
  long differenceCents
) implements SettlementDomainEvent { /* ... */ }
```

---

## 4. Data Contracts (Protobuf)

```protobuf
message ClearingEntry {
  string clearing_id = 1;
  string transaction_id = 2;
  string merchant_id = 3;
  string card_brand = 4;
  int64 gross_amount_cents = 5;
  string currency_code = 6;
  string status = 7;
  int64 created_at_timestamp = 8;
}

message SettlementEntry {
  string settlement_id = 1;
  string transaction_id = 2;
  string merchant_id = 3;
  int64 net_amount_cents = 4;
  string d_plus = 5;               // "D_PLUS_1", "D_PLUS_30"
  int64 payment_date_timestamp = 6;
  string status = 7;
}

message LedgerEntry {
  string entry_id = 1;
  string transaction_id = 2;
  string account = 3;              // MERCHANT_RECEIVABLE, etc
  int64 amount_cents = 4;          // Can be negative
  string description = 5;
  int64 posted_at_timestamp = 6;
}
```

---

## 5. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Financial Settlement Domain Model

Scenario: Create clearing entry from authorized transaction
  Given a transaction authorized by Huginn
  When Forseti ingests the event
  Then a ClearingEntry is created with status=PENDING
    And clearing_id is UUID
    And gross_amount_cents is preserved exactly

Scenario: Double-entry ledger posting
  Given an authorization of R$ 100.00
  When settlement calculates net amount (R$ 99.00 after 1% fee)
  Then TWO ledger entries are created:
    - Debit: MERCHANT_RECEIVABLE +9900 cents
    - Credit: BIFROST_REVENUE +100 cents
    And debit amount == credit amount (balanced)

Scenario: Settlement schedule D+1
  Given a transaction on 2026-02-17
    And merchant has D+1 schedule
  When settlement is calculated
  Then paymentDate is 2026-02-18
    And status is SCHEDULED

Scenario: Payable aggregation
  Given 100 transactions for same merchant on same date
  When settlement runs
  Then ONE payable is created (aggregated)
    And totalAmountCents = sum(all 100)
    And transactionIds list contains all 100 IDs

Scenario: Immutable ledger
  Given a ledger entry posted to MERCHANT_RECEIVABLE
  When ledger persistence layer is called
  Then entry is INSERT-only (no UPDATE)
    And entry is returned with entryId and postedAt
    And no fields can be modified after posting
```

---

## 6. Sub-tarefas

- [ ] 6.1: Define Java records for all aggregates
- [ ] 6.2: Implement domain events (sealed interface)
- [ ] 6.3: Create value objects (Amount, CurrencyCode, etc)
- [ ] 6.4: Ledger repository (append-only)
- [ ] 6.5: Clearing repository
- [ ] 6.6: Settlement repository
- [ ] 6.7: Payable repository
- [ ] 6.8: Testes unitários do domain model
- [ ] 6.9: Protobuf schema definition
- [ ] 6.10: Domain exception hierarchy

---

## 7. Dependências

- **Bloqueia:** STORY-002 (Clearing Engine usa ClearingEntry)
- **Bloqueia:** STORY-003 (Settlement Engine usa SettlementEntry)
- **Bloqueia:** STORY-004 (Reconciliation usa ReconciliationEntry)

---

## 8. Referência: Double-Entry Bookkeeping

```
Para cada transação autorizada:
  Credit (origem do dinheiro): ACQUIRER_LIABILITY
  Debit (destino do dinheiro): MERCHANT_RECEIVABLE

Exemplo: Autorização de R$ 100.00
  [LedgerEntry] Debit: MERCHANT_RECEIVABLE +10000
  [LedgerEntry] Credit: ACQUIRER_LIABILITY -10000
  → Ledger always balanced (sum = 0)
```
