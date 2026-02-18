# ADR-MUN-002: Blind Reversal — Assinatura Digital vs Hash Simples

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder

## Contexto

Um **Blind Reversal** é um estorno enviado **quando o SDK não consegue contactar a Home Cell** (falha de rede ou morte da Célula). O SDK migra para uma Spare Cell e precisa "provar" à Spare Cell que:

1. Uma transação foi autorizada em outra célula (Home)
2. O estorno é legítimo (não replay, não forjado)

A documentação atualmente descreve verificação via **hash simples**:
```
Blind Reversal {
  original_tx_id: "ABC123",
  amount: "10050",
  hash: SHA256(original_tx_id + amount + secret)
}
```

### Vulnerabilidades do Hash Simples

1. **Replay:** Atacante captura um Blind Reversal válido e o reenvia
2. **Forgery:** Atacante sem conhecimento do `secret` gera hashes válidos (se secret for fraco)
3. **Man-in-the-Middle:** HTTPS mitigates alguns ataques, mas hash é "semântico" — não prova autoria

Uma **transação de estorno financeira** exigir mais rigor: deve-se usar **assinatura digital com mTLS**, não hash.

## Decisão

**Usar Assinatura Digital (mTLS Certificate) em vez de Hash para Blind Reversals:**

### Estrutura do Blind Reversal Assinado

```protobuf
message BlindReversalRequest {
  // Identificação
  string merchant_id = 1;        // Do certificado do SDK
  string device_id = 2;          // Do certificado do SDK
  string original_tx_id = 3;     // TX ID original na Home Cell

  // Transação
  int64 amount_cents = 4;        // Valor em centavos
  int64 timestamp_unix = 5;      // Timestamp do estorno (not original TX)

  // Assinatura (binária)
  bytes signature = 6;           // ECDSA P-256 SHA-256
  string signature_algorithm = 7; // "ES256"
  string key_id = 8;             // KID do certificado Svalinn-issued
}
```

### Payload a Assinar (Canonical Form)

```
canonical_payload = {
  "merchant_id": "MID123456789012345",
  "device_id": "DEV0001",
  "original_tx_id": "HOME_CELL_TX_ID",
  "amount_cents": 10050,
  "timestamp_unix": 1708103400
}

signature = ECDSA_Sign(
  key: device_private_key (from Secure Enclave),
  message: SHA256(canonical_JSON(payload))
)
```

### Validação no Spare Cell

1. **Extrai merchant_id do certificado mTLS** (já validado no TLS handshake)
2. **Verifica assinatura**:
   ```
   public_key = get_public_key(header.key_id)  // From Svalinn keyring
   is_valid = ECDSA_Verify(
     public_key: public_key,
     signature: request.signature,
     message: SHA256(canonical_JSON(payload))
   )
   ```
3. **Validação de Reicência (TTL)**:
   - Se `now() - timestamp > 24 horas`, rejeitar (stale)
   - Se `timestamp > now() + 5 segundos`, rejeitar (futuro/clock skew)

## Proteção Contra Replay

### Mecanismo 1: TTL (24 horas)

Um Blind Reversal é válido por **até 24 horas** a partir do `timestamp`:
- TTL garante que reversals "antigos" não podem ser reaplicados
- Alinha com típico "dispute window" de 48h dos cartões (deixa margem)

### Mecanismo 2: Nonce Global (Opcional em v1)

SDK pode incluir `nonce` aleatório único (v2):
```
nonce: UUID (36 bytes)
timestamp: unix seconds
signature covers: merchant_id + device_id + original_tx_id + nonce + timestamp
```

Spare Cell armazena `(device_id, nonce, timestamp)` em cache local e rejeita duplicatas dentro de 24h.

### Mecanismo 3: Idempotency Key (Aplicação)

O Backend (Huginn) DEVE verificar **idempotency** em nível de transação:
- Se `original_tx_id` e `device_id` já foram revertidos uma vez em 24h, retornar sucesso (idempotent)
- Previne double-reversal mesmo se nonce/timestamp falharem

## Implementação no SDK

### Pseudocódigo

```kotlin
suspend fun performBlindReversal(originalTx: Transaction, spareCellEndpoint: String) {
    // 1. Preparar payload
    val payload = BlindReversalRequest(
        merchantId = deviceCertificate.merchantId,
        deviceId = deviceCertificate.deviceId,
        originalTxId = originalTx.id,
        amountCents = originalTx.amount,
        timestampUnix = Clock.System.now().epochSeconds
    )

    // 2. Serializar canonicamente
    val canonical = canonicalJSON(payload)
    val hash = SHA256(canonical)

    // 3. Assinar com chave privada (Secure Enclave)
    val signature = secureEnclave.sign(
        data = hash,
        keyAlgorithm = "ES256"
    )

    // 4. Construir request
    val request = BlindReversalRequest(
        ...payload,
        signature = signature,
        signatureAlgorithm = "ES256",
        keyId = deviceCertificate.keyId
    )

    // 5. Enviar via mTLS (certificado já validou identidade)
    val response = httpClient.post(
        "$spareCellEndpoint/reversal/blind",
        body = request,
        tlsCertificate = deviceCertificate
    )

    if (response.status == 200) {
        logger.info("Blind reversal accepted (no network to home cell)")
        confirmReversal(originalTx)
    } else {
        logger.error("Blind reversal rejected: ${response.detail}")
    }
}
```

## Validação no Spare Cell (Pseudocódigo)

```java
@PostMapping("/reversal/blind")
public ResponseEntity<BlindReversalResponse> processBlindReversal(
    @RequestBody BlindReversalRequest request,
    HttpRequest clientRequest
) {
    // 1. Extrair merchant do certificado TLS (já validado)
    String merchantIdFromCert = extractMerchantIdFromClientCert();

    // 2. Validar que merchant no payload = merchant do cert
    if (!merchantIdFromCert.equals(request.getMerchantId())) {
        return ResponseEntity.status(403).body(
            new BlindReversalResponse(false, "Merchant mismatch")
        );
    }

    // 3. Validar TTL
    long ageSeconds = System.currentTimeMillis() / 1000 - request.getTimestampUnix();
    if (ageSeconds > 86400) { // 24h
        return ResponseEntity.status(400).body(
            new BlindReversalResponse(false, "Request expired (>24h)")
        );
    }

    // 4. Recuperar chave pública do keyring
    PublicKey publicKey = svalinnKeyring.getPublicKey(request.getKeyId());
    if (publicKey == null) {
        return ResponseEntity.status(400).body(
            new BlindReversalResponse(false, "Unknown key ID")
        );
    }

    // 5. Validar assinatura
    String canonical = canonicalJSON(request.getPayload());
    byte[] hash = SHA256(canonical);
    boolean isValid = ECDSA.verify(
        publicKey,
        request.getSignature(),
        hash
    );

    if (!isValid) {
        return ResponseEntity.status(401).body(
            new BlindReversalResponse(false, "Invalid signature")
        );
    }

    // 6. Aplicar reversal (idempotency handled by Huginn)
    ReversalResult result = huginn.executeBlindReversal(
        originalTxId = request.getOriginalTxId(),
        merchantId = request.getMerchantId(),
        deviceId = request.getDeviceId(),
        amount = request.getAmountCents()
    );

    return ResponseEntity.ok(
        new BlindReversalResponse(result.isSuccess(), result.detail())
    );
}
```

## Consequências

### Segurança

- **Prova de Autoria:** Assinatura digital prova que SDK (com chave em Secure Enclave) criou o reversal
- **Proteção contra Replay:** TTL + nonce previnem reaplicação em 24h
- **Bound ao Dispositivo:** Certificado mTLS torna reversal específico ao device/merchant pair

### Performance

- Assinatura ECDSA é **muito rápida** (< 10ms em mobile)
- Sem overhead perceptível vs hash

### Auditoria

- Assinatura é **criptograficamente verificável** vs hash (apenas verificação semântica)
- Permite rastreamento de qual device criou reversal (via key_id)

## Alternativa Considerada

**Hash + Server-Side Nonce Store:** Armazenar nonces usados em servidor. Rejeitado, pois:
- Exige coordenação entre Spare Cells (consistency horizontal)
- Nonce store pode ficar grande (24h de histórico)
- Assinatura é mais elegante e distribuída

## Relacionado

- ADR-SDK-003: Zero Trust na Borda (mTLS)
- ADR-SDK-008: Idempotency Key
- ADR-MUN-001: Panic Mode (quando Blind Reversal é acionado)
- Regra 20 (TCP Connections): Failover e verificação Merkle

## Referências

- Muninn/docs/ARCHITECTURE-OVERVIEW.md § 4.6 (CSLB Failover com Verified Blind Reversal)
- Muninn/docs/ARCHITECTURE-OVERVIEW.md § 4.3 (Ciclo de Vida da Identidade)
- Svalinn/docs/ARCHITECTURE-OVERVIEW.md: Certificate issuance and management
