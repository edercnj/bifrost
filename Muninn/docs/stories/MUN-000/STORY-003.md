# MUN-000 / STORY-003: Journal (Store & Forward)

**Epic:** MUN-000 — Fundação Muninn
**Status:** Draft
**Prioridade:** P0 (Crítico)
**Estimativa:** 2 semanas
**Autor:** Eder
**Bloqueado por:** STORY-001, STORY-002

---

## 1. Objetivo

Implementar **muninn-journal** — persistência local de transações quando o dispositivo está offline. O journal garante:
1. **Idempotência**: cada transação tem `idempotency_key` (UUID v4) única
2. **Merkle Proofs**: recibos criptográficos que provam que o cliente pagou
3. **Offline Persistence**: armazenar até 50.000 transações (configurável) em SQLite/arquivo binário
4. **Automatic Retry**: ao recuperar conexão, reenviar transações do journal
5. **Expiration Policy**: descartar entradas antigas (default: 30 dias)

---

## 2. Contexto

Transações financeiras NUNCA devem ser perdidas. Se o dispositivo perder conectividade APÓS submeter uma transação:
- O backend pode ter processado (mas resposta perdida)
- O cliente não sabe se foi aprovado ou não
- Sem idempotência, reenviar = risco de cobrança dupla

O journal resolve isto armazenando **recibos criptográficos** (Merkle proofs) do backend que provam que a transação foi processada.

---

## 3. Especificação

### 3.1 Estrutura do Journal Entry

```protobuf
message JournalEntry {
  string idempotency_key = 1;       // UUID v4, gerado no cliente
  string transaction_id = 2;         // ID retornado pelo backend
  bytes request_payload = 3;         // Transação original (criptografada)
  int64 submitted_at = 4;            // Timestamp local
  int64 response_received_at = 5;    // Quando backend respondeu (0 se offline)

  // Merkle proof do backend
  bytes merkle_root = 6;             // SHA256(merkle_tree_root)
  bytes merkle_path = 7;             // Caminho no árvore para validação
  string merkle_signature = 8;       // Backend assinatura do merkle root

  JournalStatus status = 9;
  string response_code = 10;         // RC do backend
}

enum JournalStatus {
  PENDING = 0;                       // Aguardando resposta
  CONFIRMED = 1;                     // Backend respondeu + merkle proof OK
  EXPIRED = 2;                       // Entrada expirou (30 dias)
  FAILED = 3;                        // Backend rejeitou (non-retryable)
}
```

### 3.2 Merkle Tree (Proof of Payment)

```
        Root (merkle_root)
         /          \
      H(A+B)      H(C+D)
      /    \      /     \
    H(A)  H(B)  H(C)   H(D)
    |     |     |      |
   Entry Entry Entry  Entry
    1     2     3      4
```

Backend agrupa múltiplas transações e gera uma **árvore de hash Merkle**. Para cada transação, retorna:
- `merkle_root`: hash raiz da árvore
- `merkle_path`: caminho do entry até a raiz
- `merkle_signature`: assinatura RSA-2048 do merkle root

Cliente pode validar localmente: `H(entry) + path == root`, sem confiar no backend novamente.

### 3.3 Diagrama de Fluxo (Online → Offline → Online)

```mermaid
graph TD
  A["Client submits transaction"]
  B["SDK generates idempotency_key<br/>(UUID v4)"]
  C["Store in journal (PENDING)"]
  D{"Connection OK?"}

  D -->|YES| E["Send to backend with<br/>idempotency_key"]
  E --> F{"Response OK?"}
  F -->|YES| G["Receive merkle proof"]
  G --> H["Validate merkle proof<br/>(local verification)"]
  H --> I{"Proof valid?"}
  I -->|YES| J["Update journal (CONFIRMED)<br/>+ store merkle_root"]
  J --> K["Return success to app"]

  F -->|NO| L["Entry stays PENDING"]
  D -->|NO| L

  L --> M["Device goes offline"]
  M --> N["Later: device reconnects"]
  N --> O["Retry PENDING entries<br/>(RULE-MUN-03: max 50k)"]
  O --> P["Same idempotency_key<br/>→ backend deduplicates"]
  P --> G

  I -->|NO| Q["PANIC_MODE<br/>(backend compromised?)"]

  style J fill:#90EE90
  style K fill:#90EE90
  style Q fill:#FFB6C1
```

### 3.4 Expiration Policy

```
Default: 30 days
Configurable via config: simulator.journal.expiration_days

Cleanup:
- Executar daily (background task)
- Remover entries com (now - created_at) > expiration_days
- Log: "Expired 15 journal entries older than 30 days"
```

### 3.5 Storage Implementation

**Android/iOS:**
- Engine: SQLite (libsqlite3)
- Encryption: SQLCipher (AES-256)
- Location: app's private sandbox

**Linux PoA:**
- Engine: Custom binary format (protobuf serialization)
- Encryption: OpenSSL EVP (AES-256-CBC)
- Location: `/var/lib/muninn/journal.bin`

---

## 4. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Journal (Store & Forward)

Scenario: Transaction submitted while offline
  Given device is offline
  When SDK submits a transaction
  Then idempotency_key (UUID v4) is generated
    And entry is stored in journal with status=PENDING
    And entry is persisted to SQLite/disk
    And response returned to app: "OFFLINE: will retry"

Scenario: Merkle proof validation
  Given backend responds with merkle_root, merkle_path, signature
  When SDK validates the proof
  Then H(entry) combined with merkle_path should equal merkle_root
    And RSA-2048 signature should verify with backend public key
    And entry status is updated to CONFIRMED
    And merkle_root is stored for future reference

Scenario: Retry with idempotency key
  Given a PENDING journal entry with idempotency_key="abc-123"
  And backend has already processed this transaction
  When SDK reconnects and retries with same idempotency_key
  Then backend recognizes duplicate (idempotency check)
    And returns 200 OK (not 409 Conflict)
    And resends merkle proof
    And SDK confirms entry

Scenario: Journal expiration
  Given entries older than 30 days
  When daily cleanup runs
  Then old entries are removed from journal
    And log shows "Expired 5 entries"
    And database size remains controlled

Scenario: Journal size limit
  Given max 50k entries configured
  And journal has 50,000 entries
  When new transaction arrives
  Then oldest CONFIRMED entry is evicted (FIFO)
    And new entry is added
    And counter shows "journal.entries: 50000"

Scenario: Merkle proof verification fails
  Given a journal entry with invalid merkle signature
  When SDK validates proof
  Then verification fails
    And entry stays PENDING (retry on next attempt)
    And PANIC_MODE is NOT triggered (proof is async, not critical path)

Scenario: Journal recovery after crash
  Given device crashed with 5 PENDING entries
  When device restarts
  Then journal is loaded from SQLite
    And PENDING entries are recovered
    And retry loop starts automatically
    And user sees progress indicator
```

---

## 5. Sub-tarefas

- [ ] 5.1: Design database schema (SQLite + SQLCipher)
- [ ] 5.2: Implement JournalEntry protobuf + serialization
- [ ] 5.3: Implement Merkle tree validation (C++ core)
- [ ] 5.4: Android SQLCipher integration (Room + SQLCipher)
- [ ] 5.5: iOS SQLCipher integration (FMDB + SQLCipher)
- [ ] 5.6: Linux PoA binary format + encryption
- [ ] 5.7: Automatic retry scheduler (exponential backoff)
- [ ] 5.8: Expiration cleanup (daily background task)
- [ ] 5.9: Recovery after crash (automatic load + retry)
- [ ] 5.10: Testes com full offline scenario (24h+ offline, 5000+ entries)

---

## 6. Data Contracts

```protobuf
message JournalStats {
  int64 pending_count = 1;
  int64 confirmed_count = 2;
  int64 expired_count = 3;
  int64 total_entries = 4;
  double storage_bytes = 5;           // MB
}

message JournalCleanupResult {
  int64 expired_removed = 1;
  int64 failed_removed = 2;           // Non-retryable errors
  int64 remaining = 3;
}
```

---

## 7. Dependências

- **Bloqueia:** STORY-004 (Panic Mode usa journal para recovery)
- **Depende de:** STORY-001 (Router seleciona célula para retry)
- **Depende de:** STORY-002 (mTLS para enviar merkle proof com segurança)

---

## 8. Referências

- [Merkle Tree](https://en.wikipedia.org/wiki/Merkle_tree)
- [Idempotency in REST APIs](https://tools.ietf.org/html/draft-idempotency-header-last-call-01)
- [SQLCipher Documentation](https://www.zetetic.net/sqlcipher/sqlcipher-api/)
- [Protobuf Serialization](https://developers.google.com/protocol-buffers)
