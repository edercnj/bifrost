# MIM-000 / STORY-001: EMV Tables (AID Registry & CAPK Management)

**Epic:** MIM-000 — Fundação Mimir
**Status:** Draft
**Priority:** P0 (Blocker)
**Blocked By:** None
**Author:** Bifrost Payments Team

---

## Objetivo

Estabelecer a **camada de dados** do Mimir com schemas PostgreSQL/YugabyteDB para armazenar:
- **AIDs (Application Identifiers)** com parâmetros de kernel (TAC, Floor Limit)
- **CAPKs (Certification Authority Public Keys)** com versionamento e staged rollout
- **Mandates** ingestados de bandeiras com auditoria completa

---

## Contexto

EMV (Europay, Mastercard, Visa) é o padrão global para cartões com chip. O Mimir centraliza a configuração de cada AID por:
1. **RID** (Registered App Provider ID): identifica a organização (ex: A0000000031010 = Visa)
2. **Kernel ID**: qual código implementa EMV (K3=Visa, K2=MC, KC=Elo)
3. **TACs (Terminal Action Codes)**: bitmaps que definem se recusa, força online ou aceita offline
4. **Floor Limit**: valor máximo para transações offline (ex: R$ 500)
5. **CAPK**: chave pública usada para validar certificados de cartão

---

## Especificação

### 1. Schema PostgreSQL/YugabyteDB

#### Tabela: `simulator.emv_aids`

```sql
CREATE TABLE simulator.emv_aids (
    id BIGSERIAL PRIMARY KEY,

    -- EMV Identifiers
    rid VARCHAR(10) NOT NULL,           -- Registered Application Provider ID
    pix VARCHAR(32) NOT NULL,           -- Proprietary Application Identifier Extension
    aid_full VARCHAR(42) NOT NULL,      -- Concatenated RID+PIX (unique index)

    -- Nomenclature
    name VARCHAR(100) NOT NULL,         -- "Visa Credit", "Mastercard Debit", etc
    card_scheme VARCHAR(20) NOT NULL,   -- VISA, MASTERCARD, ELO, AMEX, DISCOVER, UNIONPAY, JCB
    kernel_id VARCHAR(2) NOT NULL,      -- K1, K2, K3, K4, K5, K6, K7, KC (Elo)

    -- Configuration
    version_number BYTEA NOT NULL,      -- 1-byte version indicator
    country_code VARCHAR(3),            -- ISO 3166-1 alpha-3
    contactless BOOLEAN NOT NULL DEFAULT false,
    emv_online BOOLEAN NOT NULL DEFAULT false,

    -- Terminal Action Codes (5 bytes each, hex string)
    floor_limit_cents BIGINT NOT NULL DEFAULT 50000,  -- R$ 500 default
    tac_denial VARCHAR(10) NOT NULL,    -- "00 10 00 00 00" (hex)
    tac_online VARCHAR(10) NOT NULL,    -- "80 00 00 00 00" (hex)
    tac_default VARCHAR(10) NOT NULL,   -- "00 00 00 00 00" (hex)

    -- Extra fields (JSONB for flexibility)
    extra_fields JSONB NOT NULL DEFAULT '{}',  -- Per-scheme custom fields

    -- Metadata
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',  -- ACTIVE, DEPRECATED, TESTING
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    created_by VARCHAR(100) NOT NULL,
    updated_by VARCHAR(100) NOT NULL,
    change_reason TEXT
);

CREATE UNIQUE INDEX uq_emv_aids_full_aid ON simulator.emv_aids (aid_full) WHERE status = 'ACTIVE';
CREATE INDEX idx_emv_aids_scheme ON simulator.emv_aids (card_scheme, status);
CREATE INDEX idx_emv_aids_kernel ON simulator.emv_aids (kernel_id);
```

#### Tabela: `simulator.capk_certificates`

```sql
CREATE TABLE simulator.capk_certificates (
    id BIGSERIAL PRIMARY KEY,

    -- CAPK Identifiers
    rid VARCHAR(10) NOT NULL,
    ca_public_key_index BYTEA NOT NULL,  -- 1 byte (0x00-0xFF)
    capk_id VARCHAR(20) NOT NULL,        -- RID + Index (unique index)

    -- Key Material (HSM References)
    hsm_key_id VARCHAR(100) NOT NULL,    -- Reference in Svalinn HSM (NEVER expose key)
    certificate_pem TEXT NOT NULL,       -- PEM format for validation chain

    -- Lifecycle
    lifecycle_stage VARCHAR(30) NOT NULL DEFAULT 'CANARY',  -- CANARY, VALIDATING, SCALING_25, SCALING_50, GA, DEPRECATED
    staged_rollout_percent INTEGER NOT NULL DEFAULT 0,

    -- Expiry & Versioning
    expiry_date TIMESTAMP WITH TIME ZONE NOT NULL,
    public_key_exponent BYTEA,           -- For RSA validation (optional)
    public_key_modulus BYTEA,            -- For RSA validation (optional)

    -- Audit Trail
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    created_by VARCHAR(100) NOT NULL,
    updated_by VARCHAR(100) NOT NULL,

    -- Staging History
    stage_start_time TIMESTAMP WITH TIME ZONE,
    stage_end_time TIMESTAMP WITH TIME ZONE,

    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE'
);

CREATE UNIQUE INDEX uq_capk_id ON simulator.capk_certificates (rid, ca_public_key_index) WHERE status = 'ACTIVE';
CREATE INDEX idx_capk_expiry ON simulator.capk_certificates (expiry_date);
CREATE INDEX idx_capk_stage ON simulator.capk_certificates (lifecycle_stage);
```

#### Tabela: `simulator.mandate_audit`

```sql
CREATE TABLE simulator.mandate_audit (
    id BIGSERIAL PRIMARY KEY,

    -- Mandate Source
    source VARCHAR(20) NOT NULL,        -- VISA, MASTERCARD, ELO, AMEX
    mandate_id VARCHAR(100) NOT NULL,   -- Unique identifier from scheme
    mandate_type VARCHAR(50) NOT NULL,  -- PARAMETER_UPDATE, BIN_CHANGE, AID_ADDITION, CAPK_UPDATE

    -- Validation
    hmac_sha256 VARCHAR(64) NOT NULL,   -- HMAC signature (hex)
    signing_cert_fingerprint VARCHAR(64) NOT NULL,
    hmac_valid BOOLEAN NOT NULL DEFAULT false,

    -- Application
    effective_date TIMESTAMP WITH TIME ZONE NOT NULL,
    applied_date TIMESTAMP WITH TIME ZONE,
    status VARCHAR(30) NOT NULL DEFAULT 'PENDING',  -- PENDING, VALIDATED, APPLIED, REJECTED, QUARANTINED

    -- Quarantine (if needed)
    quarantine_reason TEXT,
    quarantine_reviewed_by VARCHAR(100),
    quarantine_review_date TIMESTAMP WITH TIME ZONE,

    -- Tracing
    correlation_id VARCHAR(36),
    context_json JSONB NOT NULL DEFAULT '{}',

    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_mandate_status ON simulator.mandate_audit (status, created_at DESC);
CREATE INDEX idx_mandate_source ON simulator.mandate_audit (source, effective_date);
CREATE INDEX idx_mandate_applied ON simulator.mandate_audit (applied_date) WHERE applied_date IS NOT NULL;
```

---

### 2. REST API Endpoints

#### GET /api/v1/mimir/aids
Listar todas as AIDs ativas

**Response (200 OK):**
```json
{
  "data": [
    {
      "id": 1,
      "aid": "A0000000031010",
      "name": "Visa Credit",
      "scheme": "VISA",
      "kernelId": "K3",
      "floorLimit": 50000,
      "tacDenial": "00 10 00 00 00",
      "tacOnline": "80 00 00 00 00",
      "tacDefault": "00 00 00 00 00",
      "status": "ACTIVE",
      "createdAt": "2026-02-01T00:00:00Z"
    }
  ],
  "pagination": {
    "page": 0,
    "limit": 20,
    "total": 150,
    "totalPages": 8
  }
}
```

#### POST /api/v1/mimir/aids
Criar nova AID

**Request:**
```json
{
  "rid": "A0000000031010",
  "pix": "10",
  "name": "Visa Credit",
  "scheme": "VISA",
  "kernelId": "K3",
  "floorLimit": 50000,
  "tacDenial": "00 10 00 00 00",
  "tacOnline": "80 00 00 00 00",
  "tacDefault": "00 00 00 00 00",
  "contactless": true,
  "countryCode": "BRA"
}
```

**Response (201 Created):**
```json
{
  "id": 1,
  "aid": "A0000000031010",
  "status": "ACTIVE"
}
```

#### GET /api/v1/mimir/capks
Listar CAPKs com informação de staged rollout

**Response (200 OK):**
```json
{
  "data": [
    {
      "id": 1,
      "rid": "A0000000031010",
      "caPublicKeyIndex": "01",
      "lifecycleStage": "GA",
      "stagedRolloutPercent": 100,
      "expiryDate": "2027-02-17T00:00:00Z",
      "status": "ACTIVE",
      "hsmKeyId": "svalinn://key-visa-capk-01-2026",
      "createdAt": "2025-11-01T00:00:00Z"
    }
  ]
}
```

#### PUT /api/v1/mimir/capks/{id}/rollout
Iniciar staged rollout de nova CAPK

**Request:**
```json
{
  "action": "start",
  "reason": "Q1 2026 CAPK rotation - Visa mandate",
  "targetStage": "CANARY",
  "canaryPercent": 1
}
```

**Response (200 OK):**
```json
{
  "id": 2,
  "lifecycleStage": "CANARY",
  "stagedRolloutPercent": 1,
  "stageStartTime": "2026-02-17T10:00:00Z",
  "expectedStageEndTime": "2026-02-18T10:00:00Z"
}
```

---

### 3. gRPC Protobuf Endpoints

#### EmvService

```protobuf
service EmvService {
    rpc GetAidByFull(GetAidRequest) returns (EmvAidResponse);
    rpc ListAids(ListAidsRequest) returns (ListAidsResponse);
    rpc CreateAid(CreateAidRequest) returns (EmvAidResponse);
    rpc UpdateAid(UpdateAidRequest) returns (EmvAidResponse);

    rpc GetCapk(GetCapkRequest) returns (CapkCertificateResponse);
    rpc ListCapks(ListCapksRequest) returns (ListCapksResponse);
    rpc UploadNewCapk(UploadCapkRequest) returns (CapkCertificateResponse);
    rpc StartCapkRollout(StartRolloutRequest) returns (RolloutStatusResponse);
    rpc GetRolloutStatus(RolloutStatusRequest) returns (RolloutStatusResponse);
}
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: EMV Tables Schema & API

  Scenario: Criar e consultar AID
    Given sistema iniciado com schema vazio
    When envio POST /api/v1/mimir/aids com Visa Credit
    Then resposta é 201 Created
    And banco contém registro com aid_full = "A000000003101010"

    When envio GET /api/v1/mimir/aids/1
    Then resposta é 200 OK
    And resposta.name = "Visa Credit"
    And resposta.tacOnline = "80 00 00 00 00"

  Scenario: Duplicate AID é rejeitado
    Given AID "A0000000031010" já existe e ativa
    When envio POST /api/v1/mimir/aids com mesmo RID+PIX
    Then resposta é 409 Conflict
    And mensagem = "AID already exists for active scheme"

  Scenario: CAPK staged rollout opera corretamente
    Given new CAPK upload em HSM (canary=1%)
    When envio PUT /api/v1/mimir/capks/2/rollout com action=start
    Then resposta é 200 OK
    And capk.lifecycle_stage = "CANARY"
    And capk.staged_rollout_percent = 1

    When 24h passou sem erros > 0.1%
    And envio PUT /api/v1/mimir/capks/2/rollout com action=advance_to_10
    Then staged_rollout_percent = 10
    And lifecycle_stage = "VALIDATING"

  Scenario: Mandate audit trail registra todas mudanças
    Given mandate ingestado com HMAC válido
    When mandate é aplicado a AID
    Then simulator.mandate_audit contém:
    | status | APPLIED |
    | hmac_valid | true |
    | applied_date | IS NOT NULL |
    | source | VISA |

    And logs contêm auditoria com correlation_id
```

---

## Sub-tarefas

- [ ] **TASK-001:** Design Flyway migrations (V1__emv_tables.sql)
- [ ] **TASK-002:** Implementar classes JPA/Panache (EmvAidEntity, CapkEntity, MandateAuditEntity)
- [ ] **TASK-003:** Implementar REST endpoints (/api/v1/mimir/aids, /api/v1/mimir/capks)
- [ ] **TASK-004:** Implementar gRPC service (EmvService.proto + Java impl)
- [ ] **TASK-005:** Validação de TACs (formato de bitmaps)
- [ ] **TASK-006:** Auditoria automática (created_by, updated_by, change_reason)
- [ ] **TASK-007:** Índices de performance e testes de EXPLAIN ANALYZE
- [ ] **TASK-008:** Testes de integração com PostgreSQL (Testcontainers)
- [ ] **TASK-009:** Documentação OpenAPI/Swagger
- [ ] **TASK-010:** Smoke tests (STORY-001)

---

## Métricas & Observabilidade

### Métricas

| Métrica | Tipo | Descrição |
|---------|------|-----------|
| `mimir.emv_aids.total` | Counter | Total de AIDs cadastradas |
| `mimir.capk.rollout.duration` | Histogram | Tempo de cada stage de rollout |
| `mimir.mandate.audit.total` | Counter | Total de mandates ingestados |
| `mimir.mandate.validation.failures` | Counter | Mandates rejeitados (HMAC inválido, etc) |

### Logs

```json
{
  "timestamp": "2026-02-17T10:15:30.123Z",
  "level": "INFO",
  "message": "AID created successfully",
  "aid": "A0000000031010",
  "scheme": "VISA",
  "created_by": "payment.engineer@bifrost.io",
  "audit_id": 12345
}
```

---

## Referências

- EMV Books 1-4 (Payment Card Industry)
- Visa Manual — Terminal Action Codes (TAC) Specification
- Mastercard Specifications — CAPKs & Key Management
- [MIM-000 Epic](./MIM-000.md)
