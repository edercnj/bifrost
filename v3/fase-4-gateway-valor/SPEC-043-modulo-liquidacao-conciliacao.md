---
id: SPEC-043
title: "Módulo de Liquidação e Conciliação (Reporting Plane)"
phase: 4
services: [tools]
depends_on: [SPEC-040]
status: future
sources:
  - v1/Forseti/docs/ARCHITECTURE-OVERVIEW.md
  - v1/Forseti/docs/components/forseti-core.md
  - v1/Forseti/docs/components/forseti-controller.md
  - v1/Forseti/docs/components/forseti-api.md
v2_refs:
  - v2/services/huginn.md
  - v2/02-padroes-globais.md
---

# SPEC-043 — Módulo de Liquidação e Conciliação (Reporting Plane)

> **Aviso de escopo arquitetural:** esta spec **não ressuscita o serviço Forseti**. O v2 (release 5.2.0 do SAD) removeu deliberadamente settlement do gateway — o Huginn é gateway puro, sem estado `SETTLED` (nota da [§2.1](../../v2/services/huginn.md)). O que se propõe aqui é transformar as **capacidades documentais** do extinto Forseti (conciliação vendido×pago, CNAB 240/400, ISO 20022, agenda de recebíveis) em um **módulo satélite do Reporting Plane** no Stamp-MGMT, com **zero dependência no hot path**. A eventual promoção deste módulo a serviço próprio será objeto de uma ADR quando (e se) for priorizada — por isso o `status: future`. O detalhamento abaixo existe para que a priorização futura parta de uma spec executável, não de um esboço.

## 1. Objetivo

Especificar um módulo de **conciliação e visão de liquidação** que consome os eventos transacionais do Kafka Global no Stamp-MGMT (tópico `bifrost.payments.transactions`), cruza o que foi **vendido** (CONFIRMED/REFUNDED no gateway) com o que foi **pago** pelas adquirentes (arquivos CNAB 240/400 e extratos ISO 20022), gera a agenda de recebíveis dos merchants e relatórios de divergência. Roda inteiramente sobre o PostgreSQL Reporting — nunca sobre os bancos das Cells.

## 2. Valor de Negócio

- **Problema:** o Bifrost confirma transações mas é cego ao pós-venda: não sabe se a adquirente pagou o merchant, quanto, quando, nem se os valores batem. Divergências (transação confirmada não liquidada, valor pago diferente do esperado, chargeback) só aparecem quando o merchant reclama.
- **Beneficiários:** time financeiro (conciliação diária automatizada), merchants (agenda de recebíveis consultável), operação (divergências viram fila trabalhável, não incidente), auditoria (trilha vendido×pago).
- **Métrica de sucesso:** ≥ 99,5% das transações CONFIRMED conciliadas automaticamente contra arquivos de adquirente em D+1 do arquivo; divergências abertas com valor e causa classificada em < 24h; 100% dos arquivos ingeridos com trilha (checksum + bruto no object storage).

## 3. Escopo

- **Ingestão de eventos transacionais:** consumer Kafka (3.7 KRaft, consumer group `recon-ingest`) do tópico **`bifrost.payments.transactions`** (outbox do Huginn, key = `idempotency_key`), materializando no PostgreSQL Reporting uma projeção `settled_view` por transação (idempotente por `idempotency_key`, tolerante a reordenação e aos novos estados das SPEC-041/042: `PARTIALLY_APPROVED`, `CAPTURE_EXPIRED`, `PRE_AUTH_CANCELLED` etc.).
- **Ingestão de arquivos de adquirente:** parsers de **CNAB 240** (preferencial, FEBRABAN — layouts na seção 7.4) e **CNAB 400** (legado), além de **ISO 20022** (`camt.052/053` para extratos, `pain.002` para status) — arquivos depositados via SFTP/upload em object storage do Stamp-MGMT e registrados como `recon_batch` (checksum SHA-256, idempotência por arquivo).
- **Motor de conciliação vendido×pago:** matching por chave composta (`nsu_acquirer` → RRN/NSU do arquivo; tie-breakers: data da transação ± 1 dia e valor), com classificação de resultado: `MATCHED`, `AMOUNT_MISMATCH`, `MISSING_EXTERNAL` (vendido e não pago), `MISSING_INTERNAL` (pago e não vendido — "transação fantasma"), `DUPLICATE`.
- **Agenda de recebíveis:** cálculo de D+N por adquirente/produto/parcela (regras cadastradas no módulo, versionadas em `receivable_rules`, com calendário de dias úteis), com visão consolidada por merchant/data (`receivables_schedule`) e baixa automática quando o arquivo confirma o pagamento.
- **Relatórios de divergência:** fila operacional (API REST + export CSV) com aging, valor em aberto e resolução manual auditada (`OPEN → INVESTIGATING → RESOLVED/WRITTEN_OFF`).
- **Operação como módulo do Reporting Plane (Stamp-MGMT):** jobs batch (Quarkus `@Scheduled`) com lock distribuído (tabela `recon_job_lock`) e checkpointing por chunk de 10k registros (herança do desenho do `forseti-controller`), reprocessamento idempotente de arquivo (checksum já processado → batch `DUPLICATE`, nada muda).

## 4. Fora de Escopo

- **Liquidação ativa (payout):** geração de remessa CNAB para pagar merchants, antecipação de recebíveis, split de facilitador e ledger double-entry completo — capacidades do extinto Forseti que **não** entram; exigiriam o módulo virar serviço financeiro regulado (ADR futura).
- **Chargeback/disputas como workflow:** apenas a *detecção* via arquivo entra (classificada como divergência); a gestão da disputa fica fora.
- **Clearing de bandeira (IPM/BaseII):** somente arquivos de **adquirente**; o Bifrost não participa do clearing de bandeira.
- **Qualquer acoplamento ao hot path:** nenhuma chamada síncrona do Huginn a este módulo, nunca.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-040 | Fluxo transacional homologado gera os eventos que alimentam a projeção (inclusive em ambiente de teste, via simulador) |
| Serviço/Infra v2 | Kafka Global (KRaft) | Consumo de `bifrost.payments.transactions` — única interface com o plano transacional |
| Serviço/Infra v2 | PostgreSQL Reporting (Stamp-MGMT) | Storage do módulo (projeções, batches, divergências) |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Cadastro de merchants/adquirentes para enriquecimento das projeções |
| Serviço/Infra v2 | Object storage do Stamp-MGMT | Guarda dos arquivos brutos (CNAB/ISO 20022) para auditoria e replay |

## 6. Arquitetura e Design

```mermaid
flowchart TD
    subgraph Cells["Cells (hot path — intocado)"]
        HUG["Huginn\npayment_events (outbox)"]
    end
    HUG -- "bifrost.payments.transactions" --> KAFKA[("Kafka Global\nKRaft")]

    subgraph MGMT["Stamp-MGMT — Reporting Plane"]
        ING["Ingest Consumer\n(projeção settled_view)"]
        FILES["File Ingester\nCNAB 240/400, ISO 20022"]
        MATCH["Recon Engine\n(vendido × pago)"]
        SCHED["Agenda D+N\nreceivables_schedule"]
        API["Recon API (REST)\nrelatórios + fila de divergência"]
        PGR[("PostgreSQL Reporting\n(16, particionado)")]
        OBJ[("Object storage\narquivos brutos")]
    end

    KAFKA --> ING --> PGR
    OBJ --> FILES --> PGR
    PGR --> MATCH --> PGR
    ING --> SCHED --> PGR
    PGR --> API
    MATCH -- "DivergenceDetected" --> KAFKA2[("bifrost.reconciliation")]
```

Decisões de design:

- **Read-only em relação ao transacional:** a fonte de verdade do que foi vendido é o log `payment_events`; o módulo só projeta e cruza — nunca escreve de volta nas Cells.
- **Herança seletiva do Forseti:** ficam o motor de matching (fluxo de reconciliação diária), o desenho de jobs com lock/checkpoint e a disciplina de idempotência por arquivo; caem YugabyteDB→PostgreSQL 16, RabbitMQ→Kafka, gRPC→REST, MinIO→object storage gerenciado do Stamp-MGMT.
- **Divergência é dado de primeira classe:** cada mismatch vira registro com ciclo de vida (`OPEN → INVESTIGATING → RESOLVED/WRITTEN_OFF`), nunca log perdido; eventos publicados em `bifrost.reconciliation` para alertas e integrações.
- **Ordem de matching determinística:** (1) `nsu_acquirer` exato; (2) fallback RRN + valor + data ± 1 dia; (3) sem match → aging. Empate em (2) com mais de um candidato → divergência `DUPLICATE` (nunca escolha arbitrária).
- **Consumo com offset commit pós-persistência:** at-least-once + UPSERT idempotente por `idempotency_key` = efeito exactly-once na projeção.

## 7. Contratos

### 7.1 REST (interno/backoffice, mTLS)

| Endpoint | Método | Descrição | Códigos |
| :-- | :-- | :-- | :-- |
| `/api/v1/recon/batches` | GET | Lista batches (`?acquirer=&type=&status=&from=&to=&page=`) | 200 |
| `/api/v1/recon/batches/{id}` | GET | Status de processamento de um arquivo | 200, 404 |
| `/api/v1/recon/divergences` | GET | Fila de divergências (`?status=&type=&acquirer=&aging_days_gte=&page=`) | 200 |
| `/api/v1/recon/divergences/{id}` | PUT | Resolução manual (auditada, exige `resolution_note`) | 200, 400 `INVALID_STATE_TRANSITION`, 403 (RBAC), 404 |
| `/api/v1/receivables/{merchant_id}` | GET | Agenda consolidada (`?from=&to=&status=`) | 200, 404 |
| `/api/v1/recon/divergences/export` | GET | Export CSV (assíncrono acima de 50k linhas) | 200, 202 |

**Exemplo — `GET /api/v1/recon/divergences?status=OPEN&type=AMOUNT_MISMATCH`:**

```json
{
  "items": [
    {
      "divergence_id": "d5a3d2e0-1111-4222-8333-000000000001",
      "type": "AMOUNT_MISMATCH",
      "status": "OPEN",
      "idempotency_key": "7f9b2c3e-9a1f-4c1e-b2aa-1f4d1c9e0001",
      "recon_batch_id": "b2f4c6a8-2222-4333-9444-000000000009",
      "acquirer_id": "CIELO",
      "merchant_id": "MER-0001",
      "internal_amount_cents": 10000,
      "external_amount_cents": 9800,
      "delta_cents": 200,
      "opened_at": "2026-08-20T06:12:00Z",
      "aging_days": 3
    }
  ],
  "page": 1,
  "total": 42
}
```

**Exemplo — `PUT /api/v1/recon/divergences/{id}`:**

```json
{
  "status": "RESOLVED",
  "resolution": "FEE_DIFFERENCE_ACCEPTED",
  "resolution_note": "Delta corresponde à taxa de antecipação contratual — JIRA FIN-1234"
}
```

**Exemplo — `GET /api/v1/receivables/MER-0001?from=2026-08-20&to=2026-08-27`:**

```json
{
  "merchant_id": "MER-0001",
  "entries": [
    {
      "expected_date": "2026-08-21",
      "acquirer_id": "CIELO",
      "product": "credit",
      "installment_number": 1,
      "gross_amount_cents": 250000,
      "estimated_fee_cents": 5000,
      "net_amount_cents": 245000,
      "status": "PENDING",
      "transaction_count": 31
    }
  ],
  "totals": { "gross": 250000, "estimated_fees": 5000, "net": 245000 }
}
```

### 7.2 Eventos Kafka (nomes canônicos)

| Tópico | Papel | Chave | Evento |
| :-- | :-- | :-- | :-- |
| `bifrost.payments.transactions` | **consome** (consumer group `recon-ingest`) | `idempotency_key` | `PaymentEvent` (projeção `settled_view`) |
| `bifrost.reconciliation` | **publica** | `divergence_id` | `DivergenceDetected`, `DivergenceResolved` |
| `bifrost.masterdata.changes` | consome (enriquecimento) | `entity_id` | `MerchantCreated`/`MasterDataChanged` (cadastros para nome/rota) |

**Exemplo — `DivergenceDetected` publicado em `bifrost.reconciliation`:**

```json
{
  "event_type": "DivergenceDetected",
  "divergence_id": "d5a3d2e0-1111-4222-8333-000000000001",
  "divergence_type": "AMOUNT_MISMATCH",
  "idempotency_key": "7f9b2c3e-9a1f-4c1e-b2aa-1f4d1c9e0001",
  "recon_batch_id": "b2f4c6a8-2222-4333-9444-000000000009",
  "acquirer_id": "CIELO",
  "merchant_id": "MER-0001",
  "internal_amount_cents": 10000,
  "external_amount_cents": 9800,
  "detected_at": "2026-08-20T06:12:00Z"
}
```

### 7.3 ISO 8583

N/A — o módulo opera pós-transação; os identificadores de matching (`nsu_acquirer` DE37/NSU, `nsu_terminal` DE11, `authorization_code` DE38, `amount` DE4) já vêm materializados nos eventos do Huginn.

### 7.4 Layouts de arquivo (CNAB 240 / CNAB 400 / ISO 20022)

**CNAB 240 (FEBRABAN) — registros e segmentos usados na conciliação de crédito de liquidação.** O módulo lê arquivos de *retorno/extrato* da adquirente/banco liquidante; campos de posição fixa (1-based):

*Registro Header de Arquivo (tipo 0):*

| Posições | Campo | Uso |
| :-- | :-- | :-- |
| 001–003 | Código do banco | identificação do liquidante |
| 008–008 | Tipo de registro = `0` | — |
| 073–102 | Nome da empresa | validação do favorecido (adquirente/sub) |
| 144–151 | Data de geração (DDMMAAAA) | `recon_batch.file_date` |
| 158–163 | Sequencial NSA | detecção de arquivo fora de ordem |

*Registro Header de Lote (tipo 1):* posições 001–003 banco, 004–007 lote, 008 tipo `1`, 012–013 tipo de operação (`E` extrato/retorno), 014–016 tipo de serviço.

*Registro Detalhe (tipo 3) — **Segmento E** (movimentação/extrato de conta):*

| Posições | Campo | Uso no matching |
| :-- | :-- | :-- |
| 009–013 | Nº sequencial do registro no lote | ordenação/checkpoint |
| 014–014 | Segmento = `E` | — |
| 143–150 | Data do lançamento (DDMMAAAA) | `recon_record.paid_date` |
| 151–168 | Valor do lançamento (15,2 zeros à esquerda) | `recon_record.amount_cents` |
| 169–169 | Sinal (`C`/`D`) | crédito de liquidação vs débito (chargeback/ajuste) |
| 177–202 | Histórico/complemento | — |
| 203–227 | **Número do documento / uso da empresa** | carrega **NSU/RRN da adquirente** → chave de matching |

*Registro Detalhe (tipo 3) — **Segmento A** (crédito realizado, quando a adquirente envia retorno de pagamento):* posições 014 segmento `A`, 094–101 data efetiva do crédito, 120–134 valor real efetivado (13,2), 178–197 número do documento atribuído pela empresa (NSU), 231–240 código de ocorrência (`00` = crédito efetivado; ≠ `00` alimenta divergência).

*Trailer de Lote (tipo 5):* 018–023 quantidade de registros, 024–041 somatório de valores — validados contra os detalhes (arquivo inconsistente → batch `FAILED`, nada projetado).
*Trailer de Arquivo (tipo 9):* totais gerais.

**CNAB 400 (legado) — registros usados:**

| Registro | Posições-chave | Uso |
| :-- | :-- | :-- |
| Header (tipo 0) | 001 tipo, 095–101 data de gravação, 077–079 banco | metadados do batch |
| Detalhe (tipo 1) | 038–062 uso da empresa (**NSU/identificação**), 111–120 data de ocorrência, 153–165 valor (11,2), 109–110 código de ocorrência (`06` = liquidado; `03`/`26` = rejeição → divergência) | matching |
| Trailer (tipo 9) | 213–220 quantidade, 221–234 somatório | validação de integridade |

**ISO 20022:** `camt.053` (extrato diário) e `camt.052` (intradiário) — elementos usados: `Ntry/Amt`, `Ntry/CdtDbtInd`, `Ntry/BookgDt`, `Ntry/NtryDtls/TxDtls/Refs/EndToEndId` (carrega NSU/RRN), `Ntry/NtryDtls/TxDtls/RmtInf`. `pain.002` para status de instrução (rejeições). Parser tolerante a namespace de versão (`camt.053.001.02+`).

## 8. Modelo de Dados

PostgreSQL 16 (Reporting), particionamento mensal por data-base via pg_partman. DDL das tabelas principais:

```sql
CREATE TABLE settled_view (
    idempotency_key   VARCHAR(64)  NOT NULL,
    event_date        DATE         NOT NULL,             -- partição mensal
    merchant_id       VARCHAR(36)  NOT NULL,
    acquirer_id       VARCHAR(20)  NOT NULL,
    product           VARCHAR(10)  NOT NULL,
    brand             VARCHAR(20),
    final_status      VARCHAR(20)  NOT NULL,             -- CONFIRMED, REFUNDED, ...
    amount_cents      BIGINT       NOT NULL,
    approved_amount_cents BIGINT,                        -- SPEC-042 (parcial)
    installments_qty  SMALLINT     NOT NULL DEFAULT 1,
    nsu_acquirer      VARCHAR(20),
    nsu_terminal      VARCHAR(20),
    authorization_code VARCHAR(6),
    recon_status      VARCHAR(20)  NOT NULL DEFAULT 'UNMATCHED'
        CHECK (recon_status IN ('UNMATCHED','MATCHED','DIVERGENT')),
    projected_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    PRIMARY KEY (idempotency_key, event_date)
) PARTITION BY RANGE (event_date);
CREATE INDEX idx_settled_view_nsu ON settled_view (acquirer_id, nsu_acquirer);
CREATE INDEX idx_settled_view_merchant ON settled_view (merchant_id, event_date);
CREATE INDEX idx_settled_view_unmatched ON settled_view (event_date) WHERE recon_status = 'UNMATCHED';

CREATE TABLE recon_batch (
    recon_batch_id  UUID PRIMARY KEY,
    acquirer_id     VARCHAR(20) NOT NULL,
    file_type       VARCHAR(12) NOT NULL CHECK (file_type IN ('CNAB240','CNAB400','CAMT052','CAMT053','PAIN002')),
    file_name       TEXT        NOT NULL,
    file_date       DATE        NOT NULL,
    object_key      TEXT        NOT NULL,                -- bruto no object storage
    checksum_sha256 CHAR(64)    NOT NULL UNIQUE,         -- idempotência por arquivo
    record_count    INTEGER,
    total_amount_cents BIGINT,
    status          VARCHAR(12) NOT NULL DEFAULT 'RECEIVED'
        CHECK (status IN ('RECEIVED','PARSING','PROCESSED','FAILED','DUPLICATE')),
    received_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_at    TIMESTAMPTZ
);

CREATE TABLE recon_record (
    recon_record_id BIGSERIAL,
    recon_batch_id  UUID NOT NULL REFERENCES recon_batch (recon_batch_id),
    record_date     DATE NOT NULL,                       -- partição mensal
    nsu_acquirer    VARCHAR(20),
    rrn             VARCHAR(12),
    amount_cents    BIGINT NOT NULL,
    sign            CHAR(1) NOT NULL CHECK (sign IN ('C','D')),
    expected_date   DATE,
    paid_date       DATE,
    occurrence_code VARCHAR(4),
    raw_line        TEXT,                                 -- auditoria (linha original)
    PRIMARY KEY (recon_record_id, record_date)
) PARTITION BY RANGE (record_date);
CREATE INDEX idx_recon_record_nsu ON recon_record (nsu_acquirer, record_date);
CREATE INDEX idx_recon_record_batch ON recon_record (recon_batch_id);

CREATE TABLE recon_result (
    recon_result_id BIGSERIAL PRIMARY KEY,
    idempotency_key VARCHAR(64),
    recon_record_id BIGINT,
    record_date     DATE,
    result          VARCHAR(20) NOT NULL
        CHECK (result IN ('MATCHED','AMOUNT_MISMATCH','MISSING_EXTERNAL','MISSING_INTERNAL','DUPLICATE')),
    matched_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (idempotency_key, recon_record_id)
);

CREATE TABLE divergence (
    divergence_id   UUID PRIMARY KEY,
    recon_result_id BIGINT REFERENCES recon_result (recon_result_id),
    divergence_type VARCHAR(20) NOT NULL
        CHECK (divergence_type IN ('AMOUNT_MISMATCH','MISSING_EXTERNAL','MISSING_INTERNAL','DUPLICATE')),
    status          VARCHAR(15) NOT NULL DEFAULT 'OPEN'
        CHECK (status IN ('OPEN','INVESTIGATING','RESOLVED','WRITTEN_OFF')),
    idempotency_key VARCHAR(64),
    acquirer_id     VARCHAR(20) NOT NULL,
    merchant_id     VARCHAR(36),
    internal_amount_cents BIGINT,
    external_amount_cents BIGINT,
    opened_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at     TIMESTAMPTZ,
    resolved_by     VARCHAR(120),
    resolution      VARCHAR(40),
    resolution_note TEXT
);
CREATE INDEX idx_divergence_queue ON divergence (status, acquirer_id, opened_at);

CREATE TABLE receivable_rules (
    rule_id         BIGSERIAL PRIMARY KEY,
    acquirer_id     VARCHAR(20) NOT NULL,
    product         VARCHAR(10) NOT NULL,
    installments_range VARCHAR(10) NOT NULL DEFAULT '1',  -- '1', '2-6', '7-12'
    settlement_days SMALLINT NOT NULL,                    -- D+N (dias úteis)
    estimated_fee_bps SMALLINT NOT NULL DEFAULT 0,
    valid_from      DATE NOT NULL,
    valid_until     DATE,
    version         INTEGER NOT NULL DEFAULT 1,
    UNIQUE (acquirer_id, product, installments_range, valid_from)
);

CREATE TABLE receivables_schedule (
    schedule_id     BIGSERIAL,
    expected_date   DATE NOT NULL,                        -- partição mensal
    merchant_id     VARCHAR(36) NOT NULL,
    acquirer_id     VARCHAR(20) NOT NULL,
    product         VARCHAR(10) NOT NULL,
    installment_number SMALLINT NOT NULL DEFAULT 1,
    idempotency_key VARCHAR(64) NOT NULL,
    gross_amount_cents BIGINT NOT NULL,
    estimated_fee_cents BIGINT NOT NULL DEFAULT 0,
    net_amount_cents BIGINT NOT NULL,
    rule_id         BIGINT REFERENCES receivable_rules (rule_id),
    status          VARCHAR(12) NOT NULL DEFAULT 'PENDING'
        CHECK (status IN ('PENDING','PAID','DIVERGENT','CANCELLED')),
    paid_at         TIMESTAMPTZ,
    PRIMARY KEY (schedule_id, expected_date),
    UNIQUE (idempotency_key, installment_number, expected_date)
) PARTITION BY RANGE (expected_date);
CREATE INDEX idx_receivables_merchant ON receivables_schedule (merchant_id, expected_date, status);

CREATE TABLE recon_job_lock (
    job_name    VARCHAR(40) PRIMARY KEY,
    locked_by   VARCHAR(80),
    locked_at   TIMESTAMPTZ,
    checkpoint  JSONB                                     -- último chunk processado
);
```

| Tabela | Retenção |
| :-- | :-- |
| `settled_view`, `recon_record`, `receivables_schedule` | 13 meses online, archive (pg_dump + object storage) após |
| `recon_batch`, `recon_result`, `divergence` | 5 anos (obrigação legal; bruto referenciado no object storage) |

Consumo Kafka com offset commit pós-persistência; UPSERT por `idempotency_key` na projeção garante reprocessamento seguro (replay de tópico inclusive).

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- **Isolamento absoluto do hot path:** indisponibilidade total do módulo não altera latência/disponibilidade do authorize (garantido por consumir apenas Kafka; verificado no cenário LC-006).
- Lag de projeção (`recon_ingest_lag_seconds`) < 60s (p95) com 2M eventos/dia.
- Arquivo de adquirente processado e conciliado em < 30 min após disponível no object storage (arquivo de 1M linhas).
- Throughput de matching: ≥ 1M registros/hora por job (checkpointing a cada 10k; retomada pós-crash sem reprocessar chunk concluído).
- API de consulta: p95 < 500ms para janelas de 31 dias por merchant.

## 10. Segurança

- Sem dados PCI: arquivos de adquirente trazem PAN truncado; a projeção usa `pan_token`/NSUs — nenhum PAN completo no Reporting Plane.
- LGPD: dados financeiros de merchant com retenção de 5 anos (obrigação legal), acesso via RBAC (`recon:reader`, `recon:operator`, `recon:resolver` — resolução manual exige justificativa e fica auditada com ator/timestamp).
- Arquivos brutos íntegros: checksum SHA-256 registrado no `recon_batch`; bucket com versionamento e escrita append-only.
- SFTP de adquirentes com credenciais no Vault (padrão herdado do desenho dos controllers do Forseti/Mimir); mTLS na API interna (referenciar SPEC-004).
- Divergência `MISSING_INTERNAL` tratada também como sinal de segurança (possível injeção de arquivo ou perda de evento) — alerta P1 sempre.

## 11. Observabilidade

- Métricas: `recon_ingest_lag_seconds`, `recon_batch_processed_total{acquirer, type, result}`, `recon_match_rate{acquirer}` (alerta se < 99% em 24h), `recon_divergence_open_total{type}` e `recon_divergence_open_amount_cents` (alerta P1 se crescente por 48h), `recon_receivables_pending_amount_cents`, `recon_job_failure_total`, `recon_job_checkpoint_age_seconds`.
- Dashboard "Vendido × Pago": funil por adquirente/dia, aging de divergências, agenda consolidada, lag de ingestão.
- Alerta de "transação fantasma" (`MISSING_INTERNAL`) sempre P1 — pode indicar perda de evento no pipeline.
- Trilha por batch: cada `recon_batch` com contadores (lidas/matched/divergentes) e link para o bruto.

## 12. Critérios de Aceite

```gherkin
Cenário: Conciliação automática de transação paga (LC-001)
  Dado uma transação CONFIRMED projetada na settled_view com nsu_acquirer "123456"
  E um arquivo CNAB 240 da adquirente contendo o pagamento do mesmo NSU e valor no Segmento E
  Quando o job de conciliação executa
  Então o recon_result da transação é MATCHED
  E a entrada correspondente na receivables_schedule é baixada como PAID

Cenário: Divergência de valor (LC-002)
  Dado uma transação CONFIRMED de "100,00"
  E o arquivo da adquirente registra pagamento de "98,00" para o mesmo NSU
  Quando o job de conciliação executa
  Então é criada uma divergence do tipo AMOUNT_MISMATCH com delta de "2,00" em estado OPEN
  E um evento DivergenceDetected é publicado em bifrost.reconciliation com chave divergence_id

Cenário: Vendido e não pago (LC-003)
  Dado uma transação CONFIRMED há mais de D+N dias sem registro em nenhum arquivo da adquirente
  Quando o job de aging executa
  Então é criada uma divergence do tipo MISSING_EXTERNAL

Cenário: Transação fantasma (LC-004)
  Dado um registro de pagamento em arquivo sem transação correspondente na settled_view
  Quando o job de conciliação executa
  Então é criada uma divergence do tipo MISSING_INTERNAL
  E um alerta P1 é disparado

Cenário: Reprocessamento idempotente de arquivo (LC-005)
  Dado um arquivo CNAB já processado (mesmo checksum SHA-256)
  Quando o arquivo é submetido novamente
  Então o batch é registrado com status DUPLICATE e nenhuma projeção é alterada

Cenário: Hot path intocado com o módulo fora do ar (LC-006)
  Dado o módulo de conciliação completamente indisponível
  Quando transações são autorizadas nas Cells
  Então a latência e a disponibilidade do authorize não sofrem alteração
  E os eventos ficam retidos no Kafka para consumo posterior
  E ao religar o módulo a projeção alcança o lag < 60s sem duplicatas

Cenário: Arquivo corrompido não contamina a base (LC-007)
  Dado um arquivo CNAB 240 cujo trailer de lote não bate com o somatório dos detalhes
  Quando a ingestão executa
  Então o batch termina FAILED sem nenhum recon_record persistido
  E a métrica recon_batch_processed_total{result="FAILED"} é incrementada

Cenário: Retomada de job por checkpoint (LC-008)
  Dado um job de matching interrompido (crash) após 30k de 100k registros
  Quando o job é reiniciado
  Então ele retoma do checkpoint (chunk 3) sem duplicar recon_result
  E completa o batch dentro do SLO de 30 minutos

Cenário: Novos estados das SPEC-041/042 tolerados (LC-009)
  Dado eventos com status PARTIALLY_APPROVED, CAPTURE_EXPIRED e PRE_AUTH_CANCELLED
  Quando a projeção os consome
  Então nenhum evento é rejeitado
  E apenas CONFIRMED/REFUNDED (e PARTIALLY_APPROVED confirmado pelo valor aprovado) entram na agenda de recebíveis
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | Verificação |
| :-- | :-- | :-- | :-- |
| **S1 — Projeção** | Consumer Kafka `recon-ingest` + `settled_view` (UPSERT idempotente, replay/backfill) + métricas de lag + LC-006/LC-009 | M | lag < 60s com carga sintética de 2M eventos/dia |
| **S2 — Ingestão CNAB 240** | Parser (header/lote/segmentos E e A/trailers com validação de somatório) + `recon_batch`/`recon_record` + idempotência por checksum + LC-005/LC-007 | G | arquivo real anonimizado de 1M linhas processado em < 30 min |
| **S3 — Matching e divergências** | Recon engine (ordem determinística, checkpoint 10k) + `recon_result`/`divergence` + API da fila + eventos em `bifrost.reconciliation` + LC-001..LC-004, LC-008 | G | match rate ≥ 99,5% na massa de teste; retomada pós-crash comprovada |
| **S4 — Agenda de recebíveis** | `receivable_rules` (D+N versionado, calendário de dias úteis) + `receivables_schedule` + baixa por arquivo + API de consulta | M | agenda consistente com massa de parcelado (2-12x); baixa automática em LC-001 |
| **S5 — Legados e fechamento** | CNAB 400 + ISO 20022 (camt.053/052, pain.002) + export CSV + dashboards + runbook | M | mesma massa conciliada nos 3 formatos com resultados idênticos |

- **DoR (verificável):** priorização de negócio confirmada (**spec é `future` — nenhuma fatia inicia antes da ADR de priorização**); adquirentes-piloto definidas e layouts de arquivo reais obtidos (amostras anonimizadas no repositório de testes); capacidade no PostgreSQL Reporting dimensionada (≥ 13 meses × volume projetado).
- **DoD (verificável):** LC-001..LC-009 verdes com arquivos reais anonimizados; runbook de divergências publicado; **ADR registrando a decisão módulo vs serviço próprio** revisada com o resultado da operação-piloto; nenhum acesso de rede do módulo às Cells (verificado por NetworkPolicy).

## 14. Referências

- Fontes legadas transformadas: [`v1/Forseti/docs/ARCHITECTURE-OVERVIEW.md`](../../v1/Forseti/docs/ARCHITECTURE-OVERVIEW.md) (fluxo de reconciliação diária §4.5, ciclo do recebível §4.1, CNAB 240/400, ISO 20022, matriz de autorização §6.1), [`v1/Forseti/docs/components/forseti-core.md`](../../v1/Forseti/docs/components/forseti-core.md) (precificação/agendamento D+N com calendário), [`v1/Forseti/docs/components/forseti-controller.md`](../../v1/Forseti/docs/components/forseti-controller.md) (jobs batch, lock distribuído, checkpointing por chunk), [`v1/Forseti/docs/components/forseti-api.md`](../../v1/Forseti/docs/components/forseti-api.md) (consultas de extrato/recebíveis, export CSV).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (outbox §3.6 — "não existe estado SETTLED"), [`v2/README.md`](../../v2/README.md) (histórico 5.2.0 — remoção de settlement/Forseti), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
