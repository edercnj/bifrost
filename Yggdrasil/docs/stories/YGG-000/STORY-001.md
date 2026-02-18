# YGG-000 / STORY-001: Store & World State (YugabyteDB + immuDB Ledger)

**Epic:** YGG-000
**Status:** Draft
**Bloqueada Por:** — (Iniciadora)
**Prioridade:** CRÍTICA
**Data:** 2026-02-16

## Objetivo

Implementar dupla persistência:
1. **Ledger (immuDB)**: Histórico criptograficamente verificável, imutável, append-only
2. **World State (YugabyteDB)**: Visão SQL materializada para queries rápidas

Toda transação processa-se simultaneamente em ambos, garantindo imutabilidade + queryabilidade.

## Especificação

### Arquitetura Dual-Write

```
Huginn (Transaction)
    ↓
Yggdrasil Sidecar / Controller:
    ├→ Write to immuDB (LEDGER):
    │  {event: TX_EXECUTED, tx_id, amount, from, to, timestamp, merkle_proof}
    │  (Append-only, signed by block height)
    │
    └→ Write to YugabyteDB (WORLD STATE):
       UPDATE accounts SET balance = balance - amount WHERE id = from
       UPDATE accounts SET balance = balance + amount WHERE id = to
       INSERT INTO transactions (...) VALUES (...)
```

### Schemas

**immuDB Ledger Structure (Key-Value):**
```
Key: ledger/block/{block_height}/{tx_index}
Value: {
  tx_id: UUID,
  type: "DEBIT_SALE" | "CREDIT" | "REVERSAL",
  timestamp: 2026-02-16T14:30:00Z,
  from_merchant: M-123456789012345,
  to_account: A-789,
  amount_cents: 10000,
  status: "SUCCESS",
  response_code: "00",
  merkle_root: "sha256:abc123def456...",
  block_height: 12345,
  block_timestamp: 2026-02-16T14:30:01Z,
  signature: "...validator-signed...",
}

Key: ledger/merkle_root/{block_height}
Value: {
  root_hash: "sha256:xyz789...",
  timestamp: 2026-02-16T14:30:01Z,
  transactions_count: 150,
  previous_root: "sha256:prev...",
}
```

**YugabyteDB World State (SQL):**
```sql
-- Transactions (fact table)
CREATE TABLE simulator.transactions (
    id BIGSERIAL PRIMARY KEY,
    tx_id UUID NOT NULL UNIQUE,
    workload_type VARCHAR(20),
    merchant_id VARCHAR(15),
    terminal_id VARCHAR(8),
    amount_cents BIGINT NOT NULL,
    response_code VARCHAR(2),
    status VARCHAR(20),              -- SUCCESS, FAILED, REVERSED
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

    INDEX idx_merchant_created (merchant_id, created_at DESC),
    INDEX idx_response_code (response_code),
    INDEX idx_status (status)
);

-- Accounts (dimension table)
CREATE TABLE simulator.accounts (
    id BIGSERIAL PRIMARY KEY,
    account_id VARCHAR(20) UNIQUE NOT NULL,
    balance_cents BIGINT DEFAULT 0,
    merchant_id VARCHAR(15),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

    INDEX idx_merchant (merchant_id)
);

-- Merkle Tree Snapshots (for verification)
CREATE TABLE simulator.merkle_snapshots (
    id BIGSERIAL PRIMARY KEY,
    block_height BIGINT UNIQUE NOT NULL,
    root_hash VARCHAR(64) NOT NULL,
    transaction_count INT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

    INDEX idx_block_height (block_height)
);
```

### Transactional Consistency

When writing transaction T:

1. **Begin distributed transaction** (2-phase commit preparation)
2. **Write to immuDB** (append T to ledger)
   - Immutable, cryptographically signed
   - Status: PENDING → COMMITTED
3. **Write to YugabyteDB** (update World State)
   - Update account balances
   - Insert transaction record
4. **Commit both** (2PC phase 2)
   - Both succeed: ✅ T is FINAL
   - Either fails: ❌ ROLLBACK both, retry

**Failure Handling:**
```java
try {
    // Phase 1: Prepare
    immuDB.begin();
    yugabyteDB.begin();

    // Write Ledger
    immuDB.append({tx_id, amount, ...});
    immuDB.commit();

    // Write World State
    yugabyteDB.executeUpdate("UPDATE accounts SET balance = ...");
    yugabyteDB.commit();

    // Phase 2: Success
    LOG.info("Transaction {} committed to both stores", tx_id);

} catch (ImmuDBException | YugabyteException e) {
    // Rollback
    immuDB.rollback();
    yugabyteDB.rollback();
    throw new TransactionFailedException(tx_id, e);
}
```

### Merkle Root Computation

After sealing a block (every 1 second or 100 transactions):

```
1. Collect all transactions in block: [TX1, TX2, ..., TXN]
2. Hash each transaction:
   hash(TX1) = sha256(serialize(TX1))
   hash(TX2) = sha256(serialize(TX2))
   ...
3. Build binary Merkle tree (bottom-up):
   Level 0: [hash(TX1), hash(TX2), hash(TX3), hash(TX4), ...]
   Level 1: [hash(hash(TX1) || hash(TX2)), hash(hash(TX3) || hash(TX4)), ...]
   ...
   Root: single hash representing all transactions
4. Sign root with Validator (Svalinn):
   signature = sign(merkle_root, validator_private_key)
5. Store in immuDB:
   ledger/merkle_root/{block_height} = {root, signature, timestamp}
6. Also in YugabyteDB:
   INSERT INTO merkle_snapshots (block_height, root_hash) VALUES (...)
```

### Queries on World State (Examples)

```sql
-- Balance de uma conta
SELECT balance_cents / 100.0 AS balance_dollars
FROM simulator.accounts
WHERE account_id = 'A-123';

-- Transações de um merchant (últimas 24h)
SELECT tx_id, amount_cents, status, created_at
FROM simulator.transactions
WHERE merchant_id = 'M-123456789012345'
  AND created_at > NOW() - INTERVAL '24 hours'
ORDER BY created_at DESC
LIMIT 100;

-- Totalizações por dia
SELECT DATE(created_at) AS day, COUNT(*) AS count, SUM(amount_cents) AS total
FROM simulator.transactions
WHERE response_code = '00'
GROUP BY DATE(created_at)
ORDER BY day DESC;
```

### CDC (Change Data Capture) Integration

YugabyteDB CDC captures changes and publishes to RabbitMQ:

```json
{
  "op": "INSERT",
  "table": "transactions",
  "txn_id": "uuid-123",
  "values": {
    "id": 1001,
    "tx_id": "uuid-123",
    "amount_cents": 10000,
    "status": "SUCCESS"
  },
  "timestamp": "2026-02-16T14:30:00Z"
}
```

Yggdrasil Streamer consumes CDC and replicates to other regional Stamps.

## Gherkin

```gherkin
Feature: Yggdrasil Dual-Store Persistence

  Scenario: Transaction written to both Ledger and World State
    Given a transaction T1 with amount 100.00
    When Controller processes T1
    Then immuDB receives append(ledger/tx/T1)
    And YugabyteDB receives INSERT into transactions
    And both writes complete successfully
    And transaction status = COMMITTED
    And T1 is immutable in immuDB
    And T1 is queryable via SQL in YugabyteDB

  Scenario: Merkle Root computed and stored
    Given block contains 150 transactions
    When Controller seals the block
    Then computes sha256(merkle_tree(all_txns))
    And signs root with Validator private key
    And stores in immuDB under ledger/merkle_root/{block_height}
    And stores in YugabyteDB merkle_snapshots table
    And publishes to topic yggdrasil.block_sealed

  Scenario: World State queryable for analytics
    Given 10,000 transactions committed to Yggdrasil
    When analyst queries for "transactions by response_code"
    Then YugabyteDB returns count by RC in < 500ms
    And results match transactions in Ledger
    And immutability guaranteed by immuDB

  Scenario: CDC replicates to other Stamp
    Given transaction written to YugabyteDB in Stamp-BR-SP
    When CDC detects INSERT on transactions table
    Then publishes event to RabbitMQ topic bifrost.cdc.transactions
    And Yggdrasil Streamer in Stamp-US-NY consumes event
    And replicates transaction to US Stamp YugabyteDB
    And Merkle proof validates consistency
```

## Sub-tarefas

- [ ] Protobuf contract para Ledger entry
- [ ] YugabyteDB schema design + migration (Flyway)
- [ ] immuDB SDK integration (Java)
- [ ] CDC configuration para YugabyteDB
- [ ] Merkle Tree implementation (Bouncy Castle)
- [ ] 2-Phase Commit logic
- [ ] Monitoring: Ledger write latency, World State consistency checks

## Referências

- [YugabyteDB Documentation](https://docs.yugabyte.com/)
- [immuDB — Authenticated Ledger](https://immudb.io/)
- [Merkle Trees](https://en.wikipedia.org/wiki/Merkle_tree)

---

**Próxima Story:** STORY-002 (Sidecar Core)
