# SVA-000 / STORY-001: Trust Broker Core (Vault PKI + Unseal Ceremony)

**Epic:** SVA-000 — Fundação Svalinn
**Status:** Draft
**Bloqueada Por:** — (Iniciadora)
**Prioridade:** CRÍTICA
**Autor:** Bifrost Architect
**Data:** 2026-02-16

## Objetivo

Implementar o núcleo criptográfico do Svalinn: integração com HashiCorp Vault 1.15+ para PKI, implementação de Unseal Ceremony com Shamir's Secret Sharing (3-de-5), e gerenciamento do ciclo de vida de certificados (Root CA offline, Intermediate CA online, Device/Workload certificates com TTL dinâmica).

## Contexto

O Svalinn precisa ser o "guardião" das identidades criptográficas da plataforma Bifrost. Diferente de uma simples Certificate Authority, ele implementa:

1. **Offline Root CA**: Chave privada da raiz nunca toca a rede, vive em cofre físico
2. **Online Intermediate CA**: Assinada pela Root, vive no Vault, emite certificados de curta vida
3. **Multi-nível de Certificados**:
   - Root (20 anos, offline, air-gapped)
   - Intermediate (1 ano, online, rotacionável)
   - Device/Workload (72h-24h, rotação automática em 33% do TTL)
4. **Unseal Ceremony**: Vault inicia **selado**. Requer 3-de-5 operadores para desbloquear
5. **Política de Revogação**: Qualquer certificado pode ser revogado em < 60s via CRL

Esta story especifica o **Core Trust Broker**, que é foundational para todas as outras stories do Svalinn.

## Especificação

### 1. Componentes Envolvidos

| Componente | Papel | Stack |
|:---|:---|:---|
| **Vault PKI Engine** | Armazena Root CA, emite Intermediate CA | HashiCorp Vault 1.15+ (Transit Secrets Engine + PKI Secrets Engine) |
| **Unseal Ceremony** | Desbloqueio manual com 3 operadores | Shamir's Secret Sharing, Keycloak MFA |
| **Svalinn Core Service** | Interface Java para Vault | Java 21, Quarkus 3.17, async/reactive |
| **Audit Log** | Registra todas as operações de segurança | immuDB 1.5.0 (append-only, immutable) |
| **Configuration Store** | Metadata de certificados, revogações | YugabyteDB 2.20.2 (multi-region) |
| **Initialization Ceremony** | Setup de Root CA, geração de shares | Manual, operador-executado, air-gapped |

### 2. State Machine de Ciclo de Vida de Certificado

```
┌─────────────────────────────────────────────────────────────────┐
│                   CERTIFICATE LIFECYCLE STATE MACHINE            │
└─────────────────────────────────────────────────────────────────┘

[START: CSR Received]
        │
        ▼
┌─────────────────────┐
│  VALIDATE_REQUEST   │  ← Valida CSR signature, format, fields
│                     │
└──────┬──────────────┘
       │ OK
       ▼
┌─────────────────────┐
│  CHECK_ACTIVATION   │  ← Valida Activation Code se Device
│                     │
└──────┬──────────────┘
       │ OK
       ▼
┌─────────────────────┐
│  AUTHORIZE_IDENTITY │  ← OPA policy engine, verifica permissões
│                     │
└──────┬──────────────┘
       │ OK
       ▼
┌─────────────────────┐
│  SIGN_CERTIFICATE   │  ← Vault PKI assina CSR com Intermediate CA
│                     │
└──────┬──────────────┘
       │ Cert created
       ▼
┌─────────────────────┐
│  STORE_METADATA     │  ← YugabyteDB: certificado info, TTL, ownership
│  AUDIT_LOG          │  ← immuDB: evento de emissão (imutável)
│                     │
└──────┬──────────────┘
       │ Stored
       ▼
┌─────────────────────┐
│  ACTIVE             │  ← Certificado vigente, pode ser usado
│                     │   Sidecar monitora TTL, inicia rotação em 33%
└──────┬──────────────┘
       │
       │ [Rotação iniciada em 33% do TTL]
       │
       ▼
┌─────────────────────┐
│  RENEWING           │  ← Nova CSR enviada, processo iterado
│                     │
└──────┬──────────────┘
       │ Novo certificado emitido
       │ Antigo mantido em ACTIVE
       │ Transição gradual
       ▼
┌─────────────────────┐
│  EXPIRED            │  ← TTL atingiu zero, certif invalido
│                     │   Sidecar deve ter rotacionado antes
└──────┬──────────────┘
       │
       ▼
┌─────────────────────┐
│  REVOKED (optional) │  ← Operador revogou antes de expirar
│                     │   Entra em CRL, rejeitado em TLS
└──────┬──────────────┘
       │
       └─────────────→ [DELETE: Registro arquivado após retenção legal]

Transitions:
- VALIDATE_REQUEST → AUTHORIZE_IDENTITY: ✅ Validação OK
- VALIDATE_REQUEST → [REJECT]: ❌ Validação falhou (audit log)
- AUTHORIZE_IDENTITY → [DENY]: ❌ OPA policy bloqueou (audit log)
- SIGN_CERTIFICATE → [ERROR]: ❌ Vault erro (audit log, retry strategy)
- ACTIVE → RENEWING: Automático em 33% do TTL (Sidecar trigger)
- ACTIVE → REVOKED: Operador revoga (manual via API, audit log)
- ACTIVE → EXPIRED: Automático em TTL atingido
```

### 3. Data Contracts

#### 3.1 CSR (Certificate Signing Request) — Inbound gRPC

```protobuf
syntax = "proto3";

package bifrost.svalinn.v1;

message CertificateSigningRequest {
  // CSR em formato PEM ou DER
  string csr_pem = 1;

  // Tipo de identidade requerida
  WorkloadType workload_type = 2;

  // Identificador de workload (ex: merchant ID, device ID)
  string workload_id = 3;

  // Opcional: código de ativação (Device only)
  string activation_code = 4;

  // Opcional: identificador de célula regional
  string cell_id = 5;

  // TTL desejado em segundos (recomendação, Svalinn impõe máximo)
  int32 ttl_seconds = 6;

  // Correlação para trace/audit
  string correlation_id = 7;
}

enum WorkloadType {
  WORKLOAD_TYPE_UNSPECIFIED = 0;
  DEVICE = 1;          // Muninn SDK (Merchant PoS/App)
  SIDECAR = 2;         // Yggdrasil Sidecar
  SERVICE = 3;         // Microserviço interno (Huginn, Vanir, etc)
  VALIDATOR = 4;       // PoA validator (assina blocos)
}

message IssuedCertificate {
  // Certificado assinado em PEM
  string certificate_pem = 1;

  // Cadeia de certificados (Intermediate + Root) para validação client-side
  repeated string ca_chain_pem = 2;

  // Metadados do certificado emitido
  CertificateMetadata metadata = 3;

  // Próximo momento de rotação recomendado (Unix timestamp)
  int64 rotation_at_timestamp = 4;

  // Servidor para rotação (gRPC endpoint)
  string renewal_endpoint = 5;
}

message CertificateMetadata {
  // Identificador único do certificado (SHA-256 thumbprint)
  string certificate_id = 1;

  // SPIFFE ID embedded no certificado
  string spiffe_id = 2;

  // Timestamp de emissão
  int64 issued_at_timestamp = 3;

  // Timestamp de expiração
  int64 expires_at_timestamp = 4;

  // Algoritmo criptográfico (ECDSA-P256, ECDSA-P384, RSA-2048, etc)
  string public_key_algorithm = 5;

  // Serial number do certificado
  string serial_number = 6;
}
```

#### 3.2 Vault PKI Configuration — Interno

```yaml
# Configuração Vault PKI Engine (não é gRPC, mas contrato interno)

root_ca:
  common_name: "Bifrost Root CA"
  organization: "Bifrost Inc."
  country: "BR"
  state: "SP"
  locality: "São Paulo"
  key_type: "ec"
  key_bits: 384           # ECDSA P-384
  max_path_length: 1      # Permite 1 nível intermediário
  ttl: "175200h"          # 20 anos
  exported: false         # Nunca exportada, sempre offline

intermediate_ca:
  common_name: "Bifrost Intermediate CA v1"
  organization: "Bifrost Inc."
  key_type: "ec"
  key_bits: 384           # ECDSA P-384
  max_path_length: 0      # Não emite Sub-CAs (end-of-chain)
  ttl: "8760h"            # 1 ano
  exported: false         # Mantida no Vault
  signing_source: root_ca # Assinada pela Root

role_device:
  # Configuração para certificados de Device (Muninn)
  allowed_domains: ["bifrost.io"]
  allow_subdomains: true
  max_ttl: "72h"          # Device TTL máximo 72 horas
  require_cn: false
  allowed_uri_sans: ["spiffe://bifrost.io/merchant/*"]
  client_flag: true       # Permite uso como certificado cliente
  server_flag: false      # Não permite uso como servidor

role_service:
  # Configuração para certificados de Serviços (Workload)
  allowed_domains: ["bifrost.io"]
  allow_subdomains: true
  max_ttl: "24h"          # Service TTL máximo 24 horas
  allowed_uri_sans: ["spiffe://bifrost.io/stamp/*", "spiffe://bifrost.io/service/*"]
  client_flag: true
  server_flag: true       # Serviços podem agir como servidor mTLS

role_validator:
  # Configuração para Validators (PoA signers)
  allowed_domains: ["bifrost.io"]
  max_ttl: "168h"         # 7 dias
  allowed_uri_sans: ["spiffe://bifrost.io/validator/*"]
  client_flag: true
  server_flag: false

unseal_ceremony:
  shares_total: 5         # Total de shares gerados
  shares_required: 3      # Mínimo necessário para desbloquear
  share_storage: "manual" # Shares distribuídas fisicamente
  recovery_key_share: false # Sem backup automático
```

#### 3.3 Audit Log Schema (immuDB)

```sql
-- Svalinn Audit Log (immuDB — append-only, immutable)
CREATE TABLE svalinn.audit_log (
    id BIGSERIAL PRIMARY KEY,
    event_id VARCHAR(36) NOT NULL UNIQUE,       -- UUID para idempotência
    event_timestamp TIMESTAMP WITH TIME ZONE NOT NULL,
    event_type VARCHAR(50) NOT NULL,            -- ISSUED, ROTATED, REVOKED, UNSEALED, etc

    -- Identidade do actor
    actor_type VARCHAR(20),                     -- OPERATOR, SERVICE, SYSTEM
    actor_id VARCHAR(255),                      -- Usuário Keycloak, Service Account ID

    -- Contexto da ação
    certificate_id VARCHAR(64),                 -- SHA-256 thumbprint
    workload_id VARCHAR(255),                   -- Merchant ID, Device ID, Service name
    workload_type VARCHAR(50),                  -- DEVICE, SERVICE, SIDECAR, VALIDATOR
    spiffe_id VARCHAR(512),                     -- SPIFFE ID do certificado

    -- Resultado
    status VARCHAR(20),                         -- SUCCESS, FAILURE, DENIED
    error_message TEXT,                         -- Se FAILURE

    -- Correlação
    correlation_id VARCHAR(36),                 -- Para rastrear request até fim
    trace_id VARCHAR(32),                       -- OpenTelemetry trace ID

    -- Dados adicionais
    details JSONB,                              -- Campos adicionais: {ttl, algorithm, public_key_fingerprint, ...}

    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),

    INDEX idx_audit_log_event_type (event_type),
    INDEX idx_audit_log_timestamp (event_timestamp),
    INDEX idx_audit_log_certificate_id (certificate_id),
    INDEX idx_audit_log_workload_id (workload_id)
);

-- Imutabilidade garantida por immuDB, não permite UPDATE/DELETE
```

### 4. Diagrama de Sequência: Emissão de Certificado (Happy Path)

```mermaid
sequenceDiagram
    participant Device as Device (Muninn)
    participant SvalinnAPI as Svalinn API<br/>(gRPC)
    participant Keycloak as Keycloak<br/>(MFA)
    participant Vault as Vault<br/>(PKI Engine)
    participant immuDB as immuDB<br/>(Audit)
    participant YugaDB as YugabyteDB<br/>(Metadata)

    Device->>SvalinnAPI: CertificateSigningRequest{CSR, activation_code, device_id}
    SvalinnAPI->>SvalinnAPI: Validate CSR format & signature
    SvalinnAPI->>Keycloak: Validate Activation Code
    Keycloak-->>SvalinnAPI: ✅ Code valid, Merchant active
    SvalinnAPI->>SvalinnAPI: OPA Policy Engine: Authorize DEVICE workload
    SvalinnAPI->>Vault: POST /pki/sign/device {csr, ttl=72h}
    Vault->>Vault: Extract public key from CSR
    Vault->>Vault: Generate certificate with SPIFFE ID
    Vault->>Vault: Sign with Intermediate CA
    Vault-->>SvalinnAPI: Issued Certificate {cert_pem, ca_chain_pem, serial}
    SvalinnAPI->>immuDB: Append audit log entry {ISSUED, device_id, cert_id, SUCCESS}
    immuDB-->>SvalinnAPI: ✅ Logged (immutable)
    SvalinnAPI->>YugaDB: INSERT certificate_metadata {cert_id, workload_id, expires_at}
    YugaDB-->>SvalinnAPI: ✅ Inserted
    SvalinnAPI-->>Device: IssuedCertificate {cert_pem, ca_chain, rotation_at_timestamp}
    Device->>Device: Armazena certificado em Secure Enclave
```

### 5. Diagrama de Sequência: Unseal Ceremony

```mermaid
sequenceDiagram
    participant Op1 as Operator 1<br/>(Share 1)
    participant Op2 as Operator 2<br/>(Share 2)
    participant Op3 as Operator 3<br/>(Share 3)
    participant Keycloak as Keycloak<br/>(MFA)
    participant Vault as Vault<br/>(Sealed)
    participant immuDB as immuDB<br/>(Audit)

    Note over Op1,Op3: Vault is SEALED, keys unavailable

    Op1->>Keycloak: Login + MFA (código 6-dígitos)
    Keycloak-->>Op1: ✅ Authenticated
    Op1->>Vault: POST /sys/unseal {key=share1, nonce=unseal_nonce}
    Vault->>Vault: Store share 1 in memory (ephemeral)
    Vault-->>Op1: 200 OK, Progress: 1/3 shares

    Op2->>Keycloak: Login + MFA
    Keycloak-->>Op2: ✅ Authenticated
    Op2->>Vault: POST /sys/unseal {key=share2, nonce=unseal_nonce}
    Vault->>Vault: Store share 2 in memory
    Vault-->>Op2: 200 OK, Progress: 2/3 shares

    Op3->>Keycloak: Login + MFA
    Keycloak-->>Op3: ✅ Authenticated
    Op3->>Vault: POST /sys/unseal {key=share3, nonce=unseal_nonce}
    Vault->>Vault: 3 shares in memory, threshold reached
    Vault->>Vault: Reconstruct master key via Shamir algorithm
    Vault->>Vault: Decrypt encryption barrier, load secrets
    Vault->>Vault: State = UNSEALED
    Vault-->>Op3: 200 OK, Vault is UNSEALED
    Op3->>immuDB: Append audit log {event=UNSEALED, actors=[Op1,Op2,Op3], timestamp}
    immuDB-->>Op3: ✅ Logged (immutable)

    Note over Vault: Vault can now serve signing requests
    Note over Vault: Shares remain in memory (auto-clear after timeout)
```

### 6. State Machine: Unseal Status

```
┌─────────────────┐
│    SEALED       │  ← Initial state after Vault startup
│ (No Operations) │   Nenhuma operação de PKI funciona
└────────┬────────┘
         │ Operador 1 fornece share 1
         │ immuDB logs: UNSEAL_ATTEMPT {progress: 1/3}
         ▼
┌─────────────────┐
│  UNSEALING (1/3)│  ← Threshold 3, aguardando más 2 shares
└────────┬────────┘
         │ Operador 2 fornece share 2
         │ immuDB logs: UNSEAL_ATTEMPT {progress: 2/3}
         ▼
┌─────────────────┐
│  UNSEALING (2/3)│  ← Aguardando o último share
└────────┬────────┘
         │ Operador 3 fornece share 3
         │ Shamir reconstruction successful
         │ immuDB logs: UNSEALED {actors: [Op1,Op2,Op3], timestamp}
         ▼
┌─────────────────┐
│   UNSEALED      │  ← PKI engine ativo, pode emitir certificados
│  (Operational)  │   Certificados serão assinados com Intermediate CA
└────────┬────────┘
         │ [No manual action]
         │ [Shares zeradas da memória após 4h ou timeout]
         ▼
┌─────────────────┐
│    RE-SEALED    │  ← Shares limpas, precisa Unseal novamente
│ (No Operations) │
└─────────────────┘

Safeguards:
- Vault jamais aceita mesma share 2x (idempotência)
- Nonce único por cerimônia unseal (impede replay)
- Shares descartadas após 4 horas inatividade
- Audit log imutável rastreia cada tentativa
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Svalinn Trust Broker Core
  Specification of core PKI functionality, Vault integration, and Unseal Ceremony

  Scenario: Vault startup with sealed state
    Given Vault 1.15+ is deployed
    And PKI Engine is configured with Root CA (offline)
    And Intermediate CA role is defined
    When Vault starts
    Then Vault status is "Sealed"
    And SignCertificate API returns 503 (Service Unavailable)
    And audit log is accessible (immuDB)

  Scenario: Unseal ceremony with 3-of-5 shares
    Given Vault is sealed
    And 5 Shamir shares are distributed to 5 operators
    And Keycloak MFA is configured
    When Operator 1 provides share 1 via Keycloak MFA
    Then Vault progress shows 1/3 shares
    And audit log records "UNSEAL_ATTEMPT {progress: 1/3}"

    When Operator 2 provides share 2 via Keycloak MFA
    Then Vault progress shows 2/3 shares
    And audit log records "UNSEAL_ATTEMPT {progress: 2/3}"

    When Operator 3 provides share 3 via Keycloak MFA
    Then Vault status changes to "Unsealed"
    And SignCertificate API returns 200
    And audit log records "UNSEALED {actors: [Op1,Op2,Op3]}"

  Scenario: Device certificate issuance
    Given Vault is unsealed
    And Device sends CSR with valid Activation Code
    When Svalinn validates CSR format
    Then CSR signature is verified (CSR.Subject.PublicKey)
    And Svalinn validates Activation Code against Keycloak
    Then Merchant status is ACTIVE in Vanir
    And OPA policy permits DEVICE workload
    Then Svalinn calls Vault PKI Sign API
    Then Vault returns signed certificate with:
      - SPIFFE ID: spiffe://bifrost.io/merchant/{merchant_id}/device/{device_id}
      - TTL: min(requested_ttl, 72h)
      - Algorithm: ECDSA-P256
      - Valid for mTLS client auth
    And Svalinn stores metadata in YugabyteDB
    And immuDB logs ISSUED event (immutable)
    And Device receives IssuedCertificate response

  Scenario: Certificate rotation window
    Given Device has valid certificate expiring in 72h
    When certificate reaches 33% TTL remaining (48h elapsed)
    Then rotation window opens
    And Sidecar (or Device) should initiate renewal
    And Device sends new CSR with same public key
    When Svalinn validates new CSR
    And OPA policy permits ROTATE for same Device
    Then Vault issues new certificate
    And old certificate remains ACTIVE (grace period)
    And audit log records ROTATED event

  Scenario: Certificate revocation
    Given Certificate is active and in use
    When Operator revokes via Svalinn API: RevokeIdentity {cert_id}
    Then Svalinn validates operator permission (Keycloak role: CERT_ADMIN)
    And calls Vault revoke endpoint
    And Vault adds certificate to CRL
    And YugabyteDB marks certificate status = REVOKED
    And immuDB logs REVOKED event with operator ID
    Then CRL Distributor picks up revocation
    And publishes updated CRL to MinIO in < 60 seconds
    And on next mTLS handshake, peer checks CRL
    And handshake fails (certificate in revocation list)

  Scenario: Unseal ceremony with insufficient shares
    Given Vault is sealed
    And only 2 operators provide shares (threshold is 3)
    When Operator 1 provides share 1
    Then Vault progress shows 1/3 shares
    When Operator 2 provides share 2
    Then Vault progress shows 2/3 shares
    And audit log records "UNSEAL_ATTEMPT {progress: 2/3}"
    And Vault remains SEALED (insufficient shares)
    And SignCertificate API returns 503

    When timeout expires (3600 seconds)
    Then shares are cleared from memory
    And next Unseal attempt requires new shares from beginning

  Scenario: Audit log immutability
    Given Svalinn has issued, rotated, revoked certificates
    When attempting to modify any audit log entry in immuDB
    Then operation fails with "Immutable database" error
    And audit log entries are cryptographically verified (Merkle chain)

  Scenario: Intermediate CA rotation planning
    Given Intermediate CA is valid until 2027-02-16
    When monitoring detects 50% TTL remaining (6 months)
    Then alert is generated: "Plan Intermediate CA rotation"
    And rotation procedure requires:
      1. New intermediate CSR generated and signed by Root CA
      2. Existing intermediate marked EXPIRING
      3. New intermediate becomes PRIMARY
      4. Svalinn switches signing to new intermediate
      5. Old intermediate kept for chain validation (grace period)

```

## Sub-tarefas de Documentação

- [ ] Quarkus + Vault SDK integration guide
  - [ ] Vault HTTP client com connection pooling
  - [ ] Retry strategy para transient failures
  - [ ] Circuit breaker para Vault unavailable

- [ ] CSR validation specification
  - [ ] PKIX RFC 5280 compliance
  - [ ] SPIFFE ID format validation (RFC 6125)
  - [ ] Public key algorithm allowlist (ECDSA-P256, ECDSA-P384)

- [ ] Unseal ceremony operational runbook
  - [ ] Physical share distribution procedure
  - [ ] Keycloak MFA integration (TOTP, SMS, push)
  - [ ] Incident response if 2+ operators unavailable
  - [ ] Key rotation scheduling (annual)

- [ ] Vault configuration as code (HCL)
  - [ ] Terraform modules para PKI setup
  - [ ] Policy engine para Vault RBAC
  - [ ] Backup/restore strategy (encrypted, air-gapped)

- [ ] Monitoring & alerting
  - [ ] Prometheus metrics: certificates_issued, certificates_revoked, unseal_attempts
  - [ ] OpenTelemetry spans para cada operação
  - [ ] Alerts: Intermediate CA expiration, Unseal failure rate, Vault unhealthy

## Referências

- [HashiCorp Vault PKI Secrets Engine](https://www.vaultproject.io/docs/secrets/pki)
- [RFC 5280 — Internet X.509 Public Key Infrastructure](https://tools.ietf.org/html/rfc5280)
- [SPIFFE/SPIRE — Workload Identity](https://spiffe.io/)
- [Shamir's Secret Sharing — Wikipedia](https://en.wikipedia.org/wiki/Shamir's_secret_sharing)
- [immuDB — Authenticated Ledger](https://immudb.io/)
- [Svalinn ARCHITECTURE-OVERVIEW.md § 3 (Componentes e Tecnologias)](../ARCHITECTURE-OVERVIEW.md)

---

**Próxima Story:** STORY-002 (API gRPC de Certificados)
