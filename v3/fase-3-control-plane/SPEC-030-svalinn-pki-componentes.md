---
id: SPEC-030
title: "Svalinn — Componentes Internos de PKI (Issuer, CRL, Políticas)"
phase: 3
services: [svalinn]
depends_on: [SPEC-001, SPEC-002, SPEC-003, SPEC-004]
status: proposed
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

## 7. Contratos

- **REST (OpenAPI 3.0):**

| Endpoint | Método | Descrição |
| :-- | :-- | :-- |
| `/api/v1/certificates/sign` | POST | Emite certificado. Body: `{csr_pem, role, activation_code?, metadata}`. Retorna `{certificate, ca_chain, cert_serial, expires_at}`. |
| `/api/v1/certificates/{serial}/rotate` | POST | Renovação (CSR novo, mesma identidade). Sem ActivationCode. |
| `/api/v1/certificates/{serial}` | DELETE | Revoga. Body: `{reason}`. Idempotente. |
| `/api/v1/certificates/{serial}/status` | GET | Status (`ISSUED`, `REVOKED`, `EXPIRED`) — consulta operacional. |
| `/api/v1/ocsp` | POST/GET | OCSP Responder RFC 6960 (cache de 5 min). |
| `/api/v1/crl/base` e `/api/v1/crl/delta` | GET | Redireciona para Object Storage/CDN (X.509 CRL v2). |
| `/api/v1/trust-anchors` | GET | Chaves públicas ativas indexadas por `kid`, assinadas pela Root CA. Cache CDN 1h. |

  Erros no formato Problem Details (RFC 7807): `403 POLICY_DENIED`, `409 ACTIVATION_CODE_ALREADY_USED`, `422 ACTIVATION_CODE_EXPIRED`, `503 VAULT_CIRCUIT_OPEN`.

- **Eventos Kafka (AsyncAPI):**

| Tópico | Chave | Eventos | Direção |
| :-- | :-- | :-- | :-- |
| `bifrost.security.certs` | `merchant_id` | `CertIssued`, `CertRevoked`, `CertRotated`, `BulkRevoked` | Publica |
| `bifrost.security.crl` | `issuer_cn` | `CRLGenerated`, `CRLPublished`, `EmergencyCertRevoked` | Publica |
| `bifrost.masterdata.changes` | `merchant_id` | `MerchantSuspended` → dispara Bulk Revocation | Consome (`svalinn-revocation`) |

  Payloads conforme schemas de referência do [documento v2](../../v2/services/svalinn.md) (§4.2), com `event_id`, `timestamp`, `trace_id` (W3C) obrigatórios.

- **ISO 8583:** N/A — Svalinn não participa do fluxo transacional ISO 8583.

## 8. Modelo de Dados

PostgreSQL 16 (PostgreSQL Global do Stamp-MGMT, HA via streaming replication). Migrations Flyway no repositório do serviço.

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
    revocation_reason VARCHAR(50)
);
CREATE INDEX idx_certificates_merchant ON certificates (merchant_id, status);
CREATE INDEX idx_certificates_expiry ON certificates (expires_at) WHERE status = 'ISSUED';
```

Tabelas complementares (DDL de referência no [documento v2 §3.5](../../v2/services/svalinn.md)): `svalinn_audit_log` (append-only; role `svalinn_writer` só com INSERT; sem UPDATE/DELETE), `activation_codes_used` (nonce PK, reserva atômica; cleanup > 90 dias) e `kafka_fallback` (drainer com `FOR UPDATE SKIP LOCKED`).

**Retenção:** audit hot 90 dias (PG) → cold 5 anos (Object Storage); `certificates` mantidos enquanto na CRL + 1 ano; particionamento mensal de `svalinn_audit_log` por `created_at`.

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

## 10. Segurança

- **mTLS obrigatório** em todos os endpoints, exceto `/crl/*`, `/ocsp` e `/trust-anchors` (públicos, servidos via CDN, protegidos por assinatura do conteúdo).
- **Vault:** auto-unseal via Cloud KMS (Shamir 3/5 apenas break-glass); circuit breaker se latência > 2s (revogações em fila prioritária); hardening do node (seccomp sem `ptrace`, rootfs read-only, node dedicado).
- **ActivationCode:** assinado Ed25519 pelo Vanir, TTL 72h, nonce one-time-use com reserva atômica — mitiga replay (referenciar modelo de ameaças da SPEC-004).
- **LGPD/PCI-DSS:** `svalinn_audit_log` não armazena dados pessoais além de `merchant_id`/`subject_cn`; metadados sensíveis (IP, user_agent) em JSONB com retenção limitada a 90 dias no hot storage.
- **Rate limiting** por SPIFFE ID/role (tabela em [v2 §3.9](../../v2/services/svalinn.md)) contra abuso do singleton.

## 11. Observabilidade

- **Métricas:** `svalinn_certs_issued_total`, `svalinn_certs_revoked_total{reason}`, `svalinn_cert_sign_latency_ms`, `svalinn_crl_delta_age_seconds`, `svalinn_emergency_revocation_propagation_ms`, `svalinn_ocsp_latency_ms`, `svalinn_vault_seal_status`, `svalinn_kafka_fallback_pending`, `svalinn_policy_rejections_total{rule}`.
- **Alertas:** `SvalinnVaultSealed` (P1), `SvalinnCRLStale` (P2), `SvalinnEmergencyRevocationSlow` (P1), `SvalinnKafkaFallbackGrowing` (P2), `SvalinnCertExpiringCA` (P1, < 30 dias).
- **Traces:** W3C Trace Context propagado do onboarding (Muninn → Svalinn → Vault) e persistido em `svalinn_audit_log.trace_id`.
- **Dashboard:** Trust Chain (emitidos vs ativos vs revogados, CRL freshness por região, falhas de validação por tipo).

## 12. Critérios de Aceite

```gherkin
Cenário: Emissão de certificado de dispositivo com ActivationCode válido
  Dado um Merchant "M-123" com status ACTIVE no Vanir
  E um ActivationCode assinado pelo Vanir com nonce inédito e expires_at futuro
  Quando o SDK envia POST /api/v1/certificates/sign com CSR ECDSA P-256 e o código
  Então a resposta é 201 com certificado X.509, ca_chain e expires_at imposto pela política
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
  Então a resposta é 403 POLICY_DENIED
  E o contador svalinn_policy_rejections_total é incrementado

Cenário: Bulk Revocation por suspensão de merchant
  Dado um Merchant "M-123" com 3 certificados ISSUED
  Quando o evento MerchantSuspended chega em bifrost.masterdata.changes
  Então os 3 certificados transitam para REVOKED no Vault e no PostgreSQL
  E um evento BulkRevoked é publicado em bifrost.security.certs

Cenário: Revogação emergencial propaga em menos de 60 segundos
  Dado um certificado ISSUED usado por um dispositivo fraudulento
  Quando o operador revoga com reason FRAUD_DETECTED
  Então um evento EmergencyCertRevoked é publicado em bifrost.security.crl
  E o ingress adiciona o serial à blocklist local em menos de 60 segundos
  E a próxima CRL Delta (< 10 min) contém o serial

Cenário: Kafka indisponível não bloqueia emissão
  Dado que o Kafka Global está indisponível
  Quando um certificado é emitido com sucesso
  Então o evento CertIssued é gravado na tabela kafka_fallback
  E o drainer publica o evento quando o Kafka retorna, sem duplicatas
```

## 13. Plano de Entrega

1. **Fatia 1 — Issuer mínimo:** `POST /sign` com Vault PKI, Policy Engine (status + limite de devices), tabelas `certificates`/`svalinn_audit_log`.
2. **Fatia 2 — Ativação de dispositivo:** validação Ed25519 do ActivationCode, `activation_codes_used`, integração com Vanir.
3. **Fatia 3 — Revogação:** `DELETE /certificates/{serial}`, CRL Base + Delta, publicação em Object Storage, OCSP Responder.
4. **Fatia 4 — Eventos:** Kafka publish + `kafka_fallback` + drainer; consumer de `MerchantSuspended` (Bulk Revocation); Emergency Push.
5. **Fatia 5 — Bordas:** Svalinn Issuer regional (cert-manager), Trust Anchor Discovery, rate limiting.

- **DoR:** SPEC-003 entregue (Kafka + PG Global disponíveis); Vault provisionado com CA Intermediária de dev (SoftHSM); chave Ed25519 do Vanir publicada.
- **DoD:** todos os cenários Gherkin automatizados; dashboards e alertas provisionados; probe sintético de onboarding rodando em staging; documentação OpenAPI publicada.

## 14. Referências

- **Fontes v1:** `v1/Svalinn/docs/ARCHITECTURE-OVERVIEW.md`; `v1/Svalinn/docs/components/` (`svalinn-core.md`, `svalinn-api.md`, `svalinn-issuer.md`, `svalinn-crl-distributor.md`, `svalinn-controller.md`, `svalinn-opa.md`).
- **Documentos v2:** [`v2/services/svalinn.md`](../../v2/services/svalinn.md) · [`v2/svalinn-gap-analysis.md`](../../v2/svalinn-gap-analysis.md) (GAP-01, GAP-02, GAP-11, GAP-14 incorporados) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.2) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
