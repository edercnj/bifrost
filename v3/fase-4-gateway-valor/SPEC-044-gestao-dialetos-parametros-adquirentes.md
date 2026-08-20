---
id: SPEC-044
title: "Gestão de Dialetos e Parâmetros de Adquirentes"
phase: 4
services: [vanir, huginn, b8583]
depends_on: [SPEC-012, SPEC-032, SPEC-040]
status: ready
sources:
  - v1/Mimir/docs/ARCHITECTURE-OVERVIEW.md
  - v1/Mimir/docs/components/mimir-core.md
  - v1/Mimir/docs/components/mimir-api.md
  - v1/Mimir/docs/components/mimir-controller.md
v2_refs:
  - v2/services/huginn.md
  - v2/services/vanir.md
  - v2/services/svalinn.md
---

# SPEC-044 — Gestão de Dialetos e Parâmetros de Adquirentes

> **Aviso de escopo arquitetural:** esta spec **não ressuscita o serviço Mimir**. O v2 já absorveu no Vanir o acervo técnico do extinto Mimir (tabelas EMV: AIDs, CAPKs, BINs). O que ainda **não** foi absorvido é o **delta de governança**: hoje, adicionar ou alterar uma adquirente no Huginn (dialeto b8583, endpoints, pool, circuit breaker, comportamento sem X202) exige mudança de configuração estática e **deploy**. Esta spec transforma esse acervo de governança do Mimir (versionamento, staging/approval, rollback, auditoria, distribuição assinada) em **features do Vanir + Huginn + b8583** — adquirente passa a ser **dado**, não código.

## 1. Objetivo

Criar o **catálogo de adquirentes** no Vanir — dialeto b8583, versão ISO, endpoints TCP, parâmetros de pool e circuit breaker, timeouts e comportamento na ausência de X202 (auto-reversal vs auto-confirm) — com distribuição **assinada pelo Svalinn** (ES256), cache L2 (Dragonfly) no Huginn, invalidação via `MasterDataChanged`, versionamento com rollback e trilha de auditoria completa. Resultado: cadastrar ou reparametrizar uma adquirente **sem deploy** do Huginn.

## 2. Valor de Negócio

- **Problema:** os parâmetros por adquirente estão espalhados na documentação do Huginn como valores fixos (§3.10 pool, §3.11 circuit breaker, §3.1 timeout override, §2.1 nota sobre ausência de X202) sem uma fonte de verdade operável. Onboarding de nova adquirente ou ajuste de contrato vira release; um erro de parâmetro não tem rollback rastreável.
- **Beneficiários:** operação de pagamentos (onboarding de adquirente em horas), SRE (ajuste de pool/CB em incidente sem deploy), compliance (quem mudou o quê, quando, com qual aprovação), time do Huginn (elimina configuração estática por adquirente).
- **Métrica de sucesso:** nova adquirente (ou novo dialeto de uma existente) ativada em ambiente sem nenhum deploy do Huginn; rollback de versão de parâmetros efetivo em < 60s em todas as Cells; 100% das alterações com trilha de auditoria e assinatura válida (`huginn_acquirer_config_reject_total` = 0 em operação normal).

## 3. Escopo

- **Catálogo de adquirentes no Vanir** (source of truth, PostgreSQL Global), por adquirente:
  - **Protocolo:** `dialect_id` (dialeto b8583 — ex.: `cielo-1987`, `simulador-1993`), `iso_version` (1987/1993/2021), template de mapeamento de campos privados (DE48/60/61/62/63) referenciando o dialeto empacotado na b8583 (SPEC-012);
  - **Conectividade:** endpoints primário/secundário (host, porta, TLS, SNI), `socket_timeout_override_ms` por cenário (card-present/CNP/transit);
  - **Pool TCP:** `min_idle`, `max_active`, `max_wait_ms`, `idle_timeout_seconds`, `validation_interval_seconds` (defaults da §3.10 do Huginn);
  - **Circuit breaker/bulkhead:** thresholds Resilience4j (§3.11) por adquirente;
  - **Comportamento transacional:** `on_missing_x202` = `AUTO_REVERSAL` | `AUTO_CONFIRM` (nota da §2.1 — consumido pela reconciliação e pelo alerta de `ConfirmationFailed`), `x202_deadline_seconds`, `supports_preauth` (SPEC-041), `fallback_acquirer`;
  - **Ciclo de vida:** `DRAFT → STAGED → ACTIVE → SUSPENDED → RETIRED` (herdando o ciclo de mandates do Mimir: mudança de alto impacto exige aprovação manual antes de `ACTIVE`).
- **JSON Schema do pacote de configuração** (seção 7.4) — validado no `stage` (Vanir) e na carga (Huginn); cada campo declara categoria `structural` ou `operational`.
- **Versionamento e rollback:** cada publicação gera `acquirer_config_version` imutável (semver + hash); rollback = republicação de versão anterior (nova versão apontando para conteúdo antigo), nunca edição in-place.
- **Distribuição assinada:** Svalinn assina o pacote (ES256, mesma cadeia das Routing Rules — SPEC-032); fluxo completo na seção 7.5. Huginn rejeita pacote com assinatura inválida e mantém a versão corrente.
- **Consumo no Huginn:** cache L2 Dragonfly (`txn:acq:{acquirer_id}:{version}` / `txn:acq:{acquirer_id}:current`), invalidação via `MasterDataChanged`; **hot reload seguro**: novo pool criado com a nova configuração e aquecido (warmup + X800) antes de drenar o antigo; circuit breaker preservando estado quando apenas parâmetros não estruturais mudam.
- **Trilha de auditoria** no Vanir (padrão herdado do Mimir): ator, ação, diff de campos, justificativa, aprovadores (tabela `acquirer_config_audit`, seção 8).
- Validação e2e contra o simulador (SPEC-040): trocar dialeto/parâmetros do adquirente `SIMULADOR` em runtime e provar o comportamento (casos GA-001..GA-010, seção 12).

## 4. Fora de Escopo

- Tabelas EMV (AIDs/CAPKs/BINs) — já absorvidas pelo Vanir no v2 (nada muda aqui).
- Ingestão automática de arquivos de bandeira (ETL do `mimir-controller`) — se necessária, será spec própria da fase de dados; aqui o cadastro é operacional/manual via API.
- Criação de novos dialetos na b8583 (empacotamento/testes do dialeto em si é SPEC-012 e sucessoras); esta spec só **seleciona e parametriza** dialetos existentes.
- Acquirer Cost Table e Routing Rules — já cobertas pelo v2 (§2.4 do Huginn); esta spec não as altera, apenas convive com a mesma cadeia de distribuição.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-012 | Dialetos b8583 registráveis por identificador (`dialect_id`) e carregáveis por configuração |
| Spec | SPEC-032 | Cadeia de assinatura de artefatos do Svalinn (ES256) reutilizada para o pacote de adquirente |
| Spec | SPEC-040 | Ambiente de prova: alterar parâmetros do `SIMULADOR` em runtime e validar via suíte e2e |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Source of truth + API + eventos `MasterDataChanged` (tópico `bifrost.masterdata.changes`) |
| Serviço/Infra v2 | Kafka Global (KRaft) / Dragonfly L2 | Distribuição e cache dos pacotes nas Cells |

## 6. Arquitetura e Design

```mermaid
sequenceDiagram
    participant Op as Operador (backoffice)
    participant Vanir as Vanir (catálogo)
    participant Sval as Svalinn (ES256)
    participant Kafka as Kafka Global
    participant Hug as Huginn (Cell)
    participant L2 as Dragonfly L2

    Op->>Vanir: PUT /api/v1/acquirers/CIELO (nova versão DRAFT)
    Op->>Vanir: POST .../versions/{v}/stage → STAGED (schema + dry-run de dialeto)
    Op->>Vanir: POST .../versions/{v}/approve (2º aprovador)
    Vanir->>Sval: assina pacote (JCS canônico → SHA-256 → ES256)
    Sval-->>Vanir: signature
    Vanir->>Kafka: MasterDataChanged {entity_type: acquirer_config, acquirer_id, version, content_hash}
    Kafka->>Hug: consume → DEL txn:acq:CIELO:current
    Hug->>L2: miss → carrega pacote (Vanir/PG) + verifica assinatura + valida schema
    Note over Hug: hot reload: novo pool warmup (X800)<br/>antes de drenar o pool antigo (teto 30s)
    Hug->>Vanir: ack de versão aplicada (telemetria: gauge por Cell)
```

Decisões de design:

- **Vanir é o dono, Huginn é consumidor puro:** mesmo padrão de BINs/Routing Rules/Cost Table — nenhum canal novo de distribuição.
- **Configuração estrutural vs operacional:** mudanças estruturais (`dialect_id`, `iso_version`, `endpoints`, `tls`) forçam recriação do pool com warmup; mudanças operacionais (thresholds de CB, `max_active`, timeouts) aplicam in-place preservando estado do circuit breaker. A categoria de cada campo é fixada no JSON Schema (§7.4, `x-category`) — não é escolha do operador.
- **Fail-safe:** se o pacote novo falhar validação (assinatura, schema, dialeto inexistente na b8583 embarcada), o Huginn mantém a versão corrente e emite alerta — nunca fica sem configuração. No boot, se Vanir/Kafka estiverem indisponíveis, o Huginn carrega a última versão válida do PG local (réplica de contexto) e só então aceita tráfego.
- **Herança do Mimir:** ciclo `STAGED → APPROVED` para alto impacto, auditoria por evento com justificativa, e distribuição assinada (o Mimir assinava pacotes de tabelas; aqui a mesma disciplina se aplica ao pacote de adquirente).

## 7. Contratos

### 7.1 REST (Vanir)

| Endpoint | Método | Descrição | Códigos |
| :-- | :-- | :-- | :-- |
| `/api/v1/acquirers` | GET/POST | Lista/cria adquirentes do catálogo | 200 / 201, 400, 409 |
| `/api/v1/acquirers/{id}` | GET/PUT | Consulta / edita (PUT gera versão `DRAFT`) | 200, 400, 404 |
| `/api/v1/acquirers/{id}/versions` | GET | Histórico (semver, hash, assinatura, status, aprovadores) | 200, 404 |
| `/api/v1/acquirers/{id}/versions/{v}/stage` | POST | `DRAFT → STAGED` (validação de JSON Schema + dry-run de dialeto na b8583) | 200, 400 `SCHEMA_VALIDATION_FAILED` / `DIALECT_NOT_FOUND`, 404, 409 `INVALID_STATE_TRANSITION` |
| `/api/v1/acquirers/{id}/versions/{v}/approve` | POST | `STAGED → ACTIVE` (exige aprovador ≠ autor; assina via Svalinn e publica) | 200, 403 `SELF_APPROVAL_FORBIDDEN`, 404, 409 |
| `/api/v1/acquirers/{id}/rollback` | POST | Republica versão anterior como nova versão `ACTIVE` (body: `{"to_version": "1.3.0", "justification": "..."}`) | 201, 400, 404 |
| `/api/v1/acquirers/{id}/audit` | GET | Trilha de auditoria (ator, diff, justificativa, aprovadores) | 200, 404 |

**Exemplo — `PUT /api/v1/acquirers/CIELO` (gera DRAFT 1.4.0):** body = objeto `config` conforme JSON Schema da §7.4. Response 201:

```json
{
  "acquirer_id": "CIELO",
  "version": "1.4.0",
  "status": "DRAFT",
  "content_hash": "9f2d0e5a7c...64hex...",
  "created_by": "ops.ana@bifrost.dev",
  "created_at": "2026-08-20T16:00:00Z"
}
```

**Exemplo — `POST /api/v1/acquirers/CIELO/versions/1.4.0/approve`:**

```json
{ "justification": "Ajuste de max_active após incidente INC-4412", "approved_by": "sre.bruno@bifrost.dev" }
```

Response 200: `{"status": "ACTIVE", "signature": "MEUCIQ...", "published_event": "MasterDataChanged"}`.

### 7.2 Eventos Kafka

`MasterDataChanged` no tópico **`bifrost.masterdata.changes`** (key = `acquirer_id`):

```json
{
  "event_type": "MasterDataChanged",
  "entity_type": "acquirer_config",
  "entity_id": "CIELO",
  "acquirer_id": "CIELO",
  "version": "1.4.0",
  "content_hash": "9f2d0e5a7c...64hex...",
  "occurred_at": "2026-08-20T16:05:00Z"
}
```

Huginn publica telemetria de aplicação via métrica/log (`huginn_acquirer_config_version{acquirer,cell}`) — **sem tópico novo**. Falha de verificação vira alerta (métrica `huginn_acquirer_config_reject_total`), não evento.

### 7.3 ISO 8583

Nenhum MTI novo. O pacote determina como os MTIs existentes são serializados: versão ISO (X-notation → `0xxx`/`1xxx`/`xxx`), templates de campos privados por dialeto (ver [referências ISO](../referencias/iso8583/) e [dialeto Cielo](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) como primeiro dialeto real candidato ao catálogo). O X800 (echo) é usado no warmup do hot reload.

### 7.4 JSON Schema do pacote de configuração de adquirente

Validado no `stage` (Vanir) e na carga (Huginn). `x-category` define o efeito no hot reload: `structural` (recria pool) ou `operational` (aplica in-place).

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "https://bifrost.dev/schemas/acquirer-config/1.0.0",
  "title": "AcquirerConfig",
  "type": "object",
  "additionalProperties": false,
  "required": ["acquirer_id", "dialect", "connectivity", "pool", "circuit_breaker", "behavior"],
  "properties": {
    "acquirer_id": { "type": "string", "pattern": "^[A-Z0-9_]{2,20}$" },
    "display_name": { "type": "string", "maxLength": 60 },
    "dialect": {
      "type": "object", "additionalProperties": false,
      "required": ["dialect_id", "iso_version"],
      "properties": {
        "dialect_id": { "type": "string", "pattern": "^[a-z0-9-]{3,40}$", "x-category": "structural",
                        "description": "Dialeto registrado na b8583 (SPEC-012), ex.: cielo-1987, simulador-1993" },
        "iso_version": { "enum": ["1987", "1993", "2021"], "x-category": "structural" },
        "private_fields_template": { "type": "string", "maxLength": 40, "x-category": "structural",
                        "description": "Template de DE48/60/61/62/63 dentro do dialeto (ex.: tag92, visa-de63, mc-se26)" }
      }
    },
    "connectivity": {
      "type": "object", "additionalProperties": false,
      "required": ["primary"],
      "properties": {
        "primary":   { "$ref": "#/$defs/endpoint" },
        "secondary": { "$ref": "#/$defs/endpoint" },
        "socket_timeout_override_ms": {
          "type": "object", "additionalProperties": false, "x-category": "operational",
          "properties": {
            "card_present": { "type": "integer", "minimum": 1000, "maximum": 12000 },
            "cnp":          { "type": "integer", "minimum": 1000, "maximum": 30000 },
            "transit":      { "type": "integer", "minimum": 500,  "maximum": 5000 }
          },
          "description": "Teto efetivo = min(tier do cenário, override). Ausente = tier padrão (§3.1 do Huginn)"
        }
      }
    },
    "pool": {
      "type": "object", "additionalProperties": false,
      "required": ["min_idle", "max_active"],
      "properties": {
        "min_idle":                    { "type": "integer", "minimum": 0,  "maximum": 20,    "default": 2,   "x-category": "operational" },
        "max_active":                  { "type": "integer", "minimum": 1,  "maximum": 200,   "default": 50,  "x-category": "operational" },
        "max_wait_ms":                 { "type": "integer", "minimum": 50, "maximum": 5000,  "default": 500, "x-category": "operational" },
        "idle_timeout_seconds":        { "type": "integer", "minimum": 30, "maximum": 3600,  "default": 300, "x-category": "operational" },
        "validation_interval_seconds": { "type": "integer", "minimum": 5,  "maximum": 300,   "default": 30,  "x-category": "operational" }
      }
    },
    "circuit_breaker": {
      "type": "object", "additionalProperties": false,
      "properties": {
        "failure_rate_threshold_pct":    { "type": "integer", "minimum": 10, "maximum": 100, "default": 50,  "x-category": "operational" },
        "slow_call_rate_threshold_pct":  { "type": "integer", "minimum": 10, "maximum": 100, "default": 80,  "x-category": "operational" },
        "wait_duration_open_seconds":    { "type": "integer", "minimum": 5,  "maximum": 600, "default": 30,  "x-category": "operational" },
        "permitted_calls_in_half_open":  { "type": "integer", "minimum": 1,  "maximum": 20,  "default": 5,   "x-category": "operational" },
        "sliding_window_size":           { "type": "integer", "minimum": 10, "maximum": 200, "default": 20,  "x-category": "operational" },
        "bulkhead_max_concurrent_calls": { "type": "integer", "minimum": 10, "maximum": 1000, "default": 200, "x-category": "operational" }
      }
    },
    "behavior": {
      "type": "object", "additionalProperties": false,
      "required": ["on_missing_x202", "x202_deadline_seconds"],
      "properties": {
        "on_missing_x202":       { "enum": ["AUTO_REVERSAL", "AUTO_CONFIRM"], "x-category": "operational",
                                   "description": "O que a adquirente faz sem X202 (nota §2.1 do Huginn) — consumido pela reconciliação e pelo alerta de ConfirmationFailed" },
        "x202_deadline_seconds": { "type": "integer", "minimum": 10, "maximum": 600, "x-category": "operational" },
        "supports_preauth":      { "type": "boolean", "default": false, "x-category": "operational" },
        "fallback_acquirer":     { "type": ["string", "null"], "pattern": "^[A-Z0-9_]{2,20}$", "x-category": "operational" }
      }
    },
    "environment_restriction": { "enum": ["ANY", "NON_PROD_ONLY"], "default": "ANY",
                                 "description": "SIMULADOR usa NON_PROD_ONLY (SPEC-040 §10)" }
  },
  "$defs": {
    "endpoint": {
      "type": "object", "additionalProperties": false,
      "required": ["host", "port"],
      "properties": {
        "host":            { "type": "string", "format": "hostname", "x-category": "structural" },
        "port":            { "type": "integer", "minimum": 1, "maximum": 65535, "x-category": "structural" },
        "tls":             { "type": "boolean", "default": true, "x-category": "structural" },
        "sni":             { "type": ["string", "null"], "format": "hostname", "x-category": "structural" },
        "client_cert_ref": { "type": ["string", "null"], "maxLength": 120, "x-category": "structural",
                             "description": "Referência a segredo no Vault (cert ACQUIRER_CLIENT emitido pelo Svalinn) — nunca o material em si" }
      }
    }
  }
}
```

**Exemplo de pacote válido (adquirente de teste):**

```json
{
  "acquirer_id": "SIMULADOR",
  "display_name": "Simulador (adquirente de teste)",
  "dialect": { "dialect_id": "simulador-1993", "iso_version": "1993", "private_fields_template": "tag92" },
  "connectivity": {
    "primary": { "host": "simulador.dev.svc", "port": 8583, "tls": false, "sni": null, "client_cert_ref": null },
    "socket_timeout_override_ms": { "card_present": 12000, "cnp": 30000, "transit": 5000 }
  },
  "pool": { "min_idle": 2, "max_active": 50, "max_wait_ms": 500, "idle_timeout_seconds": 300, "validation_interval_seconds": 30 },
  "circuit_breaker": { "failure_rate_threshold_pct": 50, "sliding_window_size": 20 },
  "behavior": { "on_missing_x202": "AUTO_REVERSAL", "x202_deadline_seconds": 90, "supports_preauth": true, "fallback_acquirer": null },
  "environment_restriction": "NON_PROD_ONLY"
}
```

### 7.5 Fluxo de distribuição assinada

1. **Canonicalização:** no `approve`, o Vanir serializa o `config` em JSON canônico (RFC 8785 / JCS — chaves ordenadas, sem espaços) e calcula `content_hash = SHA-256(config_canônico)`.
2. **Assinatura:** o Vanir envia `content_hash` ao Svalinn (`POST /api/v1/artifacts/sign`, cadeia da SPEC-032); o Svalinn devolve `signature` ES256 (P-256) sobre `"acquirer_config:" + acquirer_id + ":" + version + ":" + content_hash` e o `key_id` da chave de assinatura.
3. **Persistência imutável:** `acquirer_config_versions` grava `(config, content_hash, signature, key_id, status=ACTIVE)`; a versão anterior vira `SUPERSEDED`. Trigger bloqueia UPDATE de `config`/`content_hash`/`signature` após `STAGED`.
4. **Publicação:** evento `MasterDataChanged` (§7.2) no Kafka Global; se o Kafka estiver indisponível, entra na `kafka_fallback` do Vanir (drainer reprocessa ao reconectar — padrão v2).
5. **Invalidação e carga:** o Huginn consome o evento, faz `DEL txn:acq:{id}:current`; no próximo uso (ou imediatamente, por prefetch) carrega o pacote (L2 miss → PG local da réplica de contexto/Vanir).
6. **Verificação no Huginn:** (a) recanonicaliza e confere `content_hash`; (b) verifica `signature` com a chave pública do Svalinn (distribuída pela cadeia da SPEC-032, com `key_id`); (c) valida contra o JSON Schema embarcado; (d) confere `dialect_id` contra os dialetos empacotados na b8583. Qualquer falha → rejeita, mantém versão corrente, incrementa `huginn_acquirer_config_reject_total{reason}` (P1).
7. **Aplicação:** diff por categoria — campos `structural` alterados → novo pool criado, aquecido com `min_idle` conexões + X800, tráfego novo migra, pool antigo drena (aguarda in-flight, teto 30s) e fecha; somente campos `operational` → aplicação in-place (Resilience4j reconfig, limites de pool) preservando estado do circuit breaker.
8. **Ack/telemetria:** o gauge `huginn_acquirer_config_version{acquirer, cell}` publica a versão aplicada; o dashboard do catálogo detecta drift entre Cells (> 5 min → P1).

## 8. Modelo de Dados

Vanir (PostgreSQL Global):

```sql
CREATE TABLE acquirers (
    acquirer_id     VARCHAR(20) PRIMARY KEY,
    display_name    VARCHAR(60) NOT NULL,
    status          VARCHAR(12) NOT NULL DEFAULT 'DRAFT'
        CHECK (status IN ('DRAFT','STAGED','ACTIVE','SUSPENDED','RETIRED')),
    current_version VARCHAR(20),               -- semver da versão ACTIVE
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE acquirer_config_versions (
    acquirer_id     VARCHAR(20) NOT NULL REFERENCES acquirers (acquirer_id),
    version         VARCHAR(20) NOT NULL,      -- semver
    config          JSONB       NOT NULL,      -- pacote conforme JSON Schema §7.4
    content_hash    CHAR(64)    NOT NULL,      -- SHA-256 do config canônico (JCS)
    signature       TEXT,                      -- ES256 (Svalinn); NULL até approve
    key_id          VARCHAR(64),               -- chave de assinatura (rotação SPEC-032)
    status          VARCHAR(12) NOT NULL DEFAULT 'DRAFT'
        CHECK (status IN ('DRAFT','STAGED','ACTIVE','SUPERSEDED','ROLLED_BACK','REJECTED')),
    created_by      VARCHAR(120) NOT NULL,
    approved_by     VARCHAR(120),
    justification   TEXT,
    rollback_of     VARCHAR(20),               -- versão de origem quando criada por rollback
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    approved_at     TIMESTAMPTZ,
    PRIMARY KEY (acquirer_id, version),
    CHECK (approved_by IS NULL OR approved_by <> created_by)   -- segregação de funções
);
CREATE UNIQUE INDEX uq_acquirer_active_version
    ON acquirer_config_versions (acquirer_id) WHERE status = 'ACTIVE';
CREATE INDEX idx_acquirer_versions_status ON acquirer_config_versions (acquirer_id, status, created_at);

-- Imutabilidade: trigger bloqueia UPDATE em config/content_hash/signature após STAGED
CREATE OR REPLACE FUNCTION forbid_staged_mutation() RETURNS trigger AS $$
BEGIN
    IF OLD.status <> 'DRAFT'
       AND (NEW.config IS DISTINCT FROM OLD.config
            OR NEW.content_hash IS DISTINCT FROM OLD.content_hash
            OR NEW.signature IS DISTINCT FROM OLD.signature) THEN
        RAISE EXCEPTION 'acquirer_config_versions é imutável após STAGED';
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;
CREATE TRIGGER trg_acquirer_version_immutable
    BEFORE UPDATE ON acquirer_config_versions
    FOR EACH ROW EXECUTE FUNCTION forbid_staged_mutation();

-- Trilha de auditoria (append-only, padrão de master data do Vanir)
CREATE TABLE acquirer_config_audit (
    audit_id        BIGSERIAL PRIMARY KEY,
    acquirer_id     VARCHAR(20) NOT NULL REFERENCES acquirers (acquirer_id),
    version         VARCHAR(20),
    action          VARCHAR(20) NOT NULL
        CHECK (action IN ('CREATE','UPDATE_DRAFT','STAGE','APPROVE','ROLLBACK','SUSPEND','RETIRE')),
    actor           VARCHAR(120) NOT NULL,
    field_diff      JSONB,                     -- {campo: {old, new}}
    justification   TEXT,
    occurred_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_acquirer_audit ON acquirer_config_audit (acquirer_id, occurred_at DESC);
```

No Huginn, nada persiste além do cache L2 — a Cell consulta o PG local apenas como réplica do contexto já distribuído. Retenção da auditoria: 5 anos.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- Propagação de nova versão (approve → aplicada em todas as Cells do Stamp) em **< 60s (p95)**; drift entre Cells detectado em ≤ 5 min.
- Hot reload sem perda: **zero transações falhas atribuíveis à troca de pool** (drenagem do pool antigo espera transações in-flight, teto de 30s); validado no caso GA-008 com 50 transações em voo.
- Verificação de assinatura/schema fora do hot path (na carga do pacote): custo por transação = lookup L2 (< 1ms); verificação completa < 50ms por pacote.
- API do catálogo (Vanir): p95 < 300ms; `stage` com dry-run de dialeto < 2s.

## 10. Segurança

- **Cadeia de confiança:** pacote assinado ES256 pelo Svalinn (SPEC-032); Huginn com pacote inválido mantém versão anterior e alerta — mitiga adulteração de endpoint (redirecionar tráfego financeiro para host malicioso é o risco número um deste catálogo; referenciar modelo de ameaças da SPEC-004). Verificação usa `key_id` para suportar rotação de chave sem janela de rejeição.
- **Segregação de funções:** autor ≠ aprovador (CHECK no banco + validação na API, herdado da matriz de autorização do Mimir); alteração de endpoint/dialeto sempre é "alto impacto" (exige `STAGED` + aprovação).
- Credenciais/certificados TLS de conexão com adquirente **não** ficam no pacote: apenas `client_cert_ref` apontando para segredos no Vault (Svalinn emite os certs `ACQUIRER_CLIENT`).
- `environment_restriction: NON_PROD_ONLY` impede o `SIMULADOR` em Stamps produtivos (regra de validação no approve — SPEC-040 §10).
- LGPD/PCI: o pacote não contém dado pessoal nem de cartão.

## 11. Observabilidade

- Métricas: `vanir_acquirer_config_versions_total{acquirer, status}`, `huginn_acquirer_config_version{acquirer, cell}` (gauge com versão aplicada — divergência entre pods > 5 min → alerta P1), `huginn_acquirer_config_reject_total{reason="signature|schema|dialect|hash"}` (sempre P1), `huginn_acquirer_pool_reload_total{acquirer, result}`, `huginn_acquirer_pool_reload_duration_seconds`.
- Logs de auditoria do Vanir com diff estruturado (`acquirer_config_audit.field_diff`); trace da propagação (approve → Kafka → aplicação) correlacionado por `content_hash`.
- Dashboard "Catálogo de Adquirentes": versão ativa por Cell, drift, últimas alterações e aprovadores, taxa de rejeição de pacote.

## 12. Critérios de Aceite

```gherkin
Cenário: Nova adquirente sem deploy (GA-001)
  Dado o catálogo sem a adquirente "NOVA_ADQ"
  Quando cadastro "NOVA_ADQ" com dialeto "simulador-1993", endpoints e parâmetros de pool
  E a versão é staged, aprovada por um segundo operador e assinada pelo Svalinn
  Então o Huginn cria e aquece o pool da nova adquirente em todas as Cells em menos de 60 segundos
  E uma Routing Rule apontando para "NOVA_ADQ" passa a rotear transações com sucesso
  E nenhum deploy do Huginn ocorreu

Cenário: Troca de dialeto em runtime validada no simulador (GA-002)
  Dado o adquirente SIMULADOR ativo com dialeto ISO 1993
  Quando publico uma versão com dialeto "simulador-1987" e ela é aprovada
  Então após a invalidação via MasterDataChanged o Huginn passa a enviar 0200 em vez de 1200
  E a suíte da SPEC-040 permanece verde na variante 1987

Cenário: Pacote com assinatura inválida é rejeitado (GA-003)
  Dado uma versão de configuração cujo conteúdo foi adulterado após a assinatura
  Quando o Huginn tenta carregar o pacote
  Então o content_hash recanonicalizado diverge e o pacote é rejeitado
  E a versão anterior permanece ativa
  E a métrica huginn_acquirer_config_reject_total{reason="signature"} dispara alerta P1

Cenário: Pacote fora do schema é barrado no stage (GA-004)
  Dado um DRAFT com pool.max_active = 5000 (acima do máximo do schema)
  Quando executo POST .../versions/{v}/stage
  Então recebo 400 SCHEMA_VALIDATION_FAILED com o caminho do campo inválido
  E a versão permanece DRAFT

Cenário: Auto-aprovação proibida (GA-005)
  Dado uma versão STAGED criada pelo operador A
  Quando o próprio operador A executa o approve
  Então recebo 403 SELF_APPROVAL_FORBIDDEN
  E a trilha de auditoria registra a tentativa

Cenário: Rollback de parâmetros (GA-006)
  Dado a versão 1.4.0 ativa causando esgotamento de pool (max_active mal dimensionado)
  Quando executo POST /api/v1/acquirers/CIELO/rollback com to_version 1.3.0
  Então uma nova versão 1.4.1 com o conteúdo de 1.3.0 (rollback_of=1.3.0) é assinada e propagada
  E todas as Cells reportam a versão de rollback aplicada em menos de 60 segundos

Cenário: Comportamento sem X202 configurado por adquirente (GA-007)
  Dado um adquirente com on_missing_x202 = AUTO_REVERSAL
  Quando uma X202 excede o x202_deadline_seconds após esgotar os retries
  Então o evento ConfirmationFailed é publicado em bifrost.reconciliation classificado como "auto_reversal_expected"
  E a reconciliação trata a transação como desfeita pela adquirente

Cenário: Hot reload sem derrubar transações em voo (GA-008)
  Dado 50 transações em andamento na adquirente SIMULADOR
  Quando uma versão com novo endpoint (campo structural) é aplicada
  Então as transações em voo completam no pool antigo (drenagem, teto 30s)
  E as novas transações usam o pool novo já aquecido via X800
  E nenhuma transação falha por causa da troca

Cenário: Mudança operacional preserva o circuit breaker (GA-009)
  Dado o circuit breaker da adquirente em HALF_OPEN
  Quando uma versão alterando apenas failure_rate_threshold_pct é aplicada
  Então o pool não é recriado e o estado HALF_OPEN é preservado
  E o novo threshold vale para as próximas medições

Cenário: Fail-safe com control plane indisponível (GA-010)
  Dado Kafka e Vanir indisponíveis
  Quando um pod do Huginn reinicia
  Então ele carrega a última versão válida do pacote a partir do PG local da Cell
  E só aceita tráfego após o warmup do pool com essa configuração
  E ao restabelecer o Kafka, o evento pendente (via kafka_fallback do Vanir) atualiza a versão normalmente
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | Verificação |
| :-- | :-- | :-- | :-- |
| **S1 — Catálogo e versões** | DDL (§8), API CRUD/versões no Vanir, JSON Schema §7.4 validado no stage (com dry-run de dialeto), trilha `acquirer_config_audit` — sem distribuição | M | GA-004/GA-005 verdes; imutabilidade pós-STAGED coberta por teste |
| **S2 — Assinatura e distribuição** | Canonicalização JCS + assinatura via Svalinn + evento `MasterDataChanged` + carga/verificação no Huginn (hash, assinatura, schema, dialeto) com fail-safe | G | GA-003 verde; pacote válido aplicado no dev env em < 60s |
| **S3 — Hot reload** | Diff structural/operational, recriação de pool com warmup X800 + drenagem, aplicação in-place de CB, telemetria de versão por Cell | G | GA-008/GA-009 verdes com 50 transações em voo |
| **S4 — Governança e comportamento** | Ciclo STAGED/approve com segregação de funções, rollback, `on_missing_x202` integrado à reconciliação e ao alerta de `ConfirmationFailed` | M | GA-001/GA-006/GA-007 verdes |
| **S5 — Prova e migração** | E2e com o simulador (troca de dialeto 1993↔1987 em runtime, GA-002) integrada ao pipeline da SPEC-040; migração da configuração estática atual do Huginn para o catálogo; GA-010 (boot fail-safe) | M | suíte SPEC-040 verde nas duas variantes acionadas via catálogo; configuração estática removida |

- **DoR (verificável):** SPEC-012 com dialetos carregáveis por `dialect_id` (`simulador-1993`/`simulador-1987` disponíveis); SPEC-032 com endpoint de assinatura de artefatos operante no dev env; SPEC-040 no CI; JSON Schema §7.4 revisado e aprovado pelo time do Huginn (issue fechada).
- **DoD (verificável):** GA-001..GA-010 verdes no CI; configuração estática de adquirente removida do `huginn-core` (grep vazio por parâmetros hardcoded); runbook de onboarding de adquirente publicado; docs Vanir/Huginn/Svalinn atualizados.

## 14. Referências

- Fontes legadas transformadas: [`v1/Mimir/docs/ARCHITECTURE-OVERVIEW.md`](../../v1/Mimir/docs/ARCHITECTURE-OVERVIEW.md) (ciclo de mandates STAGED→APPROVED→APPLIED §6.3, auditoria, distribuição assinada, matriz de autorização), [`v1/Mimir/docs/components/mimir-core.md`](../../v1/Mimir/docs/components/mimir-core.md) (herança de configuração e versionamento), [`v1/Mimir/docs/components/mimir-api.md`](../../v1/Mimir/docs/components/mimir-api.md) (distribuição por versão/delta, pacote + signature), [`v1/Mimir/docs/components/mimir-controller.md`](../../v1/Mimir/docs/components/mimir-controller.md) (idempotência de ingestão, segredos no Vault).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (§2.1 nota sobre ausência de X202, §3.1 timeout override, §3.10 pool, §3.11 circuit breaker, §3.12 cache L2), [`v2/services/vanir.md`](../../v2/services/vanir.md) (padrão de master data + `MasterDataChanged` + `kafka_fallback`), [`v2/services/svalinn.md`](../../v2/services/svalinn.md) (assinatura de artefatos ES256), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Referências v3: [`v3/referencias/dialeto-cielo/`](../referencias/dialeto-cielo/) (primeiro dialeto real candidato), [`v3/referencias/iso8583/`](../referencias/iso8583/).
