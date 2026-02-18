# MUN-000 / STORY-002: Security Layer (mTLS + SPKI)

**Epic:** MUN-000 — Fundação Muninn
**Status:** Draft
**Prioridade:** P0 (Crítico)
**Estimativa:** 2.5 semanas
**Autor:** Eder
**Bloqueado por:** —

---

## 1. Objetivo

Implementar **muninn-security** — camada que gerencia identidade do dispositivo e criptografia mútua (mTLS). O SDK deve:
1. Gerar/armazenar chave privada no **Secure Enclave** (iOS) ou **Android Keystore** (Android)
2. Realizar handshake TLS 1.3 com **certificate pinning** para validação de backend
3. Implementar **SPKI (Subject Public Key Info)** pinning para resistência a compromisso de CAs
4. Rotacionar certificados de forma automática e graciosa (sem desconectar)
5. Suportar **device attestation** (Play Integrity no Android, App Attest no iOS)

---

## 2. Contexto

Muitos SDKs móveis sofrem com:
- **Roubos de credenciais** porque chaves são armazenadas em plain text ou RAM
- **Man-in-the-middle** porque não validam certificados do backend adequadamente
- **Comprometimento de CAs** — se uma CA intermediária for comprometida, qualquer certificado emitido por ela é válido (risco sistêmico)

A estratégia do Muninn:
- **Hardware-backed keys** — chave privada nunca sai do Secure Enclave/Keystore
- **SPKI Pinning** — aceita apenas certificados que contêm uma chave pública específica
- **Device Attestation** — prova ao backend que o SDK está rodando em um dispositivo legítimo

---

## 3. Especificação

### 3.1 Fluxo de Segurança

```
1. ONBOARDING (primeira execução)
   ┌─────────────────────────────────────┐
   │ SDK gera chave ECDSA P-256 no       │
   │ Secure Enclave / Keystore (nunca    │
   │ exportável)                         │
   │ Public Key → envia para Svalinn     │
   └────────────┬────────────────────────┘
                │
                ▼
   ┌─────────────────────────────────────┐
   │ Svalinn retorna certificado X.509   │
   │ assinado + SPI (Subject Public Key) │
   │ Pinning hash                        │
   └────────────┬────────────────────────┘
                │
                ▼
   ┌─────────────────────────────────────┐
   │ SDK armazena:                       │
   │ - Cert + chain em Secure Storage    │
   │ - SPKI hash (pinning)               │
   │ - Device attestation token          │
   └─────────────────────────────────────┘

2. TRANSAÇÃO (a cada request)
   ┌──────────────────────┐
   │ SDK usa TLS 1.3 com  │
   │ client cert + SPKI   │
   │ pinning validation   │
   └──────────┬───────────┘
              │
              ▼
   ┌──────────────────────────────────────┐
   │ Backend valida:                      │
   │ - Client cert (X.509)                │
   │ - SPKI hash (pinning)                │
   │ - Device attestation token           │
   └────────────┬─────────────────────────┘
                │
                ▼
              ✓ Transaction OK

3. CERT ROTATION (automático, a cada 90 dias)
   ┌──────────────────────────────────────┐
   │ SDK notifica backend: "cert expira   │
   │ em 7 dias"                           │
   │ (no próximo request)                 │
   └──────────┬─────────────────────────┘
              │
              ▼
   ┌──────────────────────────────────────┐
   │ Backend retorna novo cert (CSR/OCSP) │
   │ ou envia push para renovação proativa │
   └──────────┬─────────────────────────┘
              │
              ▼
   ┌──────────────────────────────────────┐
   │ SDK:                                 │
   │ - Armazena novo cert                 │
   │ - Verifica SPKI (deve bater)         │
   │ - Remove cert antigo                 │
   │ - Continua usando nova chave         │
   └──────────────────────────────────────┘
```

### 3.2 Data Contracts

```protobuf
// muninn_security.proto

message DeviceIdentity {
  string device_id = 1;              // e.g., "dev-550e8400-e29b-41d4-a716-446655440000"
  string platform = 2;               // "android" | "ios" | "linux_pos"
  bytes public_key = 3;              // Raw ECDSA P-256 public key
  string certificate_pem = 4;        // X.509 cert (PEM encoded)
  string spki_pin_hash = 5;          // SHA256(SubjectPublicKeyInfo)
  int64 cert_issued_at = 6;          // Unix timestamp
  int64 cert_expires_at = 7;         // Unix timestamp (90 dias)
  string attestation_token = 8;      // Play Integrity (Android) ou App Attest (iOS)
}

message TLSHandshakeConfig {
  string ca_bundle_pem = 1;          // Chain de CAs (Svalinn)
  string expected_hostname = 2;      // e.g., "ubc-br-1.bifrost.io"
  repeated string spki_pins = 3;     // Múltiplos SPKI hashes (pinning)
  string tls_version = 4;            // "TLS1.3"
  int32 handshake_timeout_ms = 5;    // 5000ms
}

message CertRotationNotice {
  int64 expires_at = 1;
  int64 days_remaining = 2;
  string action = 3;                 // "rotate_now" | "rotate_soon"
}
```

### 3.3 SPKI Pinning Implementation

```
1. Backend fornece SPKI hash (SHA256) durante onboarding
2. SDK extrai a chave pública do certificado X.509 recebido
3. Calcula SHA256(SubjectPublicKeyInfo) localmente
4. Compara com hash esperado — deve bater
5. Se não bater → RECUSAR conexão (fail-secure)

Vantagem sobre certificate pinning convencional:
- Certificado pode mudar (renewal), mas SPKI (chave pública) permanece
- Se issuer trocar, desde que use a mesma chave pública, conexão continua válida
```

**Cálculo SPKI:**
```
SubjectPublicKeyInfo (DER encoded) = SEQUENCE {
  AlgorithmIdentifier,
  BIT STRING (public_key)
}
spki_pin = SHA256(SubjectPublicKeyInfo in DER)
```

### 3.4 Device Attestation

**Android (Play Integrity API):**
- SDK obtém `integrityToken` da PlayStore
- Token contém: device integrity (PLAY_RECOGNIZED), App certification, user auth
- Token é enviado ao backend a cada transação
- Backend valida com Google (ou utiliza cached validation)
- Rejeita: jailbreak, emuladores não-assinados, versões re-signed

**iOS (App Attest):**
- SDK usa `DCAppAttestService.generateAssertion()`
- Atestado contém: device identifier, App signature, timestamp
- Signature é validada com Apple
- Rejeita: jailbreak, sideloaded apps, tampering

### 3.5 Diagrama de Sequência (Handshake TLS 1.3)

```mermaid
sequenceDiagram
  participant SDK as SDK<br/>(muninn-security)
  participant Device as Secure Enclave<br/>(Hardware)
  participant Backend as Backend<br/>(mTLS endpoint)

  SDK->>Device: "sign(TLS_CLIENT_HELLO)"
  Device-->>SDK: Signature (private key nunca sai)

  SDK->>Backend: ClientHello + Client Certificate
  Note over Backend: Validar cert chain + SPKI hash

  Backend-->>SDK: ServerHello + Server Certificate
  SDK->>SDK: Validar server cert + SPKI

  alt SPKI válido
    SDK->>Device: "sign(TLS_FINISHED)"
    Device-->>SDK: Signature
    SDK->>Backend: ClientFinished (mTLS estabelecido)
    Backend-->>SDK: ServerFinished (encrypted record)
    Note over SDK,Backend: Conexão criptografada E2EE
  else SPKI inválido
    SDK->>SDK: REJECT (fail-secure)
    SDK-->>Backend: TCP RST
  end
```

### 3.6 State Machine (Ciclo de Vida do Certificado)

```mermaid
stateDiagram-v2
  [*] --> ONBOARDING: App instala SDK

  ONBOARDING --> GENERATING_KEY: Gera chave no Secure Enclave
  GENERATING_KEY --> CSR_SENT: Envia CSR para Svalinn
  CSR_SENT --> CERT_RECEIVED: Recebe cert + SPKI hash
  CERT_RECEIVED --> VALID: Armazena cert + verifica SPKI

  VALID --> VALID: Usa cert por 90 dias (transações normais)

  VALID --> EXPIRING_SOON: 7 dias antes do vencimento
  EXPIRING_SOON --> EXPIRING_SOON: Avisa backend (header) a cada req

  EXPIRING_SOON --> ROTATING: Backend envia novo cert
  ROTATING --> VERIFY_SPKI: Valida SPKI do novo cert

  alt SPKI válido
    VERIFY_SPKI --> VALID: Novo cert ativado, antigo removido
  else SPKI inválido
    VERIFY_SPKI --> PANIC_MODE: Falha crítica de segurança
  end

  VALID --> EXPIRED: Cert venceu (erro de backend)
  EXPIRED --> PANIC_MODE: Nenhum cert válido

  PANIC_MODE --> RECOVERY: (STORY-004)

  [*] ←--> PANIC_MODE: Falha crítica
```

---

## 4. Critérios de Aceitação (Gherkin)

```gherkin
Feature: mTLS + SPKI Pinning

Scenario: Onboarding - gerar chave no Secure Enclave
  Given um app recém-instalado
  When SDK inicializa
  Then uma chave ECDSA P-256 é gerada no Secure Enclave
    And a chave nunca é exportada da hardware
    And public key é enviado para Svalinn

Scenario: Receber certificado e validar SPKI
  Given o SDK recebeu cert + SPKI hash de Svalinn
  When calcula SHA256(SubjectPublicKeyInfo) localmente
  Then o hash bate com o valor esperado
    And cert é armazenado em Secure Storage

Scenario: TLS Handshake com SPKI Pinning
  Given um cert válido e SPKI pinning configurado
  When o SDK conecta ao backend
  Then TLS 1.3 handshake é executado com client cert
    And SPKI do servidor é validado
    And conexão é E2EE (encrypted)

Scenario: SPKI inválido - fail-secure
  Given um backend comprometido retorna cert com SPKI diferente
  When SDK valida SPKI
  Then a conexão é REJEITADA
    And TCP connection é fechada
    And erro é registrado (log + telemetria)
    And SDK entra em PANIC_MODE

Scenario: Device Attestation (Android)
  Given Android com Play Integrity API disponível
  When SDK submete uma transação
  Then um integrityToken é obtido do PlayStore
    And token é enviado ao backend no header TLS
    And backend valida com Google

Scenario: Device Attestation (iOS)
  Given iOS com App Attest disponível
  When SDK submete uma transação
  Then um assertion é gerado via DCAppAttestService
    And assertion é enviado ao backend no header TLS
    And backend valida com Apple

Scenario: Certificado expirando em 7 dias
  Given um cert que expira em exatamente 7 dias
  When SDK submete uma transação
  Then um header "X-Cert-Expires-Days: 7" é enviado
    And backend pode enviar novo cert (graceful rotation)
    And transação continua OK

Scenario: Certificado rodado com sucesso
  Given um novo cert enviado pelo backend com SPKI válido
  When SDK valida e armazena
  Then o cert antigo é removido
    And novo cert é usado nas próximas transações
    And SPKI hash é atualizado em local storage
```

---

## 5. Sub-tarefas

- [ ] 5.1: Definir protobuf para DeviceIdentity, TLSHandshakeConfig
- [ ] 5.2: Implementar Secure Enclave (iOS) com CryptoKit + SecureEnclave
- [ ] 5.3: Implementar Android Keystore com KeyPair generator (StrongBox)
- [ ] 5.4: SPKI pinning validation (C++ core)
- [ ] 5.5: TLS 1.3 client implementation (BoringSSL)
- [ ] 5.6: Play Integrity API integration (Android)
- [ ] 5.7: App Attest integration (iOS)
- [ ] 5.8: Certificate rotation logic (graceful)
- [ ] 5.9: Testes de segurança (MITM simulation, cert validation)
- [ ] 5.10: Performance benchmark (handshake time < 500ms)

---

## 6. Riscos e Mitigações

| Risco | Impacto | Mitigação |
|-------|---------|-----------|
| Secure Enclave indisponível (iOS) | Sem armazenamento seguro | Fallback para Keychain (menos seguro) + alertar user |
| Android Keystore comprometido | Chave exportada | StrongBox (hardware-backed) é obrigatório |
| SPKI hash mismatch após rotation | Transações bloqueadas | Backend envia novo SPKI antes de expiração |
| MitM durante handshake | Roubo de dados | Fail-secure: rejeitar cert inválido |

---

## 7. Dependências

- **Bloqueia:** STORY-006 (Topology validation usa mTLS)
- **Depende de:** Svalinn 3.0.0 (cert issuance)
- **Integra com:** STORY-001 (Router define endpoint URL)
- **Integra com:** STORY-003 (Journal persiste cert data)

---

## 8. Referências

- [RFC 5480](https://tools.ietf.org/html/rfc5480) — ECDSA P-256
- [RFC 7250](https://tools.ietf.org/html/rfc7250) — Using Raw Public Keys in TLS
- [OWASP Certificate Pinning](https://owasp.org/www-community/attacks/Pinning_Attack)
- [iOS Secure Enclave Overview](https://support.apple.com/en-us/HT204073)
- [Android KeyStore Documentation](https://developer.android.com/training/articles/keystore)
- [Google Play Integrity API](https://developer.android.com/google/play/integrity)
- [Apple App Attest](https://developer.apple.com/documentation/devicecheck/establishing-your-app-s-integrity)
