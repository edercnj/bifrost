---
id: SPEC-030
title: "Svalinn — Componentes Internos de PKI (Issuer, CRL, Políticas)"
phase: 3
services: [svalinn]
depends_on: [SPEC-001, SPEC-002, SPEC-003, SPEC-004]
status: ready
sources:
  - v1/Svalinn/docs/ARCHITECTURE-OVERVIEW.md
  - v1/Svalinn/docs/components/svalinn-core.md
  - v1/Svalinn/docs/components/svalinn-api.md
  - v1/Svalinn/docs/components/svalinn-issuer.md
  - v1/Svalinn/docs/components/svalinn-crl-distributor.md
  - v1/Svalinn/docs/components/svalinn-controller.md
  - v1/Svalinn/docs/components/svalinn-opa.md
v2_refs:
  - v2/services/svalinn.md
  - v2/svalinn-gap-analysis.md
  - v2/flows/fluxos-cross-service.md
---

# SPEC-030 — Svalinn — Componentes Internos de PKI (Issuer, CRL, Políticas)

## 1. Objetivo

Especificar a arquitetura interna do Svalinn como autoridade certificadora (CA) da plataforma: o **Issuer** (emissão de certificados via Vault PKI, padrão Registration Authority), o **CRL Distributor** (distribuição de revogação com CRL Base + Delta e OCSP) e o **Policy Engine** (políticas de emissão que validam regras de negócio antes de assinar). Cobre também o fluxo de ativação de dispositivo (CSR + ActivationCode, conforme fluxo 11.2 do [SAD v2](../../v2/flows/fluxos-cross-service.md)), os eventos de segurança no Kafka Global e o modelo de dados de certificados com trilha de auditoria.

## 2. Valor de Negócio

- **Problema:** o [documento v2 do Svalinn](../../v2/services/svalinn.md) declara as responsabilidades da PKI, mas não especifica a decomposição interna nem os contratos implementáveis. Sem esta spec, os GAPs P0 do [gap analysis](../../v2/svalinn-gap-analysis.md) (janela de revogação de até 1h, chave pública estática no SDK) permanecem abertos — inaceitável para uma fintech Zero Trust.
- **Beneficiários:** time de segurança (revogação < 60s), desenvolvedores dos serviços consumidores (contratos REST estáveis), merchants (ativação de dispositivo sem fricção), auditores (trilha PCI-DSS/Bacen).
- **Métrica de sucesso:** emissão de certificado P99 < 500ms; propagação de revogação emergencial < 60s; 100% das operações de PKI com registro em `svalinn_audit_log`.

## 3. Escopo

- **Svalinn Core (Issuer/RA):** validação de CSR (prova de posse), Policy Engine de emissão, delegação de assinatura ao Vault PKI, imposição de TTL por política (datas do CSR são ignoradas).
- **Fluxo de ativação de dispositivo:** CSR + ActivationCode assinado pelo Vanir (Ed25519), reserva atômica de nonce, consulta de status do Merchant, emissão do certificado ECDSA P-256.
- **CRL Distributor:** geração de CRL Base (24h) + CRL Delta (5 min), publicação em Object Storage, OCSP Responder (RFC 6960) e Emergency Revocation Push via Kafka (GAP-02, P0).
- **Trust Anchor Discovery:** endpoint `GET /api/v1/trust-anchors` com chaves indexadas por `kid` e overlap de 90 dias na rotação (GAP-01, P0).
- **Svalinn Issuer (regional):** ponte cert-manager → Svalinn Core para workload identity (SPIFFE ID) nos Stamps.
- **Eventos Kafka Global** (`bifrost.security.*`) com fallback em `kafka_fallback` e Bulk Revocation por consumo de `MerchantSuspended`.
- **Modelo de dados:** `certificates`, `svalinn_audit_log`, `activation_codes_used`, `kafka_fallback` em PostgreSQL 16 (Global).

## 4. Fora de Escopo

- Assinatura de mapas de topologia e routing rules (ARL, Rule Policy Engine de artefatos) — spec futura de artefatos assinados.
- Rotação de Root CA e cerimônias break-glass do Vault (runbooks operacionais em spec futura de operação de PKI).
- Migração pós-quântica (ML-DSA-65) — roadmap 2027+ (GAP-08).
- Autenticação humana (Keycloak) — o Keycloak permanece fora do path de onboarding de devices (GAP-14) e é tratado na [SPEC-034](SPEC-034-bff-portal-operacional.md).
- Emissão de Validator IDs para Stamps — acoplada ao provisionamento na [SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-001 | Fundação do monorepo/CI para o serviço Quarkus. |
| Spec | SPEC-002 | Golden template de serviço (observabilidade, health checks, padrões REST). |
| Spec | SPEC-003 | Infraestrutura base (Kafka Global KRaft, PostgreSQL Global). |
| Spec | SPEC-004 | Baseline de segurança e modelo de ameaças (mTLS, Vault). |
| Serviço/Infra v2 | HashiCorp Vault v1.15+ | Engine PKI (CA Intermediária online, Root offline). |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Assinatura Ed25519 do ActivationCode e status do Merchant. |
| Serviço/Infra v2 | Kafka Global (KRaft) | Eventos `bifrost.security.*` e consumo de `bifrost.masterdata.changes`. |

## 6. Arquitetura e Design

Decomposição herdada do v1 (`svalinn-core`, `svalinn-api`, `svalinn-crl-distributor`, `svalinn-issuer`) e adaptada: interface unificada **REST/JSON** (sem gRPC), eventos via **Kafka Global** (sem RabbitMQ), artefatos públicos em Object Storage S3-compatible provisionado via Crossplane (sem MinIO autogerido como premissa de stack).

```mermaid
graph TB
    subgraph MGMT ["Stamp-MGMT (Control Plane)"]
        API["Svalinn API (REST)"]
        Policy["Policy Engine<br/>(políticas de emissão)"]
        Core["Svalinn Core (RA)"]
        CRLD["CRL Distributor<br/>(worker @Scheduled)"]
        OCSP["OCSP Responder"]
        Vault["HashiCorp Vault<br/>(Intermediate CA)"]
        PG[("PostgreSQL Global<br/>certificates + audit")]
        Kafka["Kafka Global (KRaft)"]
        OS[("Object Storage<br/>CRLs / Trust Anchors")]
    end
    subgraph Stamp ["Stamp Regional"]
        Issuer["Svalinn Issuer<br/>(cert-manager ExternalIssuer)"]
        Ingress["Ingress (mTLS)<br/>CRL cache + blocklist"]
    end

    API --> Policy --> Core --> Vault
    Core --> PG
    Core --> Kafka
    CRLD --> Vault
    CRLD --> OS
    OCSP --> Vault
    Issuer -->|"REST/mTLS"| API
    Kafka -->|"EmergencyCertRevoked"| Ingress
    OS -->|"pull CRL Base+Delta"| Ingress
```

**Decisões de design:**

1. **RA Pattern:** o Core nunca detém chave privada de CA. Valida (PoP do CSR, políticas) e delega a assinatura ao Vault. Stamps Regionais não possuem chaves de CA — dependem do `Svalinn Issuer` via mTLS.
2. **Policy Engine de emissão** (evolução do `svalinn-opa` v1, sem sidecar gRPC): motor embarcado no Core que avalia, antes de assinar: status do Merchant (`ACTIVE` no Vanir), limite de devices por merchant (default 5, configurável), perfil de risco (auto-aprovação vs. fila manual) e role solicitada (`MERCHANT`, `WORKLOAD`, `VALIDATOR`). Deny by default; rejeições auditadas.
3. **Validação descentralizada:** ingress controllers validam certificados com CRL cacheada + blocklist local alimentada por Kafka. Nenhuma chamada síncrona ao Svalinn no path transacional.
4. **Revogação em três camadas** (requisito GAP-02/P0): CRL Base (24h) → CRL Delta (5 min) → Emergency Push via Kafka (< 60s).
5. **Rotação de chaves com `kid`** (requisito GAP-01/P0): todo artefato/certificado referencia `alg` + `kid`; Trust Anchor Discovery permite ao SDK atualizar o trust store sem release; overlap mínimo de 90 dias entre chaves.
6. **TTL imposto por política** (datas do CSR ignoradas):

| Role | Algoritmo | TTL imposto | Renovação (janela) | SPIFFE ID / Subject |
| :-- | :-- | :-- | :-- | :-- |
| `MERCHANT` (device) | ECDSA P-256 | 90 dias (`7776000s`) | A partir de 75% do TTL (dia 67) | `spiffe://bifrost.io/merchant/{id}/device/{device_id}` |
| `WORKLOAD` | ECDSA P-256 | 24h (`86400s`) | A partir de 50% do TTL (cert-manager) | `spiffe://bifrost.io/cell/{cell_id}/service/{service}` |
| `VALIDATOR` | ECDSA P-384 | 30 dias (`2592000s`) | A partir de 75% do TTL | `spiffe://bifrost.io/stamp/{stamp_id}/validator` |

### Fluxo de ativação de dispositivo (fluxo 11.2, passo 5)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as Muninn SDK
    participant API as Svalinn API
    participant PE as Policy Engine
    participant Vanir as Vanir
    participant Vault as Vault PKI
    participant K as Kafka Global

    SDK->>SDK: GenerateKeyPair (Secure Enclave) + CSR
    SDK->>API: POST /api/v1/certificates/sign (CSR + ActivationCode)
    API->>API: Verifica assinatura Ed25519 do código (chave pública do Vanir)
    API->>API: Verifica expires_at (TTL 72h)
    API->>API: INSERT activation_codes_used (nonce) ON CONFLICT DO NOTHING
    Note over API: Aborta se nonce já consumido (replay)
    API->>PE: Avalia políticas de emissão
    PE->>Vanir: GET /api/v1/merchants/{id} (status)
    Vanir-->>PE: ACTIVE
    PE-->>API: APPROVED (TTL da política)
    API->>Vault: pki/sign (CSR, TTL imposto)
    Vault-->>API: Certificado X.509 + chain
    API->>API: INSERT certificates + svalinn_audit_log (CERT_ISSUED)
    API->>K: publish CertIssued (ou kafka_fallback)
    API-->>SDK: 201 {certificate, ca_chain, expires_at}
```

### Máquina de estados do certificado

```mermaid
stateDiagram-v2
    [*] --> PENDING: CSR recebido
    PENDING --> ISSUED: Política aprovada + Vault assina
    PENDING --> DENIED: Política rejeita
    ISSUED --> ROTATED: Renovação em 75% do TTL
    ISSUED --> REVOKED: Revogação (manual/bulk/emergency)
    ISSUED --> EXPIRED: expires_at < NOW (janitor diário)
    ROTATED --> [*]
    REVOKED --> [*]
    EXPIRED --> [*]
```

| De | Para | Gatilho | Ação colateral |
| :-- | :-- | :-- | :-- |
| PENDING | ISSUED | Policy Engine `APPROVED` + Vault assina | INSERT `certificates` + audit `CERT_ISSUED` + evento `CertIssued` |
| PENDING | DENIED | Policy Engine rejeita (regra nomeada) | Audit `CERT_ISSUE_DENIED` + métrica `svalinn_policy_rejections_total{rule}` |
| ISSUED | ROTATED | `POST /certificates/{serial}/rotate` (≥ 75% TTL para MERCHANT) | Novo cert ISSUED; antigo marcado ROTATED (válido até expirar, não vai à CRL) + `CertRotated` |
| ISSUED | REVOKED | `DELETE /certificates/{serial}` ou Bulk/Emergency | Vault `pki/revoke` + CRL Delta + `CertRevoked` (e `EmergencyCertRevoked` se `FRAUD_DETECTED`/`KEY_COMPROMISE`) |
| ISSUED | EXPIRED | Janitor diário (`expires_at < NOW()`) | Audit `CERT_EXPIRED`; sai de `svalinn_active_certs` |

## 7. Contratos

### 7.1 REST (OpenAPI 3.0)

Prefixo `/api/v1`. mTLS obrigatório exceto `/crl/*`, `/ocsp` e `/trust-anchors`. Erros no formato Problem Details (RFC 7807) com `type`, `title`, `status`, `code`, `trace_id`.

#### POST `/api/v1/certificates/sign` — emissão

Códigos: `201` emitido · `400` CSR malformado (`INVALID_CSR`) · `403` `POLICY_DENIED` · `409` `ACTIVATION_CODE_ALREADY_USED` · `422` `ACTIVATION_CODE_EXPIRED` / `ACTIVATION_CODE_INVALID_SIGNATURE` · `429` rate limit · `503` `VAULT_CIRCUIT_OPEN`.

```json
// Request
{
  "csr_pem": "-----BEGIN CERTIFICATE REQUEST-----\nMIIB...\n-----END CERTIFICATE REQUEST-----",
  "role": "MERCHANT",
  "activation_code": {
    "payload": "eyJtZXJjaGFudF9pZCI6Ik0tMTIzIiwiZGV2aWNlX3R5cGUiOiJTTUFSVFBPUyIsIm5vbmNlIjoiN2Y0YS4uLiIsImV4cGlyZXNfYXQiOiIyMDI2LTA4LTIzVDEwOjAwOjAwWiJ9",
    "signature": "hK1x...base64...",
    "kid": "vanir-activation-2026a"
  },
  "metadata": { "device_serial": "SN-990011", "sdk_version": "3.2.0" }
}
```

```json
// Response 201
{
  "cert_serial": "AB:CD:EF:12:34",
  "certificate": "-----BEGIN CERTIFICATE-----\nMIIC...\n-----END CERTIFICATE-----",
  "ca_chain": ["-----BEGIN CERTIFICATE-----\n(Intermediate)...", "-----BEGIN CERTIFICATE-----\n(Root)..."],
  "spiffe_id": "spiffe://bifrost.io/merchant/M-123/device/PoA-01",
  "algorithm": "ECDSA_P256",
  "issued_at": "2026-08-20T10:30:00Z",
  "expires_at": "2026-11-18T10:30:00Z",
  "kid_trust_anchor": "svalinn-root-2026a"
}
```

```json
// Response 403 (Problem Details)
{
  "type": "https://bifrost.io/problems/policy-denied",
  "title": "Emissão negada por política",
  "status": 403,
  "code": "POLICY_DENIED",
  "detail": "Merchant M-666 não está ACTIVE (status atual: SUSPENDED).",
  "rule": "merchant-status-active",
  "trace_id": "00-abc123def456-789-01"
}
```

#### POST `/api/v1/certificates/{serial}/rotate` — renovação

Sem ActivationCode; autentica com o certificado atual (mTLS) e exige mesma identidade (SPIFFE ID do CSR = SPIFFE ID do cert cliente). Códigos: `201` (mesmo schema do sign) · `403` `ROTATION_IDENTITY_MISMATCH` · `409` `ROTATION_TOO_EARLY` (antes da janela) · `410` `CERT_NOT_ACTIVE` (revogado/expirado) · `503`.

```json
// Request
{ "csr_pem": "-----BEGIN CERTIFICATE REQUEST-----\n...", "reason": "SCHEDULED_ROTATION" }
```

#### DELETE `/api/v1/certificates/{serial}` — revogação (idempotente)

Códigos: `200` revogado · `200` já revogado (idempotência: retorna estado atual) · `404` serial desconhecido · `503`.

```json
// Request
{ "reason": "FRAUD_DETECTED" }
// reasons válidos: KEY_COMPROMISE | FRAUD_DETECTED | MERCHANT_SUSPENDED | DEVICE_LOST | MANUAL
```

```json
// Response 200
{
  "cert_serial": "AB:CD:EF:12:34",
  "status": "REVOKED",
  "revoked_at": "2026-08-20T11:05:00Z",
  "revocation_reason": "FRAUD_DETECTED",
  "emergency_push": true,
  "next_delta_crl_at": "2026-08-20T11:10:00Z"
}
```

#### GET `/api/v1/certificates/{serial}/status`

Códigos: `200` · `404`.

```json
// Response 200
{ "cert_serial": "AB:CD:EF:12:34", "status": "ISSUED", "role": "MERCHANT", "merchant_id": "M-123", "expires_at": "2026-11-18T10:30:00Z", "revoked_at": null }
```

#### POST/GET `/api/v1/ocsp` — OCSP Responder (RFC 6960)

Request/response binários DER (`application/ocsp-request` / `application/ocsp-response`); GET aceita request base64 na URL. Cache de resposta 5 min. Códigos: `200` (inclusive para `revoked`/`unknown` — semântica OCSP) · `400` request DER malformado.

#### GET `/api/v1/crl/base` e `/api/v1/crl/delta`

`302` redirect para Object Storage/CDN (`Location: https://cdn.bifrost.io/crl/base.crl`), conteúdo X.509 CRL v2 DER assinado pela Intermediate CA. Base regenerada a cada 24h; Delta a cada 5 min. Headers `ETag` e `Cache-Control: max-age=300` (delta) / `max-age=3600` (base).

#### GET `/api/v1/trust-anchors`

Público, cache CDN 1h, conteúdo assinado pela Root CA (campo `signature`). Códigos: `200` · `304` (If-None-Match).

```json
// Response 200
{
  "anchors": [
    { "kid": "svalinn-root-2026a", "alg": "ES256", "public_key_pem": "-----BEGIN PUBLIC KEY-----\n...", "not_before": "2026-01-01T00:00:00Z", "not_after": "2028-01-01T00:00:00Z", "status": "ACTIVE" },
    { "kid": "svalinn-root-2024a", "alg": "ES256", "public_key_pem": "-----BEGIN PUBLIC KEY-----\n...", "not_before": "2024-01-01T00:00:00Z", "not_after": "2026-04-01T00:00:00Z", "status": "RETIRING" }
  ],
  "signature": { "alg": "ES256", "kid": "svalinn-root-2026a", "value": "MEUCIQ..." },
  "generated_at": "2026-08-20T10:00:00Z"
}
```

Overlap mínimo de 90 dias entre `ACTIVE` e `RETIRING` (GAP-01).

### 7.2 Eventos Kafka (AsyncAPI)

Envelope obrigatório: `event_id` (UUID v4), `event_type`, `timestamp` (ISO-8601 UTC), `trace_id` (W3C), `data`. **Semântica de entrega: at-least-once** — publicação após commit da transação PG; em falha do broker, o evento é gravado em `kafka_fallback` e drenado em ordem (`FOR UPDATE SKIP LOCKED`); consumidores DEVEM deduplicar por `event_id` (idempotência). Ordering garantido apenas por chave de partição.

| Tópico | Chave de partição | Eventos | Direção |
| :-- | :-- | :-- | :-- |
| `bifrost.security.certs` | `merchant_id` | `CertIssued`, `CertRevoked`, `CertRotated`, `BulkRevoked` | Publica |
| `bifrost.security.crl` | `issuer_cn` | `CRLGenerated`, `CRLPublished`, `EmergencyCertRevoked` | Publica |
| `bifrost.masterdata.changes` | `merchant_id` | `MerchantSuspended` → dispara Bulk Revocation (consumer group `svalinn-revocation`) | Consome |

```json
// bifrost.security.certs — CertIssued (chave: "M-123")
{
  "event_id": "0d9f5c1e-3b7a-4f21-9d2e-aa10c3b7f001",
  "event_type": "CertIssued",
  "timestamp": "2026-08-20T10:30:00Z",
  "trace_id": "00-abc123def456-789-01",
  "data": {
    "cert_serial": "AB:CD:EF:12:34",
    "subject_cn": "device-M-123-PoA-01",
    "spiffe_id": "spiffe://bifrost.io/merchant/M-123/device/PoA-01",
    "role": "MERCHANT",
    "merchant_id": "M-123",
    "algorithm": "ECDSA_P256",
    "ttl_seconds": 7776000,
    "issuer_cn": "Bifrost Intermediate CA v2"
  }
}
```

```json
// bifrost.security.certs — CertRevoked (chave: "M-123"; em bulk, um evento por cert + um BulkRevoked)
{
  "event_id": "5cbb9a44-77e1-4d3c-8f02-bb21d4c8e102",
  "event_type": "CertRevoked",
  "timestamp": "2026-08-20T11:05:00Z",
  "trace_id": "00-abc789ghi012-345-01",
  "data": { "cert_serial": "AB:CD:EF:12:34", "reason": "MERCHANT_SUSPENDED", "merchant_id": "M-123", "bulk_operation_id": "b7e6f7d2-1122-4a5b-9c3d-0e1f2a3b4c5d" }
}
```

```json
// bifrost.security.certs — BulkRevoked (chave: "M-123")
{
  "event_id": "9a1b2c3d-4e5f-6071-8293-a4b5c6d7e8f9",
  "event_type": "BulkRevoked",
  "timestamp": "2026-08-20T11:05:02Z",
  "trace_id": "00-abc789ghi012-345-01",
  "data": { "bulk_operation_id": "b7e6f7d2-1122-4a5b-9c3d-0e1f2a3b4c5d", "merchant_id": "M-123", "revoked_count": 3, "reason": "MERCHANT_SUSPENDED", "source_event_id": "e-do-MerchantSuspended" }
}
```

```json
// bifrost.security.crl — EmergencyCertRevoked (chave: "Bifrost Intermediate CA v2")
{
  "event_id": "1f2e3d4c-5b6a-7980-91a2-b3c4d5e6f708",
  "event_type": "EmergencyCertRevoked",
  "timestamp": "2026-08-20T11:05:00Z",
  "trace_id": "00-xyz999ijk333-111-01",
  "data": { "cert_serial": "AB:CD:EF:12:34", "merchant_id": "M-123", "reason": "FRAUD_DETECTED", "urgency": "CRITICAL" }
}
```

```json
// bifrost.security.crl — CRLPublished (chave: "Bifrost Intermediate CA v2")
{
  "event_id": "7788aabb-ccdd-4eef-8899-001122334455",
  "event_type": "CRLPublished",
  "timestamp": "2026-08-20T11:10:00Z",
  "trace_id": "00-crl000aaa111-222-01",
  "data": { "kind": "DELTA", "crl_number": 48213, "base_crl_number": 4820, "entries_count": 12, "url": "https://cdn.bifrost.io/crl/delta.crl", "this_update": "2026-08-20T11:10:00Z", "next_update": "2026-08-20T11:15:00Z" }
}
```

Consumidores: ingress dos Stamps (blocklist via `bifrost.security.crl`), Heimdall, Observabilidade, Reporting. Retenção dos tópicos: 7 dias (`certs`), 24h compactado por serial (`crl`).

### 7.3 ISO 8583

N/A — Svalinn não participa do fluxo transacional ISO 8583.

## 8. Modelo de Dados

PostgreSQL 16 (PostgreSQL Global do Stamp-MGMT, HA via streaming replication). Migrations Flyway no repositório do serviço (`V030x__`).

```sql
CREATE TABLE certificates (
    cert_serial     VARCHAR(128) PRIMARY KEY,
    subject_cn      VARCHAR(256) NOT NULL,
    spiffe_id       VARCHAR(512),
    role            VARCHAR(30) NOT NULL,          -- MERCHANT | WORKLOAD | VALIDATOR
    merchant_id     VARCHAR(36),
    device_id       VARCHAR(64),
    status          VARCHAR(20) NOT NULL,          -- ISSUED | REVOKED | EXPIRED | ROTATED
    algorithm       VARCHAR(20) NOT NULL,          -- ECDSA_P256 | ECDSA_P384 | ED25519
    issuer_cn       VARCHAR(256) NOT NULL,
    issued_at       TIMESTAMPTZ NOT NULL,
    expires_at      TIMESTAMPTZ NOT NULL,
    revoked_at      TIMESTAMPTZ,
    revocation_reason VARCHAR(50),
    rotated_to_serial VARCHAR(128) REFERENCES certificates(cert_serial),
    CONSTRAINT ck_cert_status CHECK (status IN ('ISSUED','REVOKED','EXPIRED','ROTATED'))
);
CREATE INDEX idx_certificates_merchant ON certificates (merchant_id, status);
CREATE INDEX idx_certificates_expiry ON certificates (expires_at) WHERE status = 'ISSUED';
CREATE INDEX idx_certificates_spiffe ON certificates (spiffe_id) WHERE status = 'ISSUED';

-- Append-only: role 'svalinn_writer' tem apenas INSERT; nenhuma role tem UPDATE/DELETE.
-- Particionamento mensal por created_at (pg_partman ou partições declarativas via Flyway).
CREATE TABLE svalinn_audit_log (
    id              BIGSERIAL,
    operation       VARCHAR(30) NOT NULL,           -- CERT_ISSUED | CERT_ISSUE_DENIED | CERT_REVOKED | CERT_ROTATED | CERT_EXPIRED | BULK_REVOKE
    status          VARCHAR(20) NOT NULL,           -- SUCCESS | FAILED | PENDING
    idempotency_key VARCHAR(64) NOT NULL,
    cert_serial     VARCHAR(128),
    subject_cn      VARCHAR(256),
    role            VARCHAR(30),
    merchant_id     VARCHAR(36),
    stamp_id        VARCHAR(36),
    issuer_cn       VARCHAR(256),
    algorithm       VARCHAR(20),
    ttl_seconds     BIGINT,
    revocation_reason VARCHAR(50),
    metadata        JSONB,                          -- activation_code_hash, ip, user_agent (retenção hot 90d)
    trace_id        VARCHAR(64),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id, created_at),
    UNIQUE (idempotency_key, created_at)
) PARTITION BY RANGE (created_at);
CREATE INDEX idx_svalinn_audit_merchant ON svalinn_audit_log (merchant_id, created_at DESC);
CREATE INDEX idx_svalinn_audit_operation ON svalinn_audit_log (operation, created_at DESC);
CREATE INDEX idx_svalinn_audit_cert_serial ON svalinn_audit_log (cert_serial);

CREATE TABLE activation_codes_used (
    nonce           VARCHAR(64) PRIMARY KEY,        -- reserva atômica: INSERT ... ON CONFLICT DO NOTHING
    merchant_id     VARCHAR(36) NOT NULL,
    device_type     VARCHAR(30) NOT NULL,
    consumed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    cert_serial     VARCHAR(128) NOT NULL
);
CREATE INDEX idx_activation_codes_merchant ON activation_codes_used (merchant_id, consumed_at DESC);
-- Cleanup diário: DELETE WHERE consumed_at < NOW() - INTERVAL '90 days'

CREATE TABLE kafka_fallback (
    id              BIGSERIAL PRIMARY KEY,
    topic           VARCHAR(128) NOT NULL,          -- ex.: bifrost.security.certs
    key             VARCHAR(256),                   -- chave de partição
    payload         JSONB NOT NULL,                 -- evento serializado (envelope completo)
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    sent_at         TIMESTAMPTZ                     -- NULL até publicação confirmada
);
CREATE INDEX idx_kafka_fallback_pending ON kafka_fallback (created_at) WHERE sent_at IS NULL;
-- Drainer: SELECT ... WHERE sent_at IS NULL ORDER BY created_at LIMIT 100 FOR UPDATE SKIP LOCKED
```

**Retenção:** audit hot 90 dias (PG) → cold 5 anos (Object Storage, export mensal por partição); `certificates` mantidos enquanto na CRL + 1 ano; `kafka_fallback` limpo 7 dias após `sent_at`; `activation_codes_used` 90 dias.

## 9. Requisitos Não-Funcionais

Herdar padrões de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO | Janela |
| :-- | :-- | :-- |
| Disponibilidade de `POST /sign` | 99.95% | 30 dias |
| Latência de emissão (P99) | < 500ms | 5 min |
| Latência OCSP (P99) | < 50ms | 5 min |
| Freshness da CRL Delta | < 10 min | 1h |
| Emergency Revocation (publish → enforcement no ingress) | < 60s | 1h |
| Throughput de onboarding | 100 req/s (burst 200) com rate limiting por caller | — |
| Rotação (`/rotate`) P99 | < 500ms | 5 min |
| Lag do consumer `svalinn-revocation` | < 5s | 5 min |
| Drenagem do `kafka_fallback` após retorno do Kafka | < 2 min para 10k eventos | — |

## 10. Segurança

- **mTLS obrigatório** em todos os endpoints, exceto `/crl/*`, `/ocsp` e `/trust-anchors` (públicos, servidos via CDN, protegidos por assinatura do conteúdo).
- **Vault:** auto-unseal via Cloud KMS (Shamir 3/5 apenas break-glass); circuit breaker se latência > 2s (novas emissões recebem `503 VAULT_CIRCUIT_OPEN`; revogações em fila prioritária que NÃO passa pelo breaker); hardening do node (seccomp sem `ptrace`, rootfs read-only, node dedicado).
- **ActivationCode:** assinado Ed25519 pelo Vanir (`kid` versionado), TTL 72h, nonce one-time-use com reserva atômica — mitiga replay (modelo de ameaças da SPEC-004).
- **LGPD/PCI-DSS:** `svalinn_audit_log` não armazena dados pessoais além de `merchant_id`/`subject_cn`; metadados sensíveis (IP, user_agent) em JSONB com retenção limitada a 90 dias no hot storage.
- **Rate limiting** por SPIFFE ID/role (onboarding 100 req/s burst 200; revocation 50 req/s burst 500; admin 10 req/s — tabela em [v2 §3.9](../../v2/services/svalinn.md)) contra abuso do singleton.

## 11. Observabilidade

- **Métricas:** `svalinn_certs_issued_total{role}`, `svalinn_certs_revoked_total{reason}`, `svalinn_cert_sign_latency_ms`, `svalinn_crl_delta_age_seconds`, `svalinn_emergency_revocation_propagation_ms`, `svalinn_ocsp_latency_ms`, `svalinn_vault_seal_status`, `svalinn_kafka_fallback_pending`, `svalinn_policy_rejections_total{rule}`, `svalinn_rate_limit_rejections_total{caller,endpoint}`, `svalinn_active_certs{role}`.
- **Alertas:** `SvalinnVaultSealed` (P1, > 5 min), `SvalinnCRLStale` (P2, > 2h sem CRL), `SvalinnEmergencyRevocationSlow` (P1, > 5 min), `SvalinnKafkaFallbackGrowing` (P2, > 100 pendentes por > 10 min), `SvalinnCertExpiringCA` (P1, Intermediate < 30 dias), `SvalinnBulkRevocationFailed` (P2).
- **Traces:** W3C Trace Context propagado do onboarding (Muninn → Svalinn → Vault) e persistido em `svalinn_audit_log.trace_id`.
- **Dashboard:** Trust Chain (emitidos vs ativos vs revogados, CRL freshness por região, falhas de validação por tipo). Probe sintético do fluxo de ativação a cada 5 min em staging (falha ⇒ P2).

## 12. Critérios de Aceite

```gherkin
Cenário: Emissão de certificado de dispositivo com ActivationCode válido
  Dado um Merchant "M-123" com status ACTIVE no Vanir
  E um ActivationCode assinado pelo Vanir com nonce inédito e expires_at futuro
  Quando o SDK envia POST /api/v1/certificates/sign com CSR ECDSA P-256 e o código
  Então a resposta é 201 com certificado X.509, ca_chain e expires_at imposto pela política (90 dias)
  E existe um registro CERT_ISSUED em svalinn_audit_log com o trace_id da requisição
  E um evento CertIssued é publicado em bifrost.security.certs com chave "M-123"

Cenário: Rejeição de ActivationCode reutilizado (replay)
  Dado um ActivationCode cujo nonce já consta em activation_codes_used
  Quando o SDK envia POST /api/v1/certificates/sign com esse código
  Então a resposta é 409 ACTIVATION_CODE_ALREADY_USED
  E nenhum certificado é emitido

Cenário: Política de emissão bloqueia merchant suspenso
  Dado um Merchant "M-666" com status SUSPENDED no Vanir
  Quando chega um CSR com ActivationCode válido desse merchant
  Então a resposta é 403 POLICY_DENIED com o campo rule "merchant-status-active"
  E o contador svalinn_policy_rejections_total é incrementado

Cenário: Renovação dentro da janela preserva identidade
  Dado um certificado MERCHANT ISSUED com 80% do TTL decorrido
  Quando o dispositivo chama POST /api/v1/certificates/{serial}/rotate autenticado com esse certificado
  Então a resposta é 201 com novo certificado de mesmo SPIFFE ID
  E o certificado antigo transita para ROTATED sem entrar na CRL
  E um evento CertRotated é publicado em bifrost.security.certs

Cenário: Renovação fora da janela é recusada
  Dado um certificado MERCHANT ISSUED com 10% do TTL decorrido
  Quando o dispositivo chama POST /api/v1/certificates/{serial}/rotate
  Então a resposta é 409 ROTATION_TOO_EARLY e nenhum certificado é emitido

Cenário: Bulk Revocation por suspensão de merchant
  Dado um Merchant "M-123" com 3 certificados ISSUED
  Quando o evento MerchantSuspended chega em bifrost.masterdata.changes
  Então os 3 certificados transitam para REVOKED no Vault e no PostgreSQL
  E 3 eventos CertRevoked e 1 evento BulkRevoked são publicados em bifrost.security.certs
  E o reprocessamento do mesmo MerchantSuspended (mesmo event_id) não gera novas revogações

Cenário: Revogação emergencial propaga em menos de 60 segundos
  Dado um certificado ISSUED usado por um dispositivo fraudulento
  Quando o operador revoga com reason FRAUD_DETECTED
  Então um evento EmergencyCertRevoked é publicado em bifrost.security.crl
  E o ingress adiciona o serial à blocklist local em menos de 60 segundos
  E a próxima CRL Delta (< 10 min) contém o serial

Cenário: Kafka indisponível não bloqueia emissão
  Dado que o Kafka Global está indisponível
  Quando um certificado é emitido com sucesso
  Então a resposta ao SDK é 201 e o evento CertIssued é gravado na tabela kafka_fallback
  E o drainer publica o evento quando o Kafka retorna, sem duplicatas (mesmo event_id)

Cenário: Circuit breaker do Vault protege a plataforma
  Dado que o Vault responde com latência acima de 2 segundos
  Quando um novo POST /api/v1/certificates/sign chega
  Então a resposta é 503 VAULT_CIRCUIT_OPEN em menos de 100ms
  E uma revogação (DELETE /certificates/{serial}) continua sendo aceita pela fila prioritária
```

## 13. Plano de Entrega

| Fatia | Tamanho | Conteúdo | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1 — Issuer mínimo** | G | `POST /sign` com Vault PKI, Policy Engine (status do merchant + limite de devices), tabelas `certificates`/`svalinn_audit_log` (particionada) | SPEC-003 entregue (PG Global); Vault dev com Intermediate CA (SoftHSM); golden template SPEC-002 | Emissão WORKLOAD e MERCHANT (sem ActivationCode, flag dev) funcionando; audit gravado com trace_id; testes de integração Vault (Testcontainers) verdes |
| **S2 — Ativação de dispositivo** | M | Validação Ed25519 do ActivationCode, `activation_codes_used`, integração `GET /merchants/{id}` do Vanir | S1 em staging; chave pública Ed25519 do Vanir publicada (kid) | Cenários Gherkin de emissão/replay/policy-denied automatizados; probe de ativação em staging |
| **S3 — Revogação** | G | `DELETE /certificates/{serial}`, `/rotate`, CRL Base+Delta, publicação em Object Storage, OCSP Responder | S1 concluída; bucket S3-compatible provisionado (Crossplane) | CRL Base 24h + Delta 5 min publicadas e validáveis por openssl; OCSP P99 < 50ms em teste de carga; rotate com janela imposta |
| **S4 — Eventos** | M | Kafka publish + `kafka_fallback` + drainer; consumer `MerchantSuspended` (Bulk Revocation); Emergency Push | Kafka Global disponível (SPEC-003); tópicos `bifrost.security.*` criados | Cenários de bulk, emergency < 60s (staging) e fallback sem duplicatas automatizados; alertas Kafka fallback ativos |
| **S5 — Bordas** | M | Svalinn Issuer regional (cert-manager ExternalIssuer), Trust Anchor Discovery, rate limiting | S3/S4 em staging; cluster regional de referência com cert-manager | Workload cert emitido via CR `Certificate` no Stamp; `/trust-anchors` com overlap testado; limites de rate ativos e monitorados |

- **DoR global:** SPEC-003 entregue (Kafka + PG Global); Vault provisionado com CA Intermediária de dev; chave Ed25519 do Vanir publicada.
- **DoD global:** todos os cenários Gherkin automatizados; dashboards e alertas provisionados; probe sintético de onboarding em staging; OpenAPI publicada.

## 14. Referências

- **Fontes v1:** `v1/Svalinn/docs/ARCHITECTURE-OVERVIEW.md`; `v1/Svalinn/docs/components/` (`svalinn-core.md`, `svalinn-api.md`, `svalinn-issuer.md`, `svalinn-crl-distributor.md`, `svalinn-controller.md`, `svalinn-opa.md`).
- **Documentos v2:** [`v2/services/svalinn.md`](../../v2/services/svalinn.md) (§3.5 DDL, §3.6 tópicos, §3.9 rate limiting, §4.2 schemas, §4.3 SPIFFE) · [`v2/svalinn-gap-analysis.md`](../../v2/svalinn-gap-analysis.md) (GAP-01, GAP-02, GAP-11, GAP-14 incorporados) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.2) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
