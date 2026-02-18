# MUN-000 / STORY-005: Blind Reversal (Secure)

**Epic:** MUN-000 — Fundação Muninn | **Status:** Draft | **Estimativa:** 1.5 semanas | **Bloqueado por:** STORY-002, STORY-003

## 1. Objetivo

Implementar **blind reversal** — estorno seguro enviado para uma Spare Cell quando a Home Cell está offline. O reversal:
1. É assinado digitalmente (ECDSA P-256) para autenticidade
2. Inclui `merchant_id` no payload para auditoria
3. Tem TTL de 24h (evitar replay indefinido)
4. Não requer conexão com Home Cell (blind = "sem confirmação da home")

---

## 2. Contexto

Cenário: um cliente compra R$100, transação é processada na Home Cell, mas a célula cai antes de responder. Cliente envia dinheiro, mas não recebe confirmação. Sem blind reversal:
- Cliente fica com medo, pede reembolso
- Operador manual precisa reconciliar
- Custo e demora

Com blind reversal:
- SDK automaticamente envia estorno para Spare Cell
- Assinado + merchant_id rastreável
- Backend reconcilia quando Home Cell volta

---

## 3. Especificação

### 3.1 Blind Reversal Message

```protobuf
message BlindReversal {
  string reversal_id = 1;            // UUID v4
  string original_transaction_id = 2; // Transação sendo estornada
  string merchant_id = 3;             // Para auditoria
  string device_id = 4;               // Qual dispositivo enviou
  int64 timestamp = 5;                // Unix timestamp
  int64 ttl_seconds = 6;              // 86400 (24h)

  // Signature
  string signature_algorithm = 7;     // "ECDSA_P256_SHA256"
  bytes signature = 8;                // ECDSA P-256 signature

  // Metadata
  string original_mti = 9;            // "1200" que foi reversado
  int64 original_amount_cents = 10;   // Valor original
  string reason = 11;                 // "home_cell_timeout" | "cert_expired"
}
```

### 3.2 Signature Validation

```
Message to sign:
  serialized_protobuf = BlindReversal{
    reversal_id, original_transaction_id, merchant_id,
    device_id, timestamp, ttl_seconds,
    original_mti, original_amount_cents, reason
  } (WITHOUT signature field)

  signature = ECDSA_P256_SHA256.sign(
    private_key=device_private_key,
    message=sha256(serialized_protobuf)
  )

Backend validation:
  1. Parse message
  2. Check TTL: (now - timestamp) < ttl_seconds
  3. Extract public_key from device certificate
  4. Verify: ECDSA_P256_SHA256.verify(
       public_key=device_public_key,
       message=sha256(serialized_protobuf),
       signature=signature
     )
  5. If OK: accept reversal, mark original transaction as reversed
  6. Reconcile when Home Cell responds
```

### 3.3 Diagram

```mermaid
sequenceDiagram
  participant Client as Client (Offline)
  participant SDK as SDK
  participant HomeCell as Home Cell<br/>(Down)
  participant SpareCell as Spare Cell<br/>(Online)
  participant Backend as Backend DB

  Client->>SDK: Transaction request (online)
  SDK->>HomeCell: [1200] Request (TLS)
  Note over HomeCell: No response (timeout)
  SDK->>SDK: activatePanicMode()

  rect rgb(200, 200, 255)
    note over SDK: 1. Generate blind reversal
    SDK->>SDK: Create BlindReversal{
      original_transaction_id,
      merchant_id,
      signature: ECDSA_sign(...)
    }
  end

  rect rgb(200, 255, 200)
    note over SDK: 2. Send to Spare Cell
    SDK->>SpareCell: POST /reversal (TLS)
    SpareCell-->>SDK: 200 OK (accepted)
  end

  SpareCell->>Backend: Store blind reversal
  Note over Backend: Marked as PENDING<br/>awaiting home confirmation

  Note over HomeCell: Later: Home Cell back online
  HomeCell->>Backend: Reconnect, sync
  Backend->>HomeCell: "Transaction [1200]<br/>has blind reversal"
  HomeCell->>Backend: Confirm: "Yes, reversed"
  Backend->>Backend: Update status to CONFIRMED

  SDK->>SDK: (later) Notify client: "Reversed"
```

### 3.4 TTL Validation

```
Issued: 2026-02-17 14:30:00 UTC
TTL: 86400 seconds (24h)
Expires: 2026-02-18 14:30:00 UTC

Backend check:
  if (now > issued + ttl) {
    REJECT ("Reversal expired")
  }
```

---

## 4. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Blind Reversal

Scenario: Home cell timeout - send blind reversal
  Given home cell timed out (no response in 5s)
  When SDK detects panic condition
  Then a BlindReversal message is created
    And reversal is signed with ECDSA P-256
    And merchant_id is included (auditability)
    And reversal is sent to Spare Cell

Scenario: Signature validation - valid
  Given a BlindReversal with ECDSA signature
    And device public key is trusted
  When backend validates signature
  Then signature verification succeeds
    And reversal is accepted (200 OK)
    And stored as PENDING

Scenario: Signature validation - invalid
  Given a BlindReversal with tampered signature
  When backend validates
  Then verification fails
    And reversal is REJECTED (401 Unauthorized)
    And fraud alert is logged

Scenario: TTL expired
  Given a reversal issued 25h ago
    And TTL is 24h
  When backend validates TTL
  Then reversal is REJECTED
    And reason: "Reversal expired"

Scenario: Reconciliation when home cell recovers
  Given a blind reversal accepted by Spare Cell (PENDING)
    And home cell comes back online
  When backend syncs with home cell
  Then home cell confirms: "Original [1200] was processed"
    And reversal status changes to CONFIRMED
    And audit log shows lineage

Scenario: Device ID tracking
  Given a blind reversal with device_id="dev-abc123"
  When backend stores reversal
  Then merchant can query: "Reversals by device-id"
    And forensics can trace which device sent it
```

---

## 5. Sub-tarefas

- [ ] 5.1: Implement BlindReversal protobuf
- [ ] 5.2: ECDSA P-256 signing logic (uses device private key from STORY-002)
- [ ] 5.3: Backend endpoint: POST /reversal
- [ ] 5.4: TTL validation logic
- [ ] 5.5: Reconciliation: match blind reversal with original transaction
- [ ] 5.6: Fraud detection: multiple reversals from same device
- [ ] 5.7: Audit logging (who, when, signature verification result)
- [ ] 5.8: Testes de assinatura (valid/invalid/tampered)
- [ ] 5.9: Integration with journal (store reversal in journal)
- [ ] 5.10: Docs + RFC

---

## 6. Referência: ADR-MUN-002

> **Blind Reversal Security Requirements**
>
> 1. Signature: ECDSA P-256 (same key as mTLS client cert)
> 2. TTL: 24 hours maximum
> 3. Merchant ID: must be included for auditability
> 4. Failure mode: if signature invalid → REJECT (fail-secure)
> 5. Reconciliation: backend awaits confirmation from Home Cell
