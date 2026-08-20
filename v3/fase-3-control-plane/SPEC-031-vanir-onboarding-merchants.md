---
id: SPEC-031
title: "Vanir — Onboarding de Merchants (PJ/PF) com Validação Receita Federal"
phase: 3
services: [vanir, tools]
depends_on: [SPEC-030, SPEC-002]
status: ready
sources:
  - v1/Vanir/docs/flows.md
  - v1/Vanir/docs/ARCHITECTURE-OVERVIEW.md
  - v1/Vanir/docs/components/vanir-core.md
  - v1/Vanir/docs/components/vanir-api.md
  - v1/Vanir/docs/components/vanir-controller.md
v2_refs:
  - v2/services/vanir.md
  - v2/flows/fluxos-cross-service.md
---

# SPEC-031 — Vanir — Onboarding de Merchants (PJ/PF) com Validação Receita Federal

## 1. Objetivo

Especificar o onboarding de merchants Pessoa Jurídica (validação de CNPJ e sócios via broker da Receita Federal) e Pessoa Física (validação de CPF e maioridade), incluindo a máquina de estados do onboarding, as compensações em caso de falha, a decisão de Placement (Home Stamp) com publicação do evento `HomeAssigned`, os contratos REST + eventos Kafka e o modelo de dados merchant/device. Detalha os passos 1–2 do fluxo 11.2 do [SAD v2](../../v2/flows/fluxos-cross-service.md), que o documento v2 referencia mas não especifica.

## 2. Valor de Negócio

- **Problema:** sem onboarding especificado não há como criar merchants, gerar ActivationCodes ([SPEC-030](SPEC-030-svalinn-pki-componentes.md)) nem alimentar a topologia consumida pelo Heimdall. O fluxo v1 existe, mas amarrado a stack legada (broker de comandos e banco distribuído próprios do v1) — precisa ser re-especificado para a stack v2.
- **Beneficiários:** parceiros/ERPs (API de cadastro), operadores de backoffice, compliance (KYB/KYC auditável), merchants (ativação rápida).
- **Métrica de sucesso:** onboarding PJ completo (cadastro → ACTIVE com Home Stamp) em < 5 min P95 quando o broker responde; zero merchants ACTIVE sem validação KYB registrada.

## 3. Escopo

- Endpoints REST `POST /api/v1/merchants/onboarding/pj` e `/pf` com validação síncrona (JSON Schema, dígitos verificadores de CNPJ/CPF, idade ≥ 18) e resposta `202 Accepted` + `command_id`.
- Processamento assíncrono no Vanir Core: deduplicação por idempotência, consulta ao broker da Receita Federal (CNPJ, situação cadastral, quadro de sócios — QSA), decisão APROVADO/REJEITADO.
- Máquina de estados do onboarding e do merchant (Pending → Active → Suspended → Closed, alinhada ao [v2](../../v2/services/vanir.md)) com compensações.
- Integração com Placement: decisão de Home Stamp consultando capacidade do Sindri; publicação de `HomeAssigned` no Kafka Global (tópico `bifrost.masterdata.changes`).
- Geração do ActivationCode assinado (Ed25519) após ativação, insumo da [SPEC-030](SPEC-030-svalinn-pki-componentes.md).
- Modelo de dados merchant/device (PostgreSQL Global) e trilha de auditoria.
- Tratamento LGPD para dados de sócios e documentos.

## 4. Fora de Escopo

- Provisionamento físico de Cells (passo 3 do fluxo 11.2) — [SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md).
- Ativação do dispositivo no Svalinn (passo 5) — [SPEC-030](SPEC-030-svalinn-pki-componentes.md).
- Cargas de dados mestre EMV/BIN/MCC — [SPEC-032](SPEC-032-vanir-cargas-emv-bin-mcc.md).
- Relocation/Re-homing de merchants e transferência de titularidade (fluxos 3.1/3.2 do v1) — spec futura de lifecycle avançado; evacuação de Stamp em [SPEC-035](SPEC-035-evacuacao-stamp-rehome.md).
- Provisionamento de terminais com HSM/DUKPT (fluxo 2 do v1) — spec futura de terminal management.
- Telas do Portal — [SPEC-034](SPEC-034-bff-portal-operacional.md).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-030 | Consumidor do ActivationCode e da validação de merchant; contrato Ed25519 compartilhado. |
| Spec | SPEC-002 | Golden template do serviço Quarkus (REST, observabilidade, migrations). |
| Serviço/Infra v2 | PostgreSQL Global | Fonte de verdade do master data. |
| Serviço/Infra v2 | Kafka Global (KRaft) | Eventos em `bifrost.masterdata.changes`. |
| Serviço/Infra v2 | [Sindri](../../v2/services/sindri.md) | Consulta de capacidade para Placement (dependência soft, degradável). |
| Externo | Broker Receita Federal | Consulta CNPJ/QSA (KYB) e CPF (KYC). |

## 6. Arquitetura e Design

O v1 usava API → broker de comandos → Core worker. Na stack v2 o comando é persistido em PostgreSQL (tabela `onboarding_requests`) e processado por workers do próprio Vanir Core — sem broker de comandos; o Kafka é reservado a **eventos de domínio** publicados após a escrita no PG (padrão Kafka publish + fallback do [v2](../../v2/services/vanir.md)). A resposta continua `202 Accepted` (Command Pattern preservado).

### 6.1 Onboarding PJ (adaptado do fluxo 1.1 do v1)

```mermaid
sequenceDiagram
    autonumber
    participant P as Partner (ERP)
    participant API as Vanir API (REST)
    participant PG as PostgreSQL Global
    participant CORE as Vanir Core (worker)
    participant EXT as Broker Receita Federal
    participant SIN as Sindri
    participant K as Kafka Global

    P->>API: POST /api/v1/merchants/onboarding/pj
    API->>API: Valida JSON Schema + dígitos do CNPJ
    alt Inválido
        API-->>P: 400 Problem Details
    else Válido
        API->>PG: INSERT onboarding_requests (RECEIVED, idempotency_key)
        API-->>P: 202 Accepted {command_id}
    end

    CORE->>PG: Poll requests RECEIVED (SKIP LOCKED)
    CORE->>CORE: Deduplicação (idempotency_key)
    CORE->>EXT: Consulta CNPJ + QSA (sócios)
    EXT-->>CORE: Situação cadastral + quadro societário
    alt CNPJ inapto / suspeita de fraude
        CORE->>PG: merchant REJECTED + motivo
        CORE->>K: publish MerchantRejected
        CORE-->>P: Webhook (opcional)
    else Aprovado (KYB OK)
        CORE->>PG: INSERT merchant (PENDING→ACTIVE) + contas + limites iniciais
        CORE->>SIN: GET /api/v1/stamps/{id}/capacity (Placement)
        SIN-->>CORE: Capacidade por Stamp
        CORE->>PG: UPDATE merchant SET home_stamp
        CORE->>K: publish MerchantCreated + HomeAssigned (ou kafka_fallback)
    end
```

O Heimdall consome `HomeAssigned` de `bifrost.masterdata.changes` e atualiza o cache de topologia (passo 4 do fluxo 11.2). A criação/reutilização de Cell é reação do Brokkr, que consome o mesmo evento ([SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md)).

### 6.2 Onboarding PF (adaptado do fluxo 1.2 do v1)

Mesmo pipeline, com validação síncrona de CPF (dígitos verificadores) e **idade ≥ 18 anos** (rejeição imediata `400` com Problem Details de regra de negócio). A validação externa consulta situação do CPF; não há QSA.

### 6.3 Máquina de estados do onboarding e compensações

```mermaid
stateDiagram-v2
    [*] --> RECEIVED: 202 Accepted
    RECEIVED --> VALIDATING: Worker assume (lock)
    VALIDATING --> RETRY_WAIT: Broker indisponível (timeout/5xx)
    RETRY_WAIT --> VALIDATING: Backoff exponencial (máx. 6 tentativas)
    RETRY_WAIT --> MANUAL_REVIEW: Esgotou tentativas (24h)
    VALIDATING --> REJECTED: CNPJ inapto / CPF irregular / fraude
    VALIDATING --> PLACING: KYB/KYC aprovado (merchant criado PENDING)
    PLACING --> COMPLETED: Home Stamp atribuído (merchant ACTIVE)
    PLACING --> PLACING_DEGRADED: Sindri indisponível
    PLACING_DEGRADED --> COMPLETED: Placement por cache local de capacidade (TTL 5 min)
    MANUAL_REVIEW --> VALIDATING: Operador reprocessa
    MANUAL_REVIEW --> REJECTED: Operador rejeita
    REJECTED --> [*]
    COMPLETED --> [*]
```

| De | Para | Gatilho | Ação colateral |
| :-- | :-- | :-- | :-- |
| RECEIVED | VALIDATING | Worker faz claim (`FOR UPDATE SKIP LOCKED`) | `attempts += 1` |
| VALIDATING | RETRY_WAIT | Timeout (3s) ou 5xx do broker | Agenda retry: backoff 1m→2m→4m→8m→16m→32m |
| RETRY_WAIT | MANUAL_REVIEW | 6 tentativas esgotadas ou 24h decorridas | Alerta P2 + entra no backlog do backoffice |
| VALIDATING | REJECTED | Situação cadastral inapta / CPF irregular / regra de fraude | Evento `MerchantRejected` (sem dados pessoais) |
| VALIDATING | PLACING | KYB/KYC aprovado | INSERT `merchants` (PENDING) + `merchant_partners` + limites |
| PLACING | COMPLETED | Home Stamp decidido | UPDATE merchant (ACTIVE, home_stamp) + `MerchantCreated` + `HomeAssigned` |
| PLACING | PLACING_DEGRADED | Sindri timeout/5xx | Usa snapshot local de capacidade (TTL 5 min) |
| PLACING_DEGRADED | COMPLETED | Placement pelo cache | Mesmos eventos; flag `placement_degraded=true` no audit |

**Compensações:**

| Falha | Compensação |
| :-- | :-- |
| Broker RF fora do ar | Retry com backoff (1m→32m); após 6 falhas, `MANUAL_REVIEW` + alerta P2. Nenhum merchant criado. |
| Falha ao publicar no Kafka | Evento gravado em `kafka_fallback`; drainer reprocessa (garantia do padrão v2 — nunca bloqueia o onboarding). |
| Placement sem Sindri | Decisão com snapshot local do catálogo de Stamps (cache TTL 5 min, herdado do v1); reconciliação posterior. |
| Merchant criado mas `HomeAssigned` não publicado | Job de reconciliação (a cada 5 min) varre merchants ACTIVE sem evento confirmado e republica (idempotente por `event_id` determinístico `uuid5(merchant_id + "home-assigned" + home_stamp)`). |
| Duplicidade de request (mesmo CNPJ em voo) | `idempotency_key = sha256(document + kind)`; segunda request retorna o `command_id` original (`200`). |

### 6.4 Ciclo de vida do merchant (pós-onboarding)

Alinhado à state machine do [v2](../../v2/services/vanir.md); a suspensão dispara Bulk Revocation no Svalinn via `MerchantSuspended`.

```mermaid
stateDiagram-v2
    [*] --> PENDING: KYB/KYC aprovado (merchant criado)
    PENDING --> ACTIVE: Placement concluído (COMPLETED)
    PENDING --> REJECTED: Falha em checagem tardia
    ACTIVE --> SUSPENDED: Alerta de fraude/risco (manual ou motor de risco)
    ACTIVE --> CLOSED: Offboard solicitado
    SUSPENDED --> ACTIVE: Reativação manual (backoffice)
    SUSPENDED --> CLOSED: Banimento permanente
    CLOSED --> [*]
    REJECTED --> [*]
```

## 7. Contratos

### 7.1 REST (OpenAPI 3.0)

Prefixo `/api/v1`. Erros em Problem Details (RFC 7807). Autenticação: mTLS (parceiros) ou OIDC (Portal/BFF).

#### POST `/api/v1/merchants/onboarding/pj`

Códigos: `202` aceito · `200` idempotente (request duplicada retorna `command_id` original) · `400` schema/CNPJ inválido · `422` regra de negócio (MCC inexistente) · `429` rate limit.

```json
// Request
{
  "cnpj": "12345678000199",
  "trade_name": "Padaria do João",
  "legal_name": "João Pães Ltda",
  "address": { "street": "Rua A, 100", "city": "São Paulo", "state": "SP", "zip": "01001-000", "country": "BRA" },
  "contacts": [ { "type": "EMAIL", "value": "joao@padaria.com" }, { "type": "PHONE", "value": "+5511999990000" } ],
  "bank_account": { "bank_code": "341", "branch": "0001", "account": "12345-6", "type": "CHECKING" },
  "mcc": "5462",
  "requested_products": ["CREDIT", "DEBIT", "PIX"]
}
```

```json
// Response 202
{ "command_id": "3f1b2a90-6c1d-4e0a-9f3b-7d5e8c2a1b40", "status": "RECEIVED", "status_url": "/api/v1/merchants/onboarding/3f1b2a90-6c1d-4e0a-9f3b-7d5e8c2a1b40" }
```

```json
// Response 400 (Problem Details)
{
  "type": "https://bifrost.io/problems/invalid-document",
  "title": "CNPJ inválido",
  "status": 400,
  "code": "INVALID_CNPJ_CHECK_DIGIT",
  "detail": "Dígito verificador do CNPJ não confere.",
  "trace_id": "00-aa11bb22cc33-dd44-01"
}
```

#### POST `/api/v1/merchants/onboarding/pf`

Mesmos códigos; `400 UNDERAGE_APPLICANT` quando `birth_date` indica idade < 18 (rejeição síncrona, nada é enfileirado).

```json
// Request
{
  "cpf": "12345678909",
  "full_name": "Maria Silva",
  "birth_date": "1990-04-12",
  "address": { "street": "Rua B, 200", "city": "Recife", "state": "PE", "zip": "50000-000", "country": "BRA" },
  "contacts": [ { "type": "EMAIL", "value": "maria@exemplo.com" } ],
  "bank_account": { "bank_code": "260", "branch": "0001", "account": "555555-1", "type": "CHECKING" },
  "mcc": "5999"
}
```

#### GET `/api/v1/merchants/onboarding/{command_id}`

Códigos: `200` · `404`.

```json
// Response 200 (em processamento)
{ "command_id": "3f1b2a90-...", "state": "VALIDATING", "attempts": 2, "merchant_id": null, "reason_code": null, "created_at": "2026-08-20T12:00:00Z", "updated_at": "2026-08-20T12:03:00Z" }
```

```json
// Response 200 (rejeitado)
{ "command_id": "3f1b2a90-...", "state": "REJECTED", "reason_code": "CNPJ_INAPTO", "merchant_id": null, "created_at": "2026-08-20T12:00:00Z", "updated_at": "2026-08-20T12:04:10Z" }
```

#### GET/PUT `/api/v1/merchants/{id}`

Conforme [v2](../../v2/services/vanir.md); PUT restrito a campos operacionais (`limits`, contatos, configuração operacional). Códigos: `200` · `404` · `409` (transição de status inválida — mudanças de status usam endpoints dedicados de suspend/close).

```json
// Response 200 (GET)
{
  "id": "8c9d0e1f-2a3b-4c5d-6e7f-8091a2b3c4d5",
  "document": "12345678000199",
  "document_type": "CNPJ",
  "trade_name": "Padaria do João",
  "status": "ACTIVE",
  "mcc": "5462",
  "home_stamp": "stamp-br-south-1",
  "spare_stamps": ["stamp-br-southeast-1"],
  "limits": { "max_amount": 500000, "max_installments": 12 },
  "created_at": "2026-08-20T12:04:30Z"
}
```

#### POST `/api/v1/merchants/{id}/activation-codes`

Gera ActivationCode assinado Ed25519 (TTL 72h) para a [SPEC-030](SPEC-030-svalinn-pki-componentes.md). Códigos: `201` · `404` · `409 MERCHANT_NOT_ACTIVE` · `422 DEVICE_LIMIT_REACHED`.

```json
// Request
{ "device_type": "SMARTPOS" }
```

```json
// Response 201
{
  "activation_code": {
    "payload": "eyJtZXJjaGFudF9pZCI6IjhjOWQuLi4iLCJkZXZpY2VfdHlwZSI6IlNNQVJUUE9TIiwibm9uY2UiOiI3ZjRhOWMuLi4iLCJleHBpcmVzX2F0IjoiMjAyNi0wOC0yM1QxMjowNTowMFoifQ",
    "signature": "hK1x...base64...",
    "kid": "vanir-activation-2026a"
  },
  "expires_at": "2026-08-23T12:05:00Z",
  "display_code": "BFRST-7F4A-9C21"
}
```

#### GET `/api/v1/topology/merchants/{id}/placement`

Códigos: `200` · `404`. Respeita `stamp_health` ([SPEC-035](SPEC-035-evacuacao-stamp-rehome.md)) — retorna o Spare como efetivo quando o Home está `UNAVAILABLE`.

```json
// Response 200
{ "merchant_id": "8c9d0e1f-...", "home_stamp": "stamp-br-south-1", "spare_stamps": ["stamp-br-southeast-1"], "effective_home": "stamp-br-south-1", "decided_at": "2026-08-20T12:04:30Z", "rule_id": "capacity-weighted-v1" }
```

### 7.2 Eventos Kafka (AsyncAPI)

Todos publicados em **`bifrost.masterdata.changes`**, chave de partição **`merchant_id`** — garante ordem total por merchant (Created → HomeAssigned → Updated → Suspended). **Semântica: at-least-once** (publish pós-commit + `kafka_fallback`); consumidores deduplicam por `event_id`. Envelope: `event_id`, `event_type`, `timestamp`, `trace_id`, `data`.

| Evento | Payload `data` |
| :-- | :-- |
| `MerchantCreated` | `{merchant_id, document_type, mcc, status, home_stamp}` |
| `MerchantRejected` | `{command_id, reason_code}` (sem dados pessoais) |
| `HomeAssigned` | `{merchant_id, home_stamp, spare_stamps[], decided_at, rule_id}` |
| `MerchantUpdated` / `MerchantSuspended` | conforme [v2](../../v2/services/vanir.md) (`MerchantSuspended` dispara Bulk Revocation no Svalinn) |

```json
// bifrost.masterdata.changes — MerchantCreated (chave: "8c9d0e1f-...")
{
  "event_id": "aa11bb22-cc33-4d44-8e55-ff6677889900",
  "event_type": "MerchantCreated",
  "timestamp": "2026-08-20T12:04:30Z",
  "trace_id": "00-aa11bb22cc33-dd44-01",
  "data": { "merchant_id": "8c9d0e1f-2a3b-4c5d-6e7f-8091a2b3c4d5", "document_type": "CNPJ", "mcc": "5462", "status": "ACTIVE", "home_stamp": "stamp-br-south-1" }
}
```

```json
// bifrost.masterdata.changes — HomeAssigned (chave: "8c9d0e1f-...")
{
  "event_id": "e7d6c5b4-a392-5817-b6c5-d4e3f2a1b0c9",
  "event_type": "HomeAssigned",
  "timestamp": "2026-08-20T12:04:31Z",
  "trace_id": "00-aa11bb22cc33-dd44-01",
  "data": { "merchant_id": "8c9d0e1f-2a3b-4c5d-6e7f-8091a2b3c4d5", "home_stamp": "stamp-br-south-1", "spare_stamps": ["stamp-br-southeast-1"], "decided_at": "2026-08-20T12:04:30Z", "rule_id": "capacity-weighted-v1" }
}
```

```json
// bifrost.masterdata.changes — MerchantRejected (chave: command_id — não há merchant_id)
{
  "event_id": "0102aabb-ccdd-4eef-9001-223344556677",
  "event_type": "MerchantRejected",
  "timestamp": "2026-08-20T12:04:10Z",
  "trace_id": "00-aa11bb22cc33-dd44-01",
  "data": { "command_id": "3f1b2a90-6c1d-4e0a-9f3b-7d5e8c2a1b40", "reason_code": "CNPJ_INAPTO" }
}
```

Consumidores: Heimdall (topologia — `HomeAssigned`), Svalinn (`MerchantSuspended` → Bulk Revocation), Brokkr (`HomeAssigned` → gatilho de Cell, [SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md)), Reporting DB.

### 7.3 ISO 8583

N/A — onboarding é fluxo administrativo.

## 8. Modelo de Dados

PostgreSQL 16 (PostgreSQL Global), schema `vanir` (migrations Flyway `V031x__`). Modelo de domínio herdado do v1 (Corporation → Merchant → Store → Terminal) reduzido ao essencial desta entrega:

```sql
CREATE TABLE onboarding_requests (
    command_id      UUID PRIMARY KEY,
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,    -- sha256(document + kind)
    kind            VARCHAR(2) NOT NULL,            -- PJ | PF
    payload         JSONB NOT NULL,                 -- dados cadastrais (pgcrypto em nível de coluna p/ documentos)
    state           VARCHAR(20) NOT NULL,           -- RECEIVED..COMPLETED (máquina §6.3)
    reason_code     VARCHAR(40),
    attempts        SMALLINT NOT NULL DEFAULT 0,
    next_retry_at   TIMESTAMPTZ,                    -- backoff exponencial
    merchant_id     UUID,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_onb_state CHECK (state IN ('RECEIVED','VALIDATING','RETRY_WAIT','MANUAL_REVIEW','REJECTED','PLACING','PLACING_DEGRADED','COMPLETED'))
);
CREATE INDEX idx_onb_poll ON onboarding_requests (state, next_retry_at, created_at)
    WHERE state IN ('RECEIVED','RETRY_WAIT');       -- fila de polling dos workers
CREATE INDEX idx_onb_review ON onboarding_requests (created_at) WHERE state = 'MANUAL_REVIEW';

CREATE TABLE merchants (
    id              UUID PRIMARY KEY,
    document        VARCHAR(14) NOT NULL UNIQUE,    -- CNPJ ou CPF (validado)
    document_type   VARCHAR(4) NOT NULL,            -- CNPJ | CPF
    trade_name      VARCHAR(120) NOT NULL,
    legal_name      VARCHAR(160),
    mcc             VARCHAR(4) NOT NULL REFERENCES mcc_codes(mcc_code),
    status          VARCHAR(12) NOT NULL,           -- PENDING | ACTIVE | SUSPENDED | CLOSED | REJECTED
    home_stamp      VARCHAR(36),
    spare_stamps    JSONB NOT NULL DEFAULT '[]',
    home_assigned_event_id UUID,                    -- confirmação de publicação (job de reconciliação)
    kyb_snapshot    JSONB,                          -- resultado da RF (situação, data, protocolo)
    limits          JSONB NOT NULL,                 -- max_amount, max_installments...
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_merchant_status CHECK (status IN ('PENDING','ACTIVE','SUSPENDED','CLOSED','REJECTED'))
);
CREATE INDEX idx_merchants_status ON merchants (status);
CREATE INDEX idx_merchants_home_stamp ON merchants (home_stamp) WHERE status = 'ACTIVE';
CREATE INDEX idx_merchants_reconcile ON merchants (created_at)
    WHERE status = 'ACTIVE' AND home_assigned_event_id IS NULL;  -- job de reconciliação

CREATE TABLE merchant_partners (                    -- sócios (QSA) — dado pessoal, LGPD
    id              UUID PRIMARY KEY,
    merchant_id     UUID NOT NULL REFERENCES merchants(id),
    name            VARCHAR(160) NOT NULL,
    document_masked VARCHAR(14) NOT NULL,           -- CPF mascarado (***XXX***-YY)
    role            VARCHAR(40),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_partners_merchant ON merchant_partners (merchant_id);

CREATE TABLE devices (
    id              UUID PRIMARY KEY,
    merchant_id     UUID NOT NULL REFERENCES merchants(id),
    serial_number   VARCHAR(64),
    type            VARCHAR(20) NOT NULL,           -- SMARTPOS | SMARTPHONE | PINPAD
    status          VARCHAR(12) NOT NULL,           -- PENDING | ACTIVE | REVOKED
    cert_serial     VARCHAR(128),                   -- preenchido pela ativação (SPEC-030)
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_devices_merchant ON devices (merchant_id, status);

CREATE TABLE vanir_audit_log (                      -- append-only, mesma disciplina do svalinn_audit_log
    id          BIGSERIAL,
    actor       JSONB NOT NULL,                     -- {type: SERVICE|OPERATOR|PARTNER, id, sub}
    action      VARCHAR(60) NOT NULL,
    target      JSONB NOT NULL,
    changes     JSONB,
    trace_id    VARCHAR(64),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);                  -- partições mensais
CREATE INDEX idx_vanir_audit_action ON vanir_audit_log (action, created_at DESC);

-- kafka_fallback: mesma estrutura da SPEC-030 (topic, key, payload, sent_at + índice parcial),
-- instanciada no schema vanir; drainer com FOR UPDATE SKIP LOCKED.
```

**Retenção:** `onboarding_requests` REJECTED/COMPLETED expurgadas após 180 dias (payload anonimizado após 30); `vanir_audit_log` particionada por mês, 5 anos; `kafka_fallback` limpa 7 dias após `sent_at`.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Disponibilidade da API de onboarding | 99.9% / 30 dias |
| Latência `POST /onboarding/*` (P99) | < 500ms (validação síncrona apenas) |
| Onboarding completo com broker saudável (P95) | < 5 min |
| Propagação `HomeAssigned` → Heimdall (P99) | < 5s |
| Vazão de processamento | ≥ 50 onboardings/min por worker (2 workers baseline) |
| Latência `POST /activation-codes` (P99) | < 300ms |
| Reconciliação de `HomeAssigned` perdido | < 10 min (job a cada 5 min) |

## 10. Segurança

- **mTLS** para parceiros (certificado de integração) ou OIDC/Keycloak para o Portal ([SPEC-034](SPEC-034-bff-portal-operacional.md)); referenciar modelo de ameaças da SPEC-004.
- **LGPD (dados de sócios/documentos):**
  - Base legal: execução de contrato + obrigação legal (KYB/KYC — Circular Bacen). Registrar finalidade no RoPA.
  - Minimização: QSA armazena somente nome, CPF **mascarado** e papel; o retorno bruto do broker não é persistido além do `kyb_snapshot` (sem dados excedentes).
  - Criptografia em coluna (pgcrypto/KMS) para `payload` de `onboarding_requests`; TLS 1.3 com o broker.
  - Direitos do titular: endpoint interno de anonimização de merchant CLOSED (retém apenas o mínimo legal por 5 anos).
  - Eventos Kafka **não** carregam dados pessoais de sócios — apenas identificadores.
- **Segregação:** credenciais do broker RF no Vault; rate limit por parceiro (100 req/s, herdado do v1).
- **Assinatura do ActivationCode:** chave privada Ed25519 no Vault (transit engine); `kid` versionado (`vanir-activation-2026a`) — rotação com overlap coordenada com o Svalinn.

## 11. Observabilidade

- **Métricas:** `vanir_onboarding_requests_total{kind,result}`, `vanir_onboarding_duration_seconds` (histograma por estado), `vanir_kyb_broker_latency_ms`, `vanir_kyb_broker_errors_total`, `vanir_placement_decisions_total{rule_id,result}`, `vanir_manual_review_backlog`, `vanir_kafka_fallback_pending`, `vanir_homeassigned_reconciled_total`.
- **Alertas:** broker RF com erro > 20% por 10 min (P2); `manual_review_backlog > 50` (P2); `kafka_fallback` crescendo > 10 min (P2); merchant ACTIVE sem `HomeAssigned` confirmado > 15 min (P2).
- **Logs/Traces:** JSON estruturado com `command_id`, `merchant_id`, `trace_id`; span dedicado para a chamada ao broker (sem payload de dados pessoais em log).

## 12. Critérios de Aceite

```gherkin
Cenário: Onboarding PJ aprovado com Placement
  Dado um payload PJ válido com CNPJ ativo na Receita Federal
  Quando o parceiro envia POST /api/v1/merchants/onboarding/pj
  Então a resposta é 202 com command_id
  E o worker consulta o broker e cria o merchant com status ACTIVE
  E o merchant recebe home_stamp decidido com base na capacidade do Sindri
  E os eventos MerchantCreated e HomeAssigned são publicados em bifrost.masterdata.changes com chave merchant_id

Cenário: Onboarding PJ rejeitado por CNPJ inapto
  Dado um CNPJ com situação cadastral "INAPTA" no broker da Receita Federal
  Quando o worker processa a solicitação
  Então o estado final é REJECTED com reason_code CNPJ_INAPTO
  E nenhum merchant ACTIVE é criado
  E o evento MerchantRejected é publicado sem dados pessoais no payload

Cenário: Onboarding PF rejeitado por menoridade
  Dado um payload PF cujo birth_date indica idade menor que 18 anos
  Quando o parceiro envia POST /api/v1/merchants/onboarding/pf
  Então a resposta é 400 com code UNDERAGE_APPLICANT
  E nenhuma solicitação é enfileirada

Cenário: Idempotência de solicitação duplicada
  Dado um onboarding em andamento para o CNPJ "12345678000199"
  Quando o parceiro reenvia a mesma solicitação
  Então a resposta é 200 com o command_id original
  E apenas um registro existe em onboarding_requests

Cenário: Broker da Receita Federal indisponível
  Dado que o broker retorna timeout em todas as tentativas
  Quando o worker esgota 6 tentativas com backoff exponencial
  Então a solicitação transita para MANUAL_REVIEW
  E um alerta P2 é disparado
  E nenhum merchant é criado

Cenário: Placement degradado sem Sindri
  Dado que o Sindri está indisponível
  Quando um onboarding aprovado chega à fase PLACING
  Então o Home Stamp é decidido pelo cache local de capacidade (TTL 5 min)
  E o onboarding conclui como COMPLETED

Cenário: Kafka indisponível não bloqueia o onboarding
  Dado que o Kafka Global está indisponível no momento da conclusão
  Quando o worker conclui o onboarding com merchant ACTIVE
  Então MerchantCreated e HomeAssigned são gravados em kafka_fallback
  E o drainer publica os eventos na ordem original quando o Kafka retorna, sem duplicatas

Cenário: Reconciliação republica HomeAssigned perdido
  Dado um merchant ACTIVE cujo home_assigned_event_id está nulo há mais de 5 minutos
  Quando o job de reconciliação executa
  Então o evento HomeAssigned é republicado com event_id determinístico
  E consumidores que já processaram o evento original o descartam por deduplicação

Cenário: Geração de ActivationCode para merchant ativo
  Dado um merchant ACTIVE com 2 devices de limite 5
  Quando o backoffice chama POST /api/v1/merchants/{id}/activation-codes
  Então a resposta é 201 com payload assinado Ed25519, kid e expires_at em 72h
  E o Svalinn valida a assinatura com a chave pública publicada (SPEC-030)
```

## 13. Plano de Entrega

| Fatia | Tamanho | Conteúdo | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1 — API + persistência** | M | Endpoints PJ/PF, validações síncronas (schema, dígitos, idade), `onboarding_requests`, `GET /onboarding/{command_id}` | SPEC-002 (golden template) disponível; PG Global provisionado | 202/400/200-idempotente cobertos por testes; OpenAPI publicada; índice de polling verificado com EXPLAIN |
| **S2 — Worker KYB/KYC** | G | Integração broker RF (stub para dev), máquina de estados §6.3, retries/backoff, `MANUAL_REVIEW` | S1 em staging; contrato do broker acordado (sandbox) | Cenários de aprovação/rejeição/indisponibilidade automatizados com broker mockado; alerta de backlog ativo |
| **S3 — Merchant + eventos** | M | Criação de merchant/sócios/limites, `MerchantCreated`/`MerchantRejected`, `kafka_fallback` + drainer | S2 concluída; tópico `bifrost.masterdata.changes` criado | Eventos com envelope validado (schema registry/teste de contrato); cenário kafka-down automatizado |
| **S4 — Placement** | M | Consulta ao Sindri, cache local de capacidade (TTL 5 min), `HomeAssigned`, job de reconciliação | API de capacidade do Sindri disponível em staging ([SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md) S5) ou stub | Cenários de placement normal/degradado/reconciliação automatizados; propagação ao Heimdall < 5s medida |
| **S5 — ActivationCode** | P | Geração assinada Ed25519 (Vault transit) + entrega via backoffice | Chave Ed25519 provisionada no Vault; SPEC-030 S2 pronta para validar | Cenário ponta a ponta (gerar código → ativar device no Svalinn) verde em staging |

- **DoR global:** SPEC-002 disponível; contrato do broker RF acordado (sandbox); chave Ed25519 provisionada no Vault.
- **DoD global:** cenários Gherkin automatizados (broker mockado); fluxo 11.2 passos 1–2 e 4 demonstrado ponta a ponta em staging; revisão LGPD aprovada; OpenAPI publicada.

## 14. Referências

- **Fontes v1:** `v1/Vanir/docs/flows.md` (fluxos 1.1, 1.2 e compensações) · `v1/Vanir/docs/ARCHITECTURE-OVERVIEW.md` (modelo de domínio, state machine, RBAC) · `v1/Vanir/docs/components/vanir-core.md`, `vanir-api.md`, `vanir-controller.md`.
- **Documentos v2:** [`v2/services/vanir.md`](../../v2/services/vanir.md) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.2) · [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
