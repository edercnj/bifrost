---
id: SPEC-041
title: "Huginn — Pré-Autorização e Captura"
phase: 4
services: [huginn, muninn, vanir]
depends_on: [SPEC-040]
status: ready
sources:
  - v1/Bifrost/docs/stories/BIF-001/STORY-008.md
v2_refs:
  - v2/services/huginn.md
  - v2/services/vanir.md
---

# SPEC-041 — Huginn — Pré-Autorização e Captura

## 1. Objetivo

Estender a Transaction State Machine do Huginn com o fluxo **dual-message de pré-autorização (X100) e captura (X200 Sales Completion)**, permitindo que verticais como hotelaria, locadoras e combustível reservem fundos no cartão e confirmem o valor final (total ou parcial) apenas no fechamento. Inclui regras de expiração da reserva, liberação de fundos, idempotência e habilitação por merchant no Vanir.

## 2. Valor de Negócio

- **Problema:** o Huginn opera exclusivamente no modelo single-message TEF (X200 já captura). Merchants HOSP (hotelaria e serviços) não conseguem operar reserva + checkout — hoje precisariam de dois authorizes independentes, com risco de recusa no segundo e dupla sensibilização do limite do portador.
- **Beneficiários:** merchants de hotelaria/locação/combustível (novo produto), Muninn (SDK expõe o fluxo ao PDV), operação (reservas expiradas liberadas automaticamente).
- **Métrica de sucesso:** fluxo 1100 → 1200 homologado ponta a ponta contra o simulador (STORY-008), integrado à suíte da SPEC-040; zero capturas duplicadas ou órfãs em produção-piloto (medido por `huginn_capture_total` vs conciliação); 100% das reservas expiradas liberadas (X400 enviado) em ≤ 1h após o prazo.

## 3. Escopo

- **Novos estados e transições** na state machine (§2.1 do [Huginn](../../v2/services/huginn.md)): `PENDING_PREAUTH`, `PRE_AUTHORIZED`, `CAPTURE_EXPIRED` e `PRE_AUTH_CANCELLED`, com captura desaguando no ciclo existente (`PENDING → APPROVED → CONFIRMED`). Diagrama completo na seção 6.
- **Novos endpoints:** `POST /api/v1/credit/preauthorize` e `POST /api/v1/capture` (pré-auth restrita a crédito nesta entrega).
- **Mapeamento MTI por dialeto (b8583):** X100/X110 (Authorization Request/Response) para a pré-autorização; captura como X200 com referência à pré-auth (DE38 `authorization_code` obrigatório + DE90/dados originais conforme dialeto).
- **Captura total e parcial:** `amount` da captura ≤ valor pré-autorizado; captura única (uma pré-auth → no máximo uma captura). Captura incremental/multi-parcial fica fora de escopo.
- **Expiração e liberação da reserva:** prazo configurável por merchant (`preauth_ttl_hours`, default 168h/7 dias, teto por adquirente); scheduler marca `CAPTURE_EXPIRED` e envia X400 (reversal da pré-auth) para liberar o limite do portador. Cancelamento explícito (`PRE_AUTH_CANCELLED`) via `POST /api/v1/undo` sobre a pré-auth.
- **Idempotência e ownership:** captura usa nova `idempotency_key` + `original_idempotency_key` da pré-auth, com Transaction Ownership (`WHERE ... AND merchant_id = ?` do certificado mTLS), mesmo contrato do refund (§5.11).
- **SiP:** pré-autorização e captura **não elegíveis a stand-in** — fail-fast 503 quando SiP ativo (reserva de fundos exige resposta online do emissor; aprovar offline criaria exposição sem lastro).
- **Vanir:** flags `preauth_enabled` (default false) e `preauth_ttl_hours` (default 168) no contexto operacional do merchant, propagadas via `MerchantUpdated` no tópico `bifrost.masterdata.changes` → invalidação do cache L2.
- Suíte e2e contra o simulador (handler 1100 da STORY-008), acoplada ao pipeline da SPEC-040 (casos PA-001..PA-012, seção 12).

## 4. Fora de Escopo

- Captura incremental e múltiplas capturas parciais por pré-auth (futuro, exige suporte por adquirente).
- Pré-auth em débito/voucher (produtos single-message por natureza no arranjo brasileiro).
- Incremento de pré-autorização (X100 adicional sobre reserva existente).
- Telas/UX do Muninn além da chamada aos novos endpoints (detalhamento no doc do Muninn).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-040 | Pipeline de homologação contra o simulador (o handler 1100 do simulador é o alvo dos testes e2e) |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Flags `preauth_enabled`/`preauth_ttl_hours` no contexto do merchant |
| Serviço/Infra v2 | [Muninn](../../v2/services/muninn.md) | SDK expõe preauthorize/capture ao PDV |
| Serviço/Infra v2 | b8583 (SPEC-012) | Mapeamento X100/X110 nos dialetos 1987/1993/2021 |

## 6. Arquitetura e Design

**State machine estendida — diagrama completo.** Estados e transições v2 (§2.1 do Huginn) preservados integralmente; os novos estados do fluxo dual-message estão à esquerda e desaguam no ciclo single-message existente:

```mermaid
stateDiagram-v2
    [*] --> PENDING: X200 enviado (single-message)
    [*] --> PENDING_PREAUTH: X100 enviado (pré-autorização)

    PENDING_PREAUTH --> PRE_AUTHORIZED: X110 response_code 00 (DE38 gerado)
    PENDING_PREAUTH --> DECLINED: X110 recusou / regra bloqueou
    PENDING_PREAUTH --> TIMEOUT: context deadline excedido

    PRE_AUTHORIZED --> PENDING: capture — X200 com DE38 original
    PRE_AUTHORIZED --> PRE_AUTH_CANCELLED: undo da reserva — X400/X410
    PRE_AUTHORIZED --> CAPTURE_EXPIRED: preauth_ttl_hours excedido — scheduler + X400/X410

    PENDING --> APPROVED: X210 response_code 00
    PENDING --> DECLINED: X210 recusou / regra bloqueou
    PENDING --> TIMEOUT: context deadline excedido

    APPROVED --> CONFIRMED: X202 confirmação enviada
    APPROVED --> UNDONE: X420 desfazimento (antes da confirmação)
    APPROVED --> REVERSED: X400 blind reversal (cross-cell)

    CONFIRMED --> REFUNDED: X200 estorno (pós-liquidação)

    DECLINED --> [*]
    TIMEOUT --> [*]
    UNDONE --> [*]
    REVERSED --> [*]
    PRE_AUTH_CANCELLED --> [*]
    CAPTURE_EXPIRED --> [*]
    CONFIRMED --> [*]
    REFUNDED --> [*]
```

**Estados novos:**

| Estado | Descrição | Terminal? |
| :-- | :-- | :-- |
| `PENDING_PREAUTH` | X100 enviada, aguardando X110 da adquirente | Não |
| `PRE_AUTHORIZED` | Reserva aprovada (X110 `00`, DE38 gerado). Aguardando captura, cancelamento ou expiração | Não |
| `PRE_AUTH_CANCELLED` | Reserva cancelada explicitamente pelo merchant (X400 de liberação enviado) | Sim |
| `CAPTURE_EXPIRED` | `preauth_expires_at` excedido; scheduler enviou X400 de liberação | Sim |

**Transições novas:**

| De → Para | Operação | MTI | Condição |
| :-- | :-- | :-- | :-- |
| [*] → PENDING_PREAUTH | preauthorize | X100 | merchant com `preauth_enabled`, validações §2.2 do Huginn |
| PENDING_PREAUTH → PRE_AUTHORIZED | preauthorize | X110 | `response_code: 00`; grava DE38 e `preauth_expires_at` |
| PENDING_PREAUTH → DECLINED | preauthorize | X110 | recusa da adquirente ou bloqueio por regra |
| PENDING_PREAUTH → TIMEOUT | preauthorize | X100/— | context deadline (tier por `input_mode`) |
| PRE_AUTHORIZED → PENDING | capture | X200 | ownership ok, estado `PRE_AUTHORIZED`, `amount` ≤ reservado; transição única (lock otimista) |
| PRE_AUTHORIZED → PRE_AUTH_CANCELLED | undo | X400/X410 | cancelamento explícito antes da captura |
| PRE_AUTHORIZED → CAPTURE_EXPIRED | scheduler | X400/X410 | `NOW() > preauth_expires_at` |

Decisões de design:

- **Captura reusa o ciclo single-message existente:** a X200 de captura entra no mesmo pipeline (pool, circuit breaker, X202 store-and-forward, outbox). O delta é o lookup da pré-auth (ownership + estado `PRE_AUTHORIZED`) e o carregamento do DE38 original.
- **Correlação:** `authorization_code` (DE38) + `original_idempotency_key`. A dupla captura é rejeitada pela transição de estado (`PRE_AUTHORIZED → PENDING` só ocorre uma vez — `UPDATE ... WHERE status = 'PRE_AUTHORIZED'` com row count 0 na segunda tentativa → `INVALID_STATE_TRANSITION`), espelhando a rejeição `21/25` do simulador (STORY-008).
- **Scheduler de expiração** (Quarkus `@Scheduled`, a cada 5 min, lock distribuído por Cell): varre pré-auths vencidas pelo índice parcial `(status, preauth_expires_at)`, envia X400 de liberação e registra `CAPTURE_EXPIRED`. Reusa a infraestrutura de retry do X202 (`pending_confirmations`, mensagem X400 serializada) para garantir a entrega do reversal — até 10 tentativas; após esgotar, publica `PreauthReleaseFailed` em `bifrost.reconciliation` (alerta P1).
- **Timeout tier:** pré-auth herda o tier por `input_mode` (card-present 12s / CNP 30s) — sem tier novo. Circuit breaker/bulkhead/failover idênticos ao authorize; a pré-auth **não** participa de `COST_OPTIMIZED` com adquirente diferente da captura (captura sempre vai para o `acquirer_id` da pré-auth).

## 7. Contratos

### 7.1 REST

**`POST /api/v1/credit/preauthorize`** — mesmo contrato do authorize (CardData, TerminalInfo, `amount` = estimativa em centavos); header `X-Bifrost-Idempotency-Key` obrigatório.

Response 200 (delta sobre §4.8 do Huginn):

```json
{
  "status": "PRE_AUTHORIZED",
  "authorization_code": "AUTH01",
  "response_code": "00",
  "response_message": "Reserva aprovada",
  "nsu_acquirer": "000000123499",
  "nsu_terminal": "000043",
  "idempotency_key": "9a30b3f2-0d3e-4f6a-8a2e-77aa10c40001",
  "trace_id": "4bf92f3577b34da6a3ce929d0e0e4737",
  "brand": "VISA",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "SIMULADOR",
  "preauth_expires_at": "2026-08-27T14:31:02Z"
}
```

**`POST /api/v1/capture`** — request:

```json
{
  "merchant_id": "MER-HML-0001",
  "original_idempotency_key": "9a30b3f2-0d3e-4f6a-8a2e-77aa10c40001",
  "authorization_code": "AUTH01",
  "amount": 45000
}
```

(nova `idempotency_key` no header; `amount` ≤ valor reservado.)

Response 200:

```json
{
  "status": "APPROVED",
  "authorization_code": "AUTH01",
  "response_code": "00",
  "response_message": "Captura aprovada",
  "nsu_acquirer": "000000123512",
  "idempotency_key": "c1f0aa77-2b9d-4e4b-b7a1-33dd91aa0002",
  "original_idempotency_key": "9a30b3f2-0d3e-4f6a-8a2e-77aa10c40001",
  "amount": 45000,
  "capture_type": "PARTIAL",
  "trace_id": "4bf92f3577b34da6a3ce929d0e0e4738"
}
```

Após o 200, o ciclo segue como no authorize: SDK sinaliza conclusão → X202 → `CONFIRMED`.

**Erros:**

| HTTP | Código | Cenário |
| :-- | :-- | :-- |
| 404 | `TRANSACTION_NOT_FOUND` | pré-auth inexistente **ou** de outro merchant (ownership via mTLS) |
| 400 | `INVALID_STATE_TRANSITION` | dupla captura; captura de pré-auth expirada/cancelada; undo de pré-auth já capturada |
| 400 | `AMOUNT_EXCEEDS_LIMIT` | captura > valor reservado |
| 400 | `PREAUTH_NOT_ENABLED` | merchant sem `preauth_enabled` no Vanir |
| 401 | `CERT_MISMATCH` | mTLS cert binding falhou |
| 502 | `ERROR` | circuit breaker da adquirente aberto (primária e fallback) |
| 503 | — | SiP ativo (pré-auth/captura não elegíveis a stand-in) |
| 504 | `TIMEOUT` | context deadline excedido; SDK pode retentar com a mesma `idempotency_key` |

### 7.2 Eventos Kafka

Sem tópico novo. O outbox (`payment_events`) publica em **`bifrost.payments.transactions`** (key = `idempotency_key`) os novos valores de `operation` (`preauthorize`, `capture`) e `status` (`PENDING_PREAUTH`, `PRE_AUTHORIZED`, `PRE_AUTH_CANCELLED`, `CAPTURE_EXPIRED`); consumidores do Reporting Plane (SPEC-043) devem tolerar os novos estados.

Exemplo — evento de captura publicado:

```json
{
  "event_type": "PaymentEvent",
  "idempotency_key": "c1f0aa77-2b9d-4e4b-b7a1-33dd91aa0002",
  "operation": "capture",
  "status": "CONFIRMED",
  "original_idempotency_key": "9a30b3f2-0d3e-4f6a-8a2e-77aa10c40001",
  "merchant_id": "MER-HML-0001",
  "amount": 45000,
  "currency": "BRL",
  "product": "credit",
  "brand": "VISA",
  "acquirer_id": "SIMULADOR",
  "authorization_code": "AUTH01",
  "created_at": "2026-08-23T10:02:11.000Z"
}
```

Falha definitiva na liberação de reserva → evento em **`bifrost.reconciliation`** (key = `idempotency_key`):

```json
{
  "event_type": "PreauthReleaseFailed",
  "idempotency_key": "9a30b3f2-0d3e-4f6a-8a2e-77aa10c40001",
  "acquirer_id": "SIMULADOR",
  "attempts": 10,
  "reason": "connection_timeout",
  "failed_at": "2026-08-27T15:40:00Z"
}
```

### 7.3 ISO 8583 (ver [referências](../referencias/iso8583/), Annex E/F)

| MTI genérico | ISO 1987 | ISO 1993 | ISO 2021 | Uso |
| :-- | :-- | :-- | :-- | :-- |
| X100/X110 | 0100/0110 | 1100/1110 | 100/110 | Pré-autorização (reserva). DE38 gerado pela adquirente |
| X200/X210 | 0200/0210 | 1200/1210 | 200/210 | Captura (Sales Completion): DE38 **obrigatório** = eco da pré-auth; DE90/campos originais conforme dialeto |
| X400/X410 | 0400/0410 | 1400/1410 | 400/410 | Liberação da reserva (cancelamento explícito ou expiração) |

**Data Elements relevantes por perna:**

| DE | X100 (req) | X110 (resp) | X200 captura (req) | Regra |
| :-- | :-- | :-- | :-- | :-- |
| 2/14/22/23/35/52/55 | conforme InputMode | — | dispensáveis quando o dialeto suporta captura por referência; senão detokenização §3.16 | mesmos mapeamentos do §3.7 do Huginn |
| 3 | `003000` | eco | `003000`/`003800`/`003900` | processing code de crédito |
| 4 | valor estimado | eco | valor final ≤ reservado | captura parcial permitida |
| 11/12/13/37 | gerados | eco | novos (nova transação) | STAN/RRN próprios da captura |
| 38 | — | **gerado** (Auth Code) | **obrigatório** = eco da pré-auth | chave de correlação (STORY-008) |
| 39 | — | `00`/recusa | — (resposta no X210) | RULE-001 no simulador |
| 90 | — | — | dados originais (MTI+STAN+data+adquirente da X100) | quando o dialeto exige (ISO 1987/1993) |

## 8. Modelo de Dados

Sem tabela nova. Migration em `payment_events` (append-only, particionada — PostgreSQL 16, via ferramenta padrão da Cell/CloudNativePG):

```sql
-- V41__preauth_capture.sql
ALTER TABLE payment_events
    ADD COLUMN preauth_expires_at        TIMESTAMPTZ,          -- NULL exceto em pré-auths
    ADD COLUMN original_idempotency_key  VARCHAR(64),          -- captura → pré-auth (também usado por refund)
    ADD COLUMN capture_type              VARCHAR(8)
        CHECK (capture_type IN ('FULL','PARTIAL'));            -- NULL fora de capturas

-- CHECKs recriados com os novos domínios
ALTER TABLE payment_events DROP CONSTRAINT payment_events_status_check;
ALTER TABLE payment_events ADD CONSTRAINT payment_events_status_check CHECK (status IN
    ('PENDING','APPROVED','CONFIRMED','DECLINED','TIMEOUT','UNDONE','REVERSED','REFUNDED',
     'PENDING_PREAUTH','PRE_AUTHORIZED','PRE_AUTH_CANCELLED','CAPTURE_EXPIRED'));

ALTER TABLE payment_events DROP CONSTRAINT payment_events_operation_check;
ALTER TABLE payment_events ADD CONSTRAINT payment_events_operation_check CHECK (operation IN
    ('authorize','confirm','undo','refund','reverse','preauthorize','capture'));

-- Varredura de expiração: índice parcial barato (só reservas em aberto)
CREATE INDEX idx_payment_events_preauth_open
    ON payment_events (preauth_expires_at)
    WHERE status = 'PRE_AUTHORIZED';

-- Lookup da captura pela pré-auth (ownership: sempre combinado com merchant_id)
CREATE INDEX idx_payment_events_original_key
    ON payment_events (original_idempotency_key, merchant_id)
    WHERE original_idempotency_key IS NOT NULL;
```

PK (`id, created_at`), particionamento diário via pg_partman e retenção (90 dias online) **inalterados** — os índices acima são criados por partição pelo template do pg_partman.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- `preauthorize` e `capture` com os mesmos SLOs do authorize: **p95 < 150ms, p99 < 200ms, disponibilidade 99,95%**.
- Overhead do lookup de pré-auth na captura (índice `idx_payment_events_original_key` + cache L2): **< 5ms p99**.
- Scheduler de expiração: reserva vencida liberada (X400 enviado) em **≤ 1h** após `preauth_expires_at` (p99); atraso > 6h → alerta P1; varredura de 100k reservas em aberto em < 60s.
- Novos estados publicados no outbox com o mesmo `huginn_outbox_lag_ms` (< 5s warning).

## 10. Segurança

- Ownership obrigatório na captura e no cancelamento (`merchant_id` do certificado mTLS, nunca do payload) — mesmo padrão do §2.2 do Huginn.
- Pré-auth fora do SiP elimina exposição de reserva offline (referenciar modelo de ameaças da SPEC-004).
- `authorization_code` não é segredo, mas sozinho não autoriza captura: exige mTLS do merchant dono + `original_idempotency_key`.
- PCI-DSS: captura não reapresenta PAN quando o dialeto permite captura por referência (DE38/DE90); quando o dialeto exige DE2, aplica-se a detokenização em memória segura (§3.16).
- Rate limiting por merchant (token bucket, §3.3) aplicado aos dois endpoints novos.

## 11. Observabilidade

- Métricas novas: `huginn_preauth_total{result}`, `huginn_capture_total{result, type="full|partial"}`, `huginn_preauth_open_amount_cents` (gauge de reservas em aberto), `huginn_preauth_expired_total`, `huginn_preauth_release_failed_total` (X400 de liberação falhou — alerta P1 se > 0 em 1h), `huginn_preauth_expiry_scan_duration_seconds`.
- Spans OTel: `huginn.preauthorize` e `huginn.capture` com as mesmas fases do authorize (§3.9: validate/route/serialize/roundtrip/deserialize/persist).
- Dashboard: funil pré-auth → captura (taxa de conversão, tempo médio até captura, curva de expiração), reservas em aberto por adquirente.
- Alertas: `PENDING_PREAUTH` acumulando (> 10 por 5 min) → investigar adquirente; divergência entre `huginn_preauth_expired_total` e X400 entregues → reconciliação.

## 12. Critérios de Aceite

```gherkin
Cenário: Pré-autorização aprovada (PA-001)
  Dado um merchant com preauth_enabled=true no Vanir
  Quando envio POST /api/v1/credit/preauthorize com valor "500,00"
  Então o Huginn envia X100 e recebe X110 com response_code "00" e DE38
  E a transação fica no estado PRE_AUTHORIZED com preauth_expires_at preenchido
  E o evento com operation "preauthorize" é publicado em bifrost.payments.transactions

Cenário: Captura parcial dentro da reserva (PA-002)
  Dado uma pré-auth PRE_AUTHORIZED de "500,00" com authorization_code "AUTH01"
  Quando envio POST /api/v1/capture com valor "450,00" e o authorization_code "AUTH01"
  Então o Huginn envia X200 com DE38="AUTH01" e recebe X210 aprovado
  E o response contém capture_type "PARTIAL"
  E a transação segue o ciclo até CONFIRMED após a X202

Cenário: Dupla captura rejeitada (PA-003)
  Dado uma pré-auth já capturada
  Quando envio uma nova captura com outra idempotency_key para a mesma pré-auth
  Então recebo 400 INVALID_STATE_TRANSITION e nenhuma mensagem ISO é enviada

Cenário: Captura acima do valor reservado (PA-004)
  Dado uma pré-auth PRE_AUTHORIZED de "500,00"
  Quando envio uma captura de "600,00"
  Então recebo 400 AMOUNT_EXCEEDS_LIMIT e nenhuma mensagem ISO é enviada

Cenário: Captura de pré-auth de outro merchant (PA-005)
  Dado uma pré-auth criada pelo merchant A
  Quando o merchant B envia a captura com o authorization_code correto
  Então recebo 404 TRANSACTION_NOT_FOUND (ownership pelo certificado mTLS)

Cenário: Expiração libera a reserva (PA-006)
  Dado uma pré-auth PRE_AUTHORIZED cujo preauth_expires_at já passou
  Quando o scheduler de expiração executa
  Então o Huginn envia X400 de liberação à adquirente e recebe X410
  E a transação termina no estado CAPTURE_EXPIRED
  E a captura enviada em seguida recebe 400 INVALID_STATE_TRANSITION

Cenário: Cancelamento explícito da reserva (PA-007)
  Dado uma pré-auth PRE_AUTHORIZED
  Quando envio POST /api/v1/undo com a idempotency_key da pré-auth
  Então o Huginn envia X400 e a transação termina PRE_AUTH_CANCELLED

Cenário: Merchant sem a feature habilitada (PA-008)
  Dado um merchant com preauth_enabled=false
  Quando envio POST /api/v1/credit/preauthorize
  Então recebo 400 PREAUTH_NOT_ENABLED sem envio à adquirente

Cenário: Timeout da adquirente na pré-autorização (PA-009)
  Dado o TID do simulador com flag TIMEOUT
  Quando envio POST /api/v1/credit/preauthorize card-present
  Então recebo 504 TIMEOUT em até 14 segundos
  E a transação termina no estado TIMEOUT sem reserva pendurada (X400 de segurança enviado)

Cenário: Circuit breaker aberto na captura (PA-010)
  Dado o circuit breaker da adquirente SIMULADOR_FAST em OPEN
  Quando envio POST /api/v1/capture de uma pré-auth dessa adquirente
  Então recebo 502 em menos de 100ms, sem failover para outra adquirente
  E a pré-auth permanece PRE_AUTHORIZED (captura pode ser retentada)

Cenário: Pré-auth e captura bloqueadas em modo SiP (PA-011)
  Dado o Huginn em modo SiP (circuit breaker do PostgreSQL aberto)
  Quando envio POST /api/v1/credit/preauthorize e POST /api/v1/capture
  Então recebo 503 nas duas chamadas sem gravação no buffer SiP

Cenário: Falha persistente na liberação da reserva (PA-012)
  Dado uma reserva expirada cuja adquirente recusa conexão em todas as tentativas
  Quando o retry de X400 esgota as 10 tentativas
  Então o evento PreauthReleaseFailed é publicado em bifrost.reconciliation
  E a métrica huginn_preauth_release_failed_total dispara alerta P1
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | Verificação |
| :-- | :-- | :-- | :-- |
| **S1 — Domínio e dados** | Estados/transições novos no domain layer, migration `V41__preauth_capture.sql`, flags `preauth_enabled`/`preauth_ttl_hours` no Vanir com propagação `MerchantUpdated` → invalidação L2 | M | testes de unidade da state machine (transições inválidas rejeitadas); flag propaga em < 10s no dev env |
| **S2 — Pré-autorização** | Endpoint `preauthorize` + mapeamento X100/X110 por dialeto na b8583 + PA-001/PA-008/PA-009 contra o simulador (fluxo 1100 da STORY-008) | M | casos verdes nas 2 variantes de dialeto |
| **S3 — Captura** | Endpoint `capture` (total/parcial, ownership, idempotência, dupla captura, DE38/DE90) + PA-002..PA-005, PA-010 | G | casos verdes; zero dupla captura em teste de concorrência (2 capturas simultâneas → 1 sucesso + 1 `INVALID_STATE_TRANSITION`) |
| **S4 — Expiração e operação** | Scheduler de expiração com lock, cancelamento explícito, retry de X400 via `pending_confirmations`, PA-006/PA-007/PA-011/PA-012, métricas e dashboard | M | casos verdes; reserva expirada liberada em ≤ 1h no teste acelerado (`preauth_ttl_hours` = 0.01) |

- **DoR (verificável):** SPEC-040 com status `done` (pipeline e2e no CI); handler 1100 do simulador respondendo no dev env; decisão de correlação (DE38 + `original_idempotency_key`) validada com golden files da b8583 nas versões 1987/1993.
- **DoD (verificável):** PA-001..PA-012 verdes no CI nas duas variantes de dialeto; documentação do Huginn (state machine §2.1 estendida), Muninn e Vanir atualizada; sem regressão na suíte da SPEC-040; OpenAPI dos dois endpoints publicado.

## 14. Referências

- Fontes legadas transformadas: [`v1/Bifrost/docs/stories/BIF-001/STORY-008.md`](../../v1/Bifrost/docs/stories/BIF-001/STORY-008.md) (domínio 1100/captura, correlação por Auth Code, rejeição de dupla captura com `21`/`25`).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (state machine §2.1 estendida, ownership §2.2, X202 §3.5, timeout §3.1, secure memory §3.16), [`v2/services/vanir.md`](../../v2/services/vanir.md) (configuração operacional do merchant), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Referências ISO: [`v3/referencias/iso8583/`](../referencias/iso8583/) (Annex E — message classes; Annex F — matching de mensagens, incl. DE90/original data elements).
