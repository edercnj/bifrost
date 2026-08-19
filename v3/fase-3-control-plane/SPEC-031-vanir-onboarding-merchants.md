---
id: SPEC-031
title: "Vanir — Onboarding de Merchants (PJ/PF) com Validação Receita Federal"
phase: 3
services: [vanir, tools]
depends_on: [SPEC-030, SPEC-002]
status: proposed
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

- **Problema:** sem onboarding especificado não há como criar merchants, gerar ActivationCodes ([SPEC-030](SPEC-030-svalinn-pki-componentes.md)) nem alimentar a topologia consumida pelo Heimdall. O fluxo v1 existe, mas amarrado a RabbitMQ/YugabyteDB/Yggdrasil — precisa ser re-especificado para a stack v2.
- **Beneficiários:** parceiros/ERPs (API de cadastro), operadores de backoffice, compliance (KYB/KYC auditável), merchants (ativação rápida).
- **Métrica de sucesso:** onboarding PJ completo (cadastro → ACTIVE com Home Stamp) em < 5 min P95 quando o broker responde; zero merchants ACTIVE sem validação KYB registrada.

## 3. Escopo

- Endpoints REST `POST /api/v1/merchants/onboarding/pj` e `/pf` com validação síncrona (JSON Schema, dígitos verificadores de CNPJ/CPF, idade ≥ 18) e resposta `202 Accepted` + `command_id`.
- Processamento assíncrono no Vanir Core: deduplicação por idempotência, consulta ao broker da Receita Federal (CNPJ, situação cadastral, quadro de sócios — QSA), decisão APROVADO/REJEITADO.
- Máquina de estados do onboarding e do merchant (Pending → Active → Suspended → Closed, alinhada ao [v2](../../v2/services/vanir.md)) com compensações.
- Integração com Placement: decisão de Home Stamp consultando capacidade do Sindri; publicação de `HomeAssigned` no Kafka Global.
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
| Serviço/Infra v2 | Kafka Global (KRaft) | Eventos `bifrost.masterdata.*` e `bifrost.topology.*`. |
| Serviço/Infra v2 | [Sindri](../../v2/services/sindri.md) | Consulta de capacidade para Placement (dependência soft, degradável). |
| Externo | Broker Receita Federal | Consulta CNPJ/QSA (KYB) e CPF (KYC). |

## 6. Arquitetura e Design

O v1 usava API → RabbitMQ (command bus) → Core worker. Na stack v2 o comando é persistido em PostgreSQL (tabela `onboarding_requests`) e processado por workers do próprio Vanir Core — sem broker de comandos; o Kafka é reservado a **eventos de domínio** publicados após a escrita no PG (padrão Kafka publish + fallback do [v2](../../v2/services/vanir.md)). A resposta continua `202 Accepted` (Command Pattern preservado).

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

O Heimdall consome `HomeAssigned` de `bifrost.topology.*` e atualiza o cache de topologia (passo 4 do fluxo 11.2). A criação/reutilização de Cell é reação do Brokkr ([SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md)).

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

**Compensações:**

| Falha | Compensação |
| :-- | :-- |
| Broker RF fora do ar | Retry com backoff (1m→32m); após 6 falhas, `MANUAL_REVIEW` + alerta P2. Nenhum merchant criado. |
| Falha ao publicar no Kafka | Evento gravado em `kafka_fallback`; drainer reprocessa (garantia do padrão v2 — nunca bloqueia o onboarding). |
| Placement sem Sindri | Decisão com snapshot local do catálogo de Stamps (cache TTL 5 min, herdado do v1); reconciliação posterior. |
| Merchant criado mas `HomeAssigned` não publicado | Job de reconciliação varre merchants ACTIVE sem evento confirmado e republica (idempotente por `event_id`). |
| Duplicidade de request (mesmo CNPJ em voo) | `idempotency_key = hash(document + tipo)`; segunda request retorna o `command_id` original (200). |

O ciclo de vida do **merchant** após COMPLETED segue a state machine do [v2](../../v2/services/vanir.md) (Pending → Active → Suspended → Closed); suspensão dispara Bulk Revocation no Svalinn via evento `MerchantSuspended`.

## 7. Contratos

- **REST (OpenAPI 3.0):**

| Endpoint | Método | Descrição |
| :-- | :-- | :-- |
| `/api/v1/merchants/onboarding/pj` | POST | Body: `{cnpj, trade_name, legal_name, address, contacts[], bank_account, mcc, requested_products}`. Retorna `202 {command_id, status}`. |
| `/api/v1/merchants/onboarding/pf` | POST | Body: `{cpf, full_name, birth_date, address, contacts[], bank_account, mcc}`. Retorna `202 {command_id, status}`. |
| `/api/v1/merchants/onboarding/{command_id}` | GET | Status do onboarding (estado da máquina + motivo de rejeição, se houver). |
| `/api/v1/merchants/{id}` | GET/PUT | Consulta/gestão do merchant (conforme [v2](../../v2/services/vanir.md)). |
| `/api/v1/merchants/{id}/activation-codes` | POST | Gera ActivationCode assinado Ed25519 (`{merchant_id, device_type, expires_at, nonce}` — TTL 72h) para a [SPEC-030](SPEC-030-svalinn-pki-componentes.md). |
| `/api/v1/topology/merchants/{id}/placement` | GET | Home Stamp + Spare atribuídos. |

- **Eventos Kafka (AsyncAPI):**

| Tópico | Chave | Evento | Payload (resumo) |
| :-- | :-- | :-- | :-- |
| `bifrost.masterdata.changes` | `merchant_id` | `MerchantCreated` | `{merchant_id, document_type, mcc, status, home_stamp}` |
| `bifrost.masterdata.changes` | `merchant_id` | `MerchantRejected` | `{command_id, reason_code}` (sem dados pessoais) |
| `bifrost.masterdata.changes` | `merchant_id` | `MerchantSuspended`, `MerchantUpdated` | conforme [v2](../../v2/services/vanir.md) |
| `bifrost.topology.placements` | `merchant_id` | `HomeAssigned` | `{merchant_id, home_stamp, spare_stamps[], decided_at, rule_id}` |

  Envelope comum: `event_id` (UUID), `event_type`, `timestamp`, `trace_id`. Consumidores: Heimdall (topologia), Svalinn (validação/revogação), Brokkr (gatilho de Cell), Reporting DB.

- **ISO 8583:** N/A — onboarding é fluxo administrativo.

## 8. Modelo de Dados

PostgreSQL 16 (PostgreSQL Global), schema `vanir`. Modelo de domínio herdado do v1 (Corporation → Merchant → Store → Terminal) reduzido ao essencial desta entrega:

```sql
CREATE TABLE onboarding_requests (
    command_id      UUID PRIMARY KEY,
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    kind            VARCHAR(2) NOT NULL,            -- PJ | PF
    payload         JSONB NOT NULL,                 -- dados cadastrais (criptografia em nível de coluna p/ documentos)
    state           VARCHAR(20) NOT NULL,           -- RECEIVED..COMPLETED (máquina §6.3)
    reason_code     VARCHAR(40),
    attempts        SMALLINT NOT NULL DEFAULT 0,
    merchant_id     UUID,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE merchants (
    id              UUID PRIMARY KEY,
    document        VARCHAR(14) NOT NULL UNIQUE,    -- CNPJ ou CPF (validado)
    document_type   VARCHAR(4) NOT NULL,            -- CNPJ | CPF
    trade_name      VARCHAR(120) NOT NULL,
    legal_name      VARCHAR(160),
    mcc             VARCHAR(4) NOT NULL REFERENCES mcc_codes(mcc_code),
    status          VARCHAR(12) NOT NULL,           -- PENDING | ACTIVE | SUSPENDED | CLOSED
    home_stamp      VARCHAR(36),
    spare_stamps    JSONB NOT NULL DEFAULT '[]',
    kyb_snapshot    JSONB,                          -- resultado da RF (situação, data, protocolo)
    limits          JSONB NOT NULL,                 -- max_amount, max_installments...
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE merchant_partners (                    -- sócios (QSA) — dado pessoal, LGPD
    id              UUID PRIMARY KEY,
    merchant_id     UUID NOT NULL REFERENCES merchants(id),
    name            VARCHAR(160) NOT NULL,
    document_masked VARCHAR(14) NOT NULL,           -- CPF mascarado (***XXX***-YY)
    role            VARCHAR(40),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE devices (
    id              UUID PRIMARY KEY,
    merchant_id     UUID NOT NULL REFERENCES merchants(id),
    serial_number   VARCHAR(64),
    type            VARCHAR(20) NOT NULL,           -- SMARTPOS | SMARTPHONE | PINPAD
    status          VARCHAR(12) NOT NULL,           -- PENDING | ACTIVE | REVOKED
    cert_serial     VARCHAR(128),                   -- preenchido pela ativação (SPEC-030)
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE vanir_audit_log (                      -- append-only, mesma disciplina do svalinn_audit_log
    id BIGSERIAL PRIMARY KEY, actor JSONB NOT NULL, action VARCHAR(60) NOT NULL,
    target JSONB NOT NULL, changes JSONB, trace_id VARCHAR(64),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**Retenção:** `onboarding_requests` REJECTED/COMPLETED expurgadas após 180 dias (payload anonimizado após 30); `vanir_audit_log` particionada por mês, 5 anos.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Disponibilidade da API de onboarding | 99.9% / 30 dias |
| Latência `POST /onboarding/*` (P99) | < 500ms (validação síncrona apenas) |
| Onboarding completo com broker saudável (P95) | < 5 min |
| Propagação `HomeAssigned` → Heimdall (P99) | < 5s |
| Vazão de processamento | ≥ 50 onboardings/min por worker |

## 10. Segurança

- **mTLS** para parceiros (certificado de integração) ou OIDC/Keycloak para o Portal ([SPEC-034](SPEC-034-bff-portal-operacional.md)); referenciar modelo de ameaças da SPEC-004.
- **LGPD (dados de sócios/documentos):**
  - Base legal: execução de contrato + obrigação legal (KYB/KYC — Circular Bacen). Registrar finalidade no RoPA.
  - Minimização: QSA armazena somente nome, CPF **mascarado** e papel; o retorno bruto do broker não é persistido além do `kyb_snapshot` (sem dados excedentes).
  - Criptografia em coluna (pgcrypto/KMS) para `payload` de `onboarding_requests`; TLS 1.3 com o broker.
  - Direitos do titular: endpoint interno de anonimização de merchant CLOSED (retém apenas o mínimo legal por 5 anos).
  - Eventos Kafka **não** carregam dados pessoais de sócios — apenas identificadores.
- **Segregação:** credenciais do broker RF no Vault; rate limit por parceiro (100 req/s, herdado do v1).

## 11. Observabilidade

- **Métricas:** `vanir_onboarding_requests_total{kind,result}`, `vanir_onboarding_duration_seconds` (histograma por estado), `vanir_kyb_broker_latency_ms`, `vanir_kyb_broker_errors_total`, `vanir_placement_decisions_total{rule_id,result}`, `vanir_manual_review_backlog`, `vanir_kafka_fallback_pending`.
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
  E os eventos MerchantCreated e HomeAssigned são publicados no Kafka Global

Cenário: Onboarding PJ rejeitado por CNPJ inapto
  Dado um CNPJ com situação cadastral "INAPTA" no broker da Receita Federal
  Quando o worker processa a solicitação
  Então o estado final é REJECTED com reason_code CNPJ_INAPTO
  E nenhum merchant ACTIVE é criado
  E o evento MerchantRejected é publicado sem dados pessoais no payload

Cenário: Onboarding PF rejeitado por menoridade
  Dado um payload PF cujo birth_date indica idade menor que 18 anos
  Quando o parceiro envia POST /api/v1/merchants/onboarding/pf
  Então a resposta é 400 com Problem Details de regra de negócio
  E nenhuma solicitação é enfileirada

Cenário: Idempotência de solicitação duplicada
  Dado um onboarding em andamento para o CNPJ "12345678000199"
  Quando o parceiro reenvia a mesma solicitação
  Então a resposta retorna o command_id original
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
```

## 13. Plano de Entrega

1. **Fatia 1 — API + persistência:** endpoints PJ/PF, validações síncronas, `onboarding_requests`, consulta de status.
2. **Fatia 2 — Worker KYB/KYC:** integração com broker RF (com stub para dev), máquina de estados, retries e `MANUAL_REVIEW`.
3. **Fatia 3 — Merchant + eventos:** criação de merchant/sócios/limites, `MerchantCreated`/`MerchantRejected`, kafka_fallback.
4. **Fatia 4 — Placement:** consulta ao Sindri, cache local de capacidade, `HomeAssigned`, job de reconciliação.
5. **Fatia 5 — ActivationCode:** geração assinada Ed25519 + entrega via backoffice (fecha o elo com a SPEC-030).

- **DoR:** SPEC-002 (golden template) disponível; contrato do broker RF acordado (sandbox); chave Ed25519 provisionada no Vault.
- **DoD:** cenários Gherkin automatizados (broker mockado); fluxo 11.2 passos 1–2 e 4 demonstrado ponta a ponta em staging; revisão LGPD aprovada; OpenAPI publicada.

## 14. Referências

- **Fontes v1:** `v1/Vanir/docs/flows.md` (fluxos 1.1, 1.2 e compensações) · `v1/Vanir/docs/ARCHITECTURE-OVERVIEW.md` (modelo de domínio, state machine, RBAC) · `v1/Vanir/docs/components/vanir-core.md`, `vanir-api.md`, `vanir-controller.md`.
- **Documentos v2:** [`v2/services/vanir.md`](../../v2/services/vanir.md) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.2) · [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
