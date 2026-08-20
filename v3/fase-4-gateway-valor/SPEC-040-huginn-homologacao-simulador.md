---
id: SPEC-040
title: "Huginn — Homologação contra o Simulador (Adquirente de Teste)"
phase: 4
services: [huginn, simulador]
depends_on: [SPEC-012, SPEC-021, SPEC-022, SPEC-023]
status: ready
sources:
  - v1/Bifrost/docs/stories/BIF-001/BIF-001.md
v2_refs:
  - v2/services/huginn.md
  - v2/huginn-gap-analysis.md
---

# SPEC-040 — Huginn — Homologação contra o Simulador (Adquirente de Teste)

## 1. Objetivo

Registrar o Simulador (fases 1–2) como **adquirente de teste** no ecossistema, conectado ao Huginn via ISO 8583/TCP com dialeto configurável (1987 ou 1993), e construir uma **suíte de homologação end-to-end** que exercita o ciclo transacional completo do gateway: 3 pernas (X200 → X210 → X202), desfazimento (X420), blind reversal (X400) e echo test (X800) no pool de conexões. O resultado é um pipeline de certificação executável no ambiente de desenvolvimento (SPEC-001) e no CI, antes de qualquer homologação com adquirente real.

## 2. Valor de Negócio

- **Problema:** hoje não existe forma de validar o comportamento do Huginn contra uma contraparte ISO 8583 real (state machine, pool TCP, circuit breaker, SiP) sem agendar janela de certificação com uma adquirente — processo caro, lento e não repetível.
- **Beneficiários:** desenvolvedores (feedback em minutos no CI), SRE (validação de resiliência reproduzível), negócio (homologação com adquirente real vira formalidade, não descoberta).
- **Métrica de sucesso:** suíte e2e verde no CI cobrindo 100% das jornadas transacionais da [seção 5 do Huginn](../../v2/services/huginn.md) (5.1–5.2, 5.4, 5.6, 5.9–5.12; as jornadas 5.3, 5.5, 5.7–5.8 entram pela SPEC-042); cenários de falha (timeout, decline, circuit breaker aberto, SiP) reproduzíveis com um comando (`make e2e-homolog` ou job do CI).

## 3. Escopo

- Cadastro do simulador como adquirente `SIMULADOR` no Vanir, roteável via Routing Rules (`ROUTING` estática apontando merchants de teste para `SIMULADOR`).
- Conector ISO 8583 do Huginn falando com o simulador via **pool TCP persistente** (parâmetros da [seção 3.10](../../v2/services/huginn.md): `min_idle: 2`, `max_active: 50`, `max_wait: 500ms`, `idle_timeout: 300s`, `validation_interval: 30s`), com dialeto b8583 configurável por ambiente: **ISO 1993 (1xxx)** como default do simulador e **ISO 1987 (0xxx)** como variante de regressão do dialeto.
- Suíte e2e (seção 7.4 — tabela de casos) cobrindo:
  - **3 pernas:** X200 → X210 → X202 (authorize + confirmação), incluindo store-and-forward da X202 (`pending_confirmations`);
  - **Desfazimento:** X420/X430 antes da confirmação (APPROVED → UNDONE);
  - **Estorno:** X200 com DE3 `200000` pós-confirmação (CONFIRMED → REFUNDED);
  - **Blind reversal:** X400/X410 com header `x-failover-origin` (cenário cross-cell);
  - **Echo:** X800/X810 como health probe do pool (`validation_interval`) e no warmup de startup.
- Cenários de erro dirigidos pelas regras do simulador (épico [BIF-001](../../v1/Bifrost/docs/stories/BIF-001/BIF-001.md)):
  - **RULE-001 (Regra dos Centavos):** `xx,00` → aprovada (`00`), `xx,51` → saldo insuficiente (`51`), `xx,05` → erro genérico (`05`);
  - **RULE-002 (Flag TIMEOUT por TID/MID):** sleep de 35s (ou drop de conexão) forçando o timeout tiered do Huginn (card-present 12s / CNP 30s / transit 5s) e, em sequência, a abertura do **circuit breaker** por adquirente (sliding window COUNT_BASED de 20 chamadas, 50% failure — [GAP-HUG-002](../../v2/huginn-gap-analysis.md)); precedência TID > MID validada conforme SPEC-023;
  - **SiP:** derrubada controlada do PostgreSQL da Cell no dev env para validar o ciclo HEALTHY → DEGRADED → DRAINING → HEALTHY com drenagem idempotente pós-recuperação.
- Execução da suíte no dev env (SPEC-001, Docker Compose/K8s local) e como job obrigatório no CI (gate de merge para mudanças no `huginn-core` e no conector ISO 8583).
- Relatório de homologação gerado pela suíte (matriz jornada × dialeto × resultado), persistido na tabela `homologation_run`/`homologation_case_result` (seção 8) e publicado como artifact do CI.

## 4. Fora de Escopo

- Fluxos de pré-autorização/captura X100 — cobertos pela SPEC-041.
- Produtos transporte, voucher e sub-adquirência contra o simulador — cobertos pela SPEC-042 (que depende da SPEC-024).
- Dialetos proprietários de adquirentes reais (ex.: Cielo) — a gestão de dialetos/parâmetros é a SPEC-044; a certificação com adquirente real fica fora do v3 fase 4.
- Testes de carga/performance (a suíte é funcional; benchmark é iniciativa separada).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-012 | Dialetos ISO 1987/1993 na b8583 (pack/unpack usado pelos dois lados) |
| Spec | SPEC-021, SPEC-022, SPEC-023 | Simulador operacional: socket/echo, fluxos financeiros 1200/1210, cancelamento/desfazimento 1420, API de cadastro MID/TID com flags |
| Spec | SPEC-001 | Dev env com Huginn + simulador + PostgreSQL 16 + Dragonfly + Kafka 3.7 (KRaft) |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Cadastro do adquirente de teste e rota default dos merchants de homologação |
| Serviço/Infra v2 | [Svalinn](../../v2/services/svalinn.md) | Assinatura ES256 das Routing Rules usadas na suíte |

## 6. Arquitetura e Design

O simulador é tratado pelo Huginn como **uma adquirente qualquer**: mesma configuração de pool, circuit breaker, bulkhead e timeout override. Nenhum code path especial de teste dentro do gateway — a suíte valida o código de produção.

```mermaid
sequenceDiagram
    participant Suite as Suíte e2e (CI)
    participant Huginn as Huginn (Cell)
    participant Pool as Pool TCP (SIMULADOR)
    participant Sim as Simulador (ISO 1993)

    Note over Huginn,Sim: warmup: min_idle conexões + X800 antes do readiness
    Suite->>Huginn: POST /api/v1/credit/authorize (amount=100,00)
    Huginn->>Pool: obtém conexão keep-alive
    Pool->>Sim: 1200 (X200)
    Sim-->>Pool: 1210 (X210, DE39=00)
    Huginn-->>Suite: 200 APPROVED
    Suite->>Huginn: sinaliza conclusão (impressão ok)
    Huginn->>Sim: 1202 (X202, advice)
    Note over Huginn: pending_confirmations.confirmed_at = NOW()
    Suite->>Suite: asserts: estado CONFIRMED, evento no Kafka
```

Decisões de design:

- **Dialeto por configuração, não por build:** o par Huginn↔simulador roda a suíte duas vezes (matriz `dialect: [iso1993, iso1987]`), provando que a X-notation da state machine é de fato agnóstica à versão ISO.
- **Flags de comportamento no simulador via cadastro de MID/TID** (STORY-009 do épico / SPEC-023): a suíte provisiona MIDs/TIDs com flag `TIMEOUT` para os cenários de resiliência, sem alterar payloads.
- **Asserts em três planos:** resposta REST (contrato da seção 4.8 do Huginn), estado em `payment_events` (state machine §2.1) e persistência no banco do simulador (100% das requests/responses salvas — DoD global do BIF-001).
- **Timeout reduzido por override de adquirente nos cenários de resiliência em massa:** para preencher a sliding window do circuit breaker sem esperar 20 × 12s, a suíte cadastra a variante `SIMULADOR_FAST` (mesmo host/porta, `socket_timeout_override: 3s`). Pelo menos um caso (E2E-030) valida o tier real de card-present (12s) contra o `SIMULADOR` padrão.
- **Determinismo assíncrono:** todo assert sobre efeito assíncrono (X202, outbox, drenagem SiP, transição de circuit breaker) usa polling com deadline explícito (default 30s, passo 500ms) — nunca sleep fixo.

## 7. Contratos

### 7.1 REST — endpoints consumidos (nenhum endpoint novo)

A suíte consome os endpoints existentes do Huginn e a API de cadastro do simulador (SPEC-023). Contratos de referência: [Huginn §4.8/§8](../../v2/services/huginn.md).

| Endpoint | Método | Uso na suíte | Códigos esperados |
| :-- | :-- | :-- | :-- |
| `/api/v1/credit/authorize` | POST | 3 pernas, regra dos centavos, parcelado | 200 (`APPROVED`/`DECLINED`), 504 (`TIMEOUT`), 502 (CB aberto), 503 (SiP backpressure) |
| `/api/v1/debit/authorize` | POST | 3 pernas débito | idem |
| `/api/v1/voucher/authorize` | POST | 3 pernas voucher | idem |
| `/api/v1/undo` | POST | X420 antes da confirmação | 200 (`UNDONE`), 400 `INVALID_STATE_TRANSITION`, 404 `TRANSACTION_NOT_FOUND` |
| `/api/v1/refund` | POST | X200 estorno pós-confirmação | 200 (`REFUNDED`/`DECLINED`), 400, 404 |
| `/api/v1/reverse` | POST | Blind reversal com `x-failover-origin` | 200 (`REVERSED`), 400 `MISSING_REQUIRED_FIELD`, 401 |
| `POST /v1/merchants` (simulador) | POST | Provisiona MID (com/sem flag) | 201, 400, 409 |
| `POST /v1/merchants/{mid}/terminals` (simulador) | POST | Provisiona TID (com/sem flag `TIMEOUT`) | 201, 400, 404, 409 |

**Exemplo — request da suíte (`POST /api/v1/credit/authorize`, header `X-Bifrost-Idempotency-Key: 7f9b2c3e-...`):**

```json
{
  "merchant_id": "MER-HML-0001",
  "device_id": "DEV-HML-0001",
  "amount": 10000,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_hml_4000000000000010",
    "expiration_date": "1230",
    "pan_sequence_number": "001",
    "emv_data": "9F2608AABBCCDDEEFF00119F2701809F100706010A03A0A000...",
    "pin_block": {
      "encrypted_pin_block": "A1B2C3D4E5F60718",
      "encryption_type": "DUKPT_AES",
      "ksn": "FFFF9876543210E00001"
    }
  },
  "terminal_info": {
    "terminal_id": "HMLT0001",
    "serial_number": "SN-HML-0001",
    "physical_characteristics": "PINPAD_CHIP_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  }
}
```

**Exemplo — response esperado (200, caso E2E-001):**

```json
{
  "status": "APPROVED",
  "authorization_code": "A1B2C3",
  "response_code": "00",
  "response_message": "Aprovada",
  "nsu_acquirer": "000000123456",
  "nsu_terminal": "000042",
  "idempotency_key": "7f9b2c3e-9a1f-4c1e-b2aa-1f4d1c9e0001",
  "trace_id": "4bf92f3577b34da6a3ce929d0e0e4736",
  "brand": "VISA",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "SIMULADOR",
  "emv_response": {
    "issuer_authentication_data": "8A2B00003030",
    "authorization_response_code": "3030"
  }
}
```

### 7.2 Eventos Kafka — nenhum tópico novo (nomes canônicos)

| Tópico | Papel da suíte | Chave | Evento |
| :-- | :-- | :-- | :-- |
| `bifrost.payments.transactions` | consumer (asserts do outbox) | `idempotency_key` | registro de `payment_events` publicado pelo Outbox Publisher |
| `bifrost.reconciliation` | consumer (asserts de falha) | `idempotency_key` | `ConfirmationFailed`, eventos de reconciliação cross-cell |
| `bifrost.masterdata.changes` | consumer passivo (aguarda propagação da Routing Rule/merchant de teste) | `entity_id` | `MasterDataChanged`, `MerchantCreated` |

**Exemplo — payload consumido em `bifrost.payments.transactions` (key = `idempotency_key`):**

```json
{
  "event_type": "PaymentEvent",
  "idempotency_key": "7f9b2c3e-9a1f-4c1e-b2aa-1f4d1c9e0001",
  "operation": "authorize",
  "status": "CONFIRMED",
  "merchant_id": "MER-HML-0001",
  "device_id": "DEV-HML-0001",
  "stamp_id": "stamp-dev-01",
  "amount": 10000,
  "currency": "BRL",
  "product": "credit",
  "brand": "VISA",
  "acquirer_id": "SIMULADOR",
  "authorization_code": "A1B2C3",
  "nsu_acquirer": "000000123456",
  "nsu_terminal": "000042",
  "response_code": "00",
  "created_at": "2026-08-20T14:31:02.412Z"
}
```

**Exemplo — `ConfirmationFailed` em `bifrost.reconciliation` (key = `idempotency_key`, caso E2E-033):**

```json
{
  "event_type": "ConfirmationFailed",
  "idempotency_key": "7f9b2c3e-9a1f-4c1e-b2aa-1f4d1c9e0033",
  "acquirer_id": "SIMULADOR",
  "attempts": 10,
  "last_error": "connection_reset",
  "failed_at": "2026-08-20T14:52:10.000Z"
}
```

### 7.3 ISO 8583 — MTIs exercitados por dialeto

MTIs em X-notation (ver [referências ISO 8583](../referencias/iso8583/), Annex E/F):

| MTI genérico | ISO 1987 | ISO 1993 | Fluxo validado | DEs verificados pela suíte (dump do simulador) |
| :-- | :-- | :-- | :-- | :-- |
| X200/X210 | 0200/0210 | 1200/1210 | authorize (crédito à vista/parcelado, débito, voucher, refund) | DE3 (`003000`/`003800`/`003900`/`002000`/`200000`), DE4, DE11, DE22, DE38, DE39, DE41, DE42, DE49, DE55 |
| X202 | 0202 | 1202 | confirmação (advice, store-and-forward) | DE3/DE4/DE11/DE37/DE38 = eco da X200 original |
| X420/X430 | 0420/0430 | 1420/1430 | desfazimento pré-confirmação | DE4 = valor original, DE37, DE38 |
| X400/X410 | 0400/0410 | 1400/1410 | blind reversal cross-cell | DE3 original; DE38 pode estar ausente (blind) |
| X800/X810 | 0800/0810 | 1800/1810 | echo test (health probe do pool + warmup) | DE7, DE11; DE39 `00` no X810 |

### 7.4 Suíte e2e — tabela de casos de teste

Todos os casos executam nas duas variantes de dialeto (`iso1993`, `iso1987`), exceto onde indicado. Flags são provisionadas via API de cadastro do simulador (SPEC-023). "Estado final" = valor de `status` em `payment_events`.

| ID | Cenário | MTI (X-notation) | Flags MID/TID | Valor | Resultado esperado no Huginn (HTTP / body / estado final) |
| :-- | :-- | :-- | :-- | :-- | :-- |
| E2E-001 | Crédito à vista, 3 pernas completas | X200→X210→X202 | sem flag | 100,00 | 200 `APPROVED` (DE39 `00`) → após sinal de conclusão, estado `CONFIRMED`; evento no outbox |
| E2E-002 | Crédito parcelado lojista (6x) | X200→X210→X202 | sem flag | 600,00 | 200 `APPROVED`, DE3 `003800`; estado `CONFIRMED` |
| E2E-003 | Crédito parcelado emissor (10x) | X200→X210→X202 | sem flag | 1000,00 | 200 `APPROVED`, DE3 `003900`; estado `CONFIRMED` |
| E2E-004 | Débito à vista, 3 pernas | X200→X210→X202 | sem flag | 80,00 | 200 `APPROVED`, DE3 `002000`; estado `CONFIRMED` |
| E2E-005 | Voucher, 3 pernas | X200→X210→X202 | sem flag | 35,00 | 200 `APPROVED`, DE3 `002000`; estado `CONFIRMED` |
| E2E-010 | Decline por saldo (RULE-001) | X200→X210 | sem flag | 50,51 | 200 `DECLINED`, `response_code: "51"`; estado `DECLINED`; **sem** X202 |
| E2E-011 | Decline por erro genérico (RULE-001) | X200→X210 | sem flag | 50,05 | 200 `DECLINED`, `response_code: "05"`; estado `DECLINED` |
| E2E-012 | Idempotência — replay do authorize | X200 (não reenviado) | sem flag | 100,00 | 200 com body original cacheado; **uma única** 1200 no banco do simulador |
| E2E-013 | mTLS cert binding negativo | — | sem flag | 100,00 | 401 `CERT_MISMATCH`; **nenhuma** mensagem ISO enviada; nenhum registro em `payment_events` |
| E2E-020 | Desfazimento antes da X202 | X200→X210, X420→X430 | sem flag | 120,00 | undo 200; estado `UNDONE`; `pending_confirmations.confirmed_at` permanece NULL e registro é cancelado |
| E2E-021 | Undo de transação já confirmada | X420 (não enviado) | sem flag | 100,00 | 400 `INVALID_STATE_TRANSITION`; estado permanece `CONFIRMED` |
| E2E-022 | Estorno pós-confirmação (total) | X200(DE3=200000)→X210→X202 | sem flag | 100,00 | refund 200 `REFUNDED`; estado `REFUNDED` |
| E2E-023 | Estorno parcial | X200(DE3=200000)→X210→X202 | sem flag | 40,00 de 100,00 | 200 `REFUNDED` com `amount: 4000`; original permanece `CONFIRMED` + evento refund |
| E2E-024 | Blind reversal cross-cell | X400→X410 | sem flag | 100,00 | reverse com `x-failover-origin: cell-01` → 200 `REVERSED`; estado `REVERSED`; evento em `bifrost.reconciliation` |
| E2E-025 | Blind reversal sem header | — | sem flag | 100,00 | 400 `MISSING_REQUIRED_FIELD`; nenhuma X400 enviada |
| E2E-030 | Timeout tier card-present real (RULE-002) | X200→(sleep 35s) | TID com flag `TIMEOUT` | 100,00 | 504 `TIMEOUT` em ~14s (context deadline); estado `TIMEOUT`; X420 de desfazimento automático observado no simulador |
| E2E-031 | Precedência de flag: MID `TIMEOUT`, TID sem flag | X200→X210 | MID `TIMEOUT`, TID limpo | 100,00 | 200 `APPROVED` — timeout **não** aplicado (precedência TID > MID, SPEC-023); estado `CONFIRMED` |
| E2E-032 | Circuit breaker abre por falhas | X200×20 (via `SIMULADOR_FAST`, 3s) | TID com flag `TIMEOUT` | 100,00 ×20 | ≥ 50% de falha na janela de 20 → `huginn_circuit_breaker_state{acquirer="SIMULADOR_FAST"}` = OPEN; próxima chamada falha < 100ms com 502 sem I/O ISO |
| E2E-033 | X202 store-and-forward com queda de conexão | X202 (retransmitida) | flag `DROP_AFTER_RESPONSE` no TID | 100,00 | X210 ok → 200 `APPROVED`; 1ª X202 perde conexão; scheduler retransmite (backoff 5s/10s/...) e estado termina `CONFIRMED` em < 60s |
| E2E-034 | Circuit breaker fecha via HALF_OPEN | X200×5 | TID saudável (flag removida) | 100,00 ×5 | após `wait_duration` 30s, 5 chamadas HALF_OPEN aprovadas → estado do circuito `CLOSED`; transações `CONFIRMED` |
| E2E-035 | Echo test no warmup e no health probe | X800→X810 | n/a | — | readiness do pod só após `min_idle: 2` conexões com X810 `00`; ≥ 1 X800 periódica observada em conexão idle em 60s |
| E2E-040 | SiP absorve queda do PostgreSQL | X200→X210 (DB down) | sem flag | 50,00 (≤ `sip_max_amount`) | 200 aprovado em SiP (`huginn_sip_active` = 1); registro no buffer criptografado; após DB voltar, drenagem sem duplicata (uma linha por `idempotency_key`) e estado `HEALTHY` |
| E2E-041 | SiP rejeita valor acima do limite | — (DB down) | sem flag | 15000,00 (> `sip_max_amount`) | 200 `DECLINED` (política conservadora) sem gravação no buffer |
| E2E-042 | Backpressure do SiP | — (DB down, buffer ≥ 90%) | sem flag | 50,00 | 503 fail-fast; contador `huginn_sip_rejected_total{reason="backpressure"}` incrementado |

**Relatório:** ao final de cada execução, a suíte grava `homologation_run` + um `homologation_case_result` por (caso × dialeto) e publica o resumo (matriz jornada × dialeto × resultado) como artifact do CI.

## 8. Modelo de Dados

Nenhuma tabela nova no **hot path**. A suíte valida as tabelas existentes do Huginn (`payment_events` particionada, `pending_confirmations`, `cross_cell_reconciliation` — DDL na [§3.5/§3.6/§3.15 do Huginn](../../v2/services/huginn.md)) e usa o banco do simulador (PostgreSQL 16) como fonte de asserts.

Tabelas novas **apenas no schema `homolog` do banco do simulador (ambientes não-produtivos)**, para o relatório de homologação:

```sql
CREATE SCHEMA IF NOT EXISTS homolog;

CREATE TABLE homolog.homologation_run (
    run_id          UUID PRIMARY KEY,
    started_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    finished_at     TIMESTAMPTZ,
    git_sha         VARCHAR(40) NOT NULL,
    ci_job_url      TEXT,
    dialects        TEXT[] NOT NULL,           -- {'iso1993','iso1987'}
    result          VARCHAR(10) NOT NULL DEFAULT 'RUNNING'
                    CHECK (result IN ('RUNNING','PASSED','FAILED'))
);

CREATE TABLE homolog.homologation_case_result (
    run_id          UUID NOT NULL REFERENCES homolog.homologation_run (run_id) ON DELETE CASCADE,
    case_id         VARCHAR(12) NOT NULL,      -- ex.: 'E2E-032'
    dialect         VARCHAR(10) NOT NULL CHECK (dialect IN ('iso1993','iso1987')),
    result          VARCHAR(10) NOT NULL CHECK (result IN ('PASSED','FAILED','SKIPPED')),
    duration_ms     INTEGER NOT NULL,
    final_state     VARCHAR(20),               -- estado observado em payment_events
    trace_id        VARCHAR(32),
    failure_detail  JSONB,
    PRIMARY KEY (run_id, case_id, dialect)
);

CREATE INDEX idx_case_result_case ON homolog.homologation_case_result (case_id, result);
```

Retenção: 90 dias (job de limpeza no próprio simulador). Nada disso existe em Stamps produtivos.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- **Duração:** suíte completa (2 dialetos × todos os casos da §7.4) executa em **< 10 min** no CI. Cenários de resiliência em massa usam o adquirente `SIMULADOR_FAST` (override de socket timeout de 3s); somente E2E-030 espera o tier real (12s/14s).
- **Flakiness < 1%** medido sobre janela móvel de 100 execuções do CI (métrica do relatório); asserts assíncronos com polling + deadline (30s default), nunca sleeps fixos.
- **Isolamento:** cada execução usa MIDs/TIDs próprios (prefixo por `run_id`) — execuções concorrentes no mesmo dev env não colidem.
- **Reprodutibilidade local:** `make e2e-homolog DIALECT=iso1987 CASE=E2E-032` executa qualquer caso isolado em < 2 min.

## 10. Segurança

- mTLS entre suíte e Huginn com certificados de teste emitidos pela cadeia de dev do Svalinn (SPEC-004); cert binding `merchant_id` validado inclusive nos cenários negativos (E2E-013, `CERT_MISMATCH`).
- PANs de teste (BIN ranges reservados de homologação) — nunca PANs reais; `pan_token` de teste gerado pelo fluxo padrão.
- O adquirente `SIMULADOR` (e a variante `SIMULADOR_FAST`) só existe em ambientes não-produtivos: regra de validação no Vanir impede seu cadastro em Stamps de produção (erro `ACQUIRER_NOT_ALLOWED_IN_PROD` no approve).
- Dumps hex das mensagens ISO no artifact do CI passam por máscara de PAN (mesma política de logs do §3.7 do Huginn).

## 11. Observabilidade

- A suíte verifica as métricas do próprio Huginn como parte dos asserts: `huginn_circuit_breaker_state{acquirer}` (CLOSED→OPEN→HALF_OPEN→CLOSED), `huginn_acquirer_pool_active/idle`, `huginn_sip_active`, `huginn_sip_rejected_total{reason}`, `huginn_x202_failed_total`, `huginn_outbox_lag_ms`.
- Dashboard "Homologação Simulador" no Grafana de dev: matriz de jornadas × resultado da última execução (fonte: `homolog.homologation_case_result`), com link para o trace (W3C `trace_id` retornado no response).
- Logs da suíte publicados como artifact do CI (inclui dump hex mascarado das mensagens ISO trocadas, via log do simulador).
- Métrica da própria suíte: `homolog_suite_duration_seconds`, `homolog_suite_flaky_total{case_id}`.

## 12. Critérios de Aceite

```gherkin
Cenário: Ciclo completo de 3 pernas aprovado (E2E-001)
  Dado um merchant de teste roteado para a adquirente SIMULADOR com dialeto ISO 1993
  Quando envio um authorize de crédito com valor "100,00" e sinalizo a conclusão
  Então o Huginn recebe X210 com response_code "00" e responde 200 APPROVED
  E envia a X202 e a transação termina no estado CONFIRMED
  E o evento é publicado no tópico bifrost.payments.transactions com chave igual à idempotency_key

Cenário: Decline pela Regra dos Centavos (E2E-010)
  Dado o mesmo merchant de teste
  Quando envio um authorize com valor "50,51"
  Então o simulador responde X210 com DE39 "51"
  E o Huginn responde 200 DECLINED e registra o estado DECLINED
  E nenhuma X202 é enviada

Cenário: Timeout por flag de TID (E2E-030)
  Dado um TID cadastrado no simulador com a flag TIMEOUT
  Quando envio um authorize card-present
  Então o Huginn responde 504 TIMEOUT em no máximo 14 segundos (context deadline)
  E o estado da transação é TIMEOUT
  E um X420 de desfazimento automático chega ao simulador

Cenário: Circuit breaker abre e fecha (E2E-032/E2E-034)
  Dado o adquirente SIMULADOR_FAST com socket timeout de 3s e um TID com flag TIMEOUT
  Quando envio 20 transações e mais de 50% falham na sliding window
  Então o circuit breaker da adquirente transiciona para OPEN
  E a próxima transação falha em menos de 100ms com 502, sem consumir retries nem enviar ISO
  E após o wait_duration de 30s o circuito passa por HALF_OPEN com 5 chamadas de teste
  E fecha (CLOSED) quando as chamadas com TID saudável são aprovadas

Cenário: Desfazimento antes da confirmação (E2E-020)
  Dado uma transação no estado APPROVED cuja X202 ainda não foi enviada
  Quando envio POST /api/v1/undo com a mesma idempotency_key
  Então o Huginn envia X420 e recebe X430
  E a transação termina no estado UNDONE

Cenário: Blind reversal com dialeto ISO 1987 (E2E-024)
  Dado a suíte executando na variante de dialeto ISO 1987
  Quando envio POST /api/v1/reverse com header "x-failover-origin: cell-01"
  Então o Huginn envia 0400 e recebe 0410
  E a transação é registrada como REVERSED
  E um evento de reconciliação cross-cell é publicado em bifrost.reconciliation

Cenário: SiP absorve indisponibilidade do PostgreSQL (E2E-040)
  Dado o PostgreSQL da Cell derrubado pelo cenário de caos do dev env
  Quando envio um authorize dentro do sip_max_amount do merchant
  Então a transação é aprovada em modo SiP e persistida no buffer criptografado
  E quando o PostgreSQL retorna, o buffer é drenado sem duplicatas (idempotency_key)
  E o ciclo HEALTHY → DEGRADED → DRAINING → HEALTHY é observado na métrica huginn_sip_active

Cenário: X202 resiliente a queda de conexão (E2E-033)
  Dado uma transação APPROVED cujo primeiro envio de X202 perde a conexão TCP
  Quando o scheduler de pending_confirmations executa os retries com backoff
  Então a X202 é entregue e a transação termina CONFIRMED em menos de 60 segundos
  E nenhum evento ConfirmationFailed é publicado
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | Verificação |
| :-- | :-- | :-- | :-- |
| **S1 — Adquirente de teste plugado** | Cadastro `SIMULADOR`/`SIMULADOR_FAST` no Vanir + Routing Rule assinada + conectividade Huginn→simulador com pool e warmup X800 (dialeto ISO 1993) | M | E2E-035 verde manualmente no dev env |
| **S2 — Núcleo financeiro** | Casos E2E-001..005, E2E-010..013 (3 pernas, centavos, idempotência, mTLS negativo) | M | casos verdes nas 2 variantes de dialeto |
| **S3 — Pós-autorização** | Casos E2E-020..025 (undo, refund total/parcial, blind reversal) + matriz de dialeto ISO 1987 completa | M | casos verdes nas 2 variantes |
| **S4 — Resiliência** | Casos E2E-030..034 (timeout tiered, precedência de flags, circuit breaker, X202 store-and-forward) e E2E-040..042 (SiP + caos de PostgreSQL) | G | casos verdes; métricas assertadas |
| **S5 — CI e relatório** | Job obrigatório no CI (gate de merge de `huginn-core`/conector ISO), tabelas `homolog.*`, relatório-matriz como artifact, dashboard Grafana | P | pipeline bloqueia merge com caso vermelho; artifact publicado |

- **DoR (verificável):** SPEC-012 e SPEC-021/022/023 com status `done`; `make dev-up` (SPEC-001) sobe Huginn + simulador + PG16 + Dragonfly + Kafka em um comando; API de cadastro do simulador responde `201` para MID/TID com flag.
- **DoD (verificável):** 100% dos casos da §7.4 automatizados e verdes no CI nas duas variantes de dialeto; relatório de homologação publicado como artifact e persistido em `homolog.*`; flakiness < 1% em 100 execuções; documentação de execução local no README da fase 4.

## 14. Referências

- Fontes legadas transformadas: [`v1/Bifrost/docs/stories/BIF-001/BIF-001.md`](../../v1/Bifrost/docs/stories/BIF-001/BIF-001.md) (regras RULE-001/RULE-002 e DoD do simulador).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (state machine §2.1, pool §3.10, circuit breaker §3.11, SiP §3.4, X202 §3.5, jornadas §5), [`v2/huginn-gap-analysis.md`](../../v2/huginn-gap-analysis.md) (GAP-HUG-001, GAP-HUG-002, GAP-HUG-004, GAP-HUG-005), [`v2/services/vanir.md`](../../v2/services/vanir.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Referências ISO: [`v3/referencias/iso8583/`](../referencias/iso8583/) (Annex E — message classes; Annex F — matching).
