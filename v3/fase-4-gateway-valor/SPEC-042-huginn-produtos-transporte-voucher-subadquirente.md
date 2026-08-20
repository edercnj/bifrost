---
id: SPEC-042
title: "Huginn — Produtos Transporte, Voucher e Sub-Adquirência"
phase: 4
services: [huginn, vanir, muninn]
depends_on: [SPEC-040, SPEC-024]
status: ready
sources:
  - v1/Bifrost/docs/stories/BIF-001/STORY-005.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-006.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-007.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-010.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-011.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-012.md
  - v3/referencias/dialeto-cielo/cielo-matriz-mensagens.md
v2_refs:
  - v2/services/huginn.md
  - v2/services/vanir.md
---

# SPEC-042 — Huginn — Produtos Transporte, Voucher e Sub-Adquirência

## 1. Objetivo

Completar o suporte de primeira classe do Huginn às verticais **transporte (MTT/KFT)**, **voucher (PAT)** e **sub-adquirência (facilitador)**: modelagem de produto/vertical no Routing Rules Engine, Data Elements específicos por produto (agregação, deferred auth, recuperação de débito com aprovação parcial, saldo DE54, Tag 92/soft descriptor), cadastro de sub-adquirentes no Vanir com propagação ao contexto do merchant, e homologação e2e contra o simulador (SPEC-024).

## 2. Valor de Negócio

- **Problema:** as jornadas 5.3, 5.6, 5.7 e 5.8 do Huginn descrevem os payloads, mas faltam peças para operar as verticais de ponta a ponta: o routing engine não conhece `product_type`/vertical como dimensão de regra, a recuperação de débito com aprovação parcial (DE4 modificado) não é tratada, o saldo de voucher (DE54) não é devolvido ao SDK, e não existe cadastro de sub-merchants — os dados do facilitador chegam soltos no payload sem validação contra uma base.
- **Beneficiários:** operadores de transporte (validadores com agregação e recuperação de dívida), merchants PAT (saldo no comprovante, conformidade MCC), facilitadores (sub-merchants cadastrados, soft descriptor correto na fatura — exigência BACEN Circular 3.886 e regras Visa/Mastercard).
- **Métrica de sucesso:** matriz produto × cenário (casos PV-001..PV-016, seção 12) 100% verde contra o simulador no CI; zero transações de facilitador aceitas sem sub-merchant válido (`huginn_sub_merchant_rejected_total` cobre todas as tentativas); aprovação parcial de debt recovery refletida corretamente no valor persistido (`approved_amount`) e no response ao SDK.

## 3. Escopo

- **Routing Rules Engine — dimensão de produto/vertical:** novos `field` nas conditions: `transaction.product` (já derivado do endpoint), `transaction.vertical` (`TRANSIT`, `VOUCHER_FOOD`, `VOUCHER_MEAL`, `RETAIL`, derivada de `transit`/BIN/MCC), `merchant.mcc` e `sub_merchant.mcc`. Permite regras como "voucher → adquirente da bandeira de benefício" e validações como "transit exige MCC 4111/4112/4789".
- **Transporte (STORY-005/006):**
  - validação de MCC de transporte (allowlist configurável no Vanir, default `{4111, 4112, 4789}`; recusa local `TRANSACTION_NOT_PERMITTED` espelhando DE39 `57`);
  - **agregação** (`AGGREGATED` + `aggregation_id`): correlação dos taps do período no `request_metadata` e ODA mandatória (Mastercard);
  - **deferred authorization** (TAP_IN amount=0) com flags no DE60 conforme dialeto;
  - **recuperação de débito** (`DEBT_RECOVERY` + `debt_recovery_original_id`): suporte a **aprovação parcial** — quando a adquirente responde DE39 `00` com DE4 menor que o solicitado, o Huginn persiste `approved_amount` e devolve ao SDK `status: PARTIALLY_APPROVED` com o valor efetivado (série `.80/.81/.85` do simulador — RULE-11).
- **Voucher (STORY-007/012):**
  - repasse do **saldo remanescente (DE54, Additional Amounts)** no response (`voucher_balance`), parseado no formato de 20 caracteres `AA TT CCC S NNNNNNNNNNNN` (account type `60`, amount type `02`, ex.: `6002986C000000005000` = R$ 50,00 credor em BRL); DE54 presente **apenas** em aprovações;
  - validação PAT para facilitadores: voucher alimentação ⇒ `sub_merchant.mcc` compatível com mercado (`5411`); voucher refeição ⇒ restaurante (`5812`) — matriz configurável no Vanir (default: `VOUCHER_FOOD → {5411, 5422, 5441, 5451, 5462, 5499}`, `VOUCHER_MEAL → {5811, 5812, 5813, 5814}`).
- **Sub-adquirência (STORY-010/011/012):**
  - **cadastro de sub-merchants no Vanir** (`/api/v1/merchants/{id}/sub-merchants`), vinculados ao merchant facilitador; dados da seção 4.3 do Huginn (tax_id, mcc, endereço, soft_descriptor); state machine Pending → Active → Suspended → Closed (padrão Vanir);
  - propagação ao **contexto do merchant** no cache L2 via `MasterDataChanged` (tópico `bifrost.masterdata.changes`) — o Huginn valida `payment_facilitator.sub_merchant.id` contra o cadastro (`400 SUB_MERCHANT_NOT_FOUND` se ausente/inativo);
  - montagem por dialeto: DE43 (soft descriptor + localização), DE48-SE26/SE33 (Mastercard), DE62/63 (Visa) e **Tag 92 TLV em DE48** para dialetos que a exigem (padrão do simulador/legado; subcampos `01`=tax_id, `02`=soft descriptor, `03`=MCC — ver exemplo §7.3 e [matriz Cielo](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) para os subcampos 48/61/62/63 por fluxo);
  - coexistência de tags no DE48 (sub-merchant + parcelamento) sem sobrescrita (STORY-011).
- **Testes e2e contra o simulador (SPEC-024):** matriz completa — transporte (MCC válido/inválido, recovery total/parcial/falha `.80/.81/.85`), voucher (saldo DE54 presente só em aprovação; matriz PAT), sub-adquirência (Tag 92 obrigatória para MID facilitador; recusa `30` sem Tag 92) — integrada ao pipeline da SPEC-040.

## 4. Fora de Escopo

- Liquidação/split de valores do facilitador para sub-merchants — pertence ao módulo de liquidação (SPEC-043, `future`).
- Pré-autorização nas verticais (combinação preauth × transit/voucher) — após SPEC-041, se demandado.
- Agregação *offline* de taps no validador (lógica do terminal/Muninn; aqui só a autorização do valor agregado).
- Certificação com adquirentes reais de benefício (Alelo, VR, etc.) — usa o dialeto/parâmetros da SPEC-044 quando priorizada.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-040 | Pipeline de homologação e adquirente de teste registrado |
| Spec | SPEC-024 | Simulador com produtos transporte/voucher/sub-adquirência (STORY-005..007, 010..012) |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Cadastro de sub-merchants, allowlist de MCC, matriz PAT; eventos `MasterDataChanged` |
| Serviço/Infra v2 | [Muninn](../../v2/services/muninn.md) | Exposição de `voucher_balance` e `PARTIALLY_APPROVED` ao PDV/validador |
| Serviço/Infra v2 | [Svalinn](../../v2/services/svalinn.md) | Assinatura das novas Routing Rules (dimensão vertical) |

## 6. Arquitetura e Design

```mermaid
flowchart TD
    Req["Request /debit/authorize\n(transit ou facilitator)"] --> Derive["Deriva vertical\n(transit? BIN? account type?)"]
    Derive --> Val{"VALIDATION rules\npor vertical"}
    Val -- "MCC inválido p/ TRANSIT" --> Block57["400 TRANSACTION_NOT_PERMITTED"]
    Val -- "sub_merchant não cadastrado" --> Block404["400 SUB_MERCHANT_NOT_FOUND"]
    Val -- "MCC x tipo de voucher (PAT)" --> BlockPAT["400 VOUCHER_MCC_MISMATCH"]
    Val -- ok --> Route["ROUTING / COST_OPTIMIZED\n(product, vertical, brand)"]
    Route --> Pack["b8583 pack por dialeto\nDE43/DE48(Tag92)/DE54/DE60/DE62-63"]
    Pack --> Acq["Adquirente (pool TCP)"]
    Acq --> Resp["X210: DE39, DE4 (parcial?), DE54 (saldo)"]
    Resp --> Persist["payment_events\n(approved_amount, voucher_balance_cents)"]
```

Decisões de design:

- **Vertical é derivada, nunca enviada:** `TRANSIT` (campo `transit` presente), `VOUCHER_*` (endpoint voucher + tipo do BIN/matriz PAT), `RETAIL` (default). Mantém o princípio de campos derivados (§2.3 do Huginn).
- **Aprovação parcial é explícita no contrato:** `status: PARTIALLY_APPROVED` só é emitido quando `transit.transaction_type = DEBT_RECOVERY` e DE4 do response < DE4 do request; nos demais casos, divergência de DE4 é erro de protocolo (transação vai a `DECLINED` + alerta `huginn_protocol_error_total{type="de4_mismatch"}`).
- **`PARTIALLY_APPROVED` na state machine:** estado **não-terminal**, comporta-se como `APPROVED` (segue para `CONFIRMED` via X202 do valor aprovado; elegível a undo). Nenhuma transição existente do §2.1 é alterada.
- **Validação de sub-merchant no hot path via cache L2:** o cadastro inteiro do facilitador (sub-merchants ativos) entra no contexto do merchant (`txn:ctx:{merchant_id}:*`), sem consulta extra ao PG no caminho feliz; miss → PG local (réplica de contexto) → repopula L2.
- **Montagem de campos privados por dialeto na b8583:** a decisão MC (DE48-SE26/SE33) vs Visa (DE62/63) vs Tag 92 (dialeto legado/simulador) fica no Dialect, não no domínio — o domínio entrega o objeto `payment_facilitator` canônico (§4.3 do Huginn).

## 7. Contratos

### 7.1 REST

**Deltas no response do authorize (todos os produtos):**

| Campo | Tipo | Presença | Descrição |
| :-- | :-- | :-- | :-- |
| `status` | ENUM | sempre | ganha o valor `PARTIALLY_APPROVED` |
| `approved_amount` | BIGINT | quando difere de `amount` | valor efetivado (DE4 do response), centavos |
| `voucher_balance` | OBJECT | apenas voucher aprovado | `{"currency": "BRL", "amount_cents": 5000}` (parse do DE54) |

Exemplo — response de debt recovery parcial (`POST /api/v1/debit/authorize`, request de 100,81):

```json
{
  "status": "PARTIALLY_APPROVED",
  "authorization_code": "B7C1D2",
  "response_code": "00",
  "response_message": "Recuperação parcial",
  "amount": 10081,
  "approved_amount": 5000,
  "nsu_acquirer": "000000123600",
  "idempotency_key": "3d2f1a00-aaaa-4bbb-8ccc-000000000042",
  "trace_id": "9c21a3e577b34da6a3ce929d0e0e4001",
  "brand": "MASTERCARD",
  "product": "debit",
  "input_mode": "CONTACTLESS_EMV",
  "acquirer_id": "SIMULADOR"
}
```

**Novos códigos 400:** `TRANSACTION_NOT_PERMITTED` (MCC fora da allowlist de transporte), `SUB_MERCHANT_NOT_FOUND` (sub-merchant ausente/inativo no cadastro), `VOUCHER_MCC_MISMATCH` (matriz PAT violada).

**Vanir — CRUD de sub-merchants:**

| Endpoint | Método | Descrição | Códigos |
| :-- | :-- | :-- | :-- |
| `/api/v1/merchants/{id}/sub-merchants` | POST | Cria sub-merchant (estado `Pending` → `Active` após validação de tax_id) | 201, 400 (payload), 404 (merchant), 409 (duplicado por `tax_id`) |
| `/api/v1/merchants/{id}/sub-merchants` | GET | Lista com filtro `?status=&mcc=&page=` | 200 |
| `/api/v1/merchants/{id}/sub-merchants/{subId}` | GET/PUT | Consulta/atualiza (PUT gera `MasterDataChanged`) | 200, 404 |
| `/api/v1/merchants/{id}/sub-merchants/{subId}/status` | PUT | Transição de estado (`Active`/`Suspended`/`Closed`) | 200, 400 `INVALID_STATE_TRANSITION`, 404 |

Exemplo — `POST /api/v1/merchants/MER-FAC-01/sub-merchants`:

```json
{
  "sub_merchant_id": "SUB-000000000001",
  "tax_id": "12345678000199",
  "name": "LOJA01",
  "mcc": "5411",
  "address": "Rua das Flores 100",
  "city": "Sao Paulo",
  "state": "SP",
  "postal_code": "01001-000",
  "country_code": "076",
  "phone": "5511999990000",
  "soft_descriptor": "LOJA01*PAG"
}
```

Response 201: eco do payload + `"status": "Active"`, `"created_at"`.

### 7.2 Eventos Kafka

Sem tópico novo. Alterações de sub-merchant publicam `MasterDataChanged` em **`bifrost.masterdata.changes`** (key = `merchant_id` do facilitador), consumido pelo Huginn para invalidação pontual de `txn:ctx:{merchant_id}:*`:

```json
{
  "event_type": "MasterDataChanged",
  "entity_type": "sub_merchant",
  "entity_id": "SUB-000000000001",
  "merchant_id": "MER-FAC-01",
  "change": "UPDATED",
  "occurred_at": "2026-08-20T15:00:00Z"
}
```

Transações das verticais saem no outbox padrão em **`bifrost.payments.transactions`** (key = `idempotency_key`) com os campos novos `approved_amount` e `voucher_balance_cents`.

### 7.3 ISO 8583

Ver [matriz por produto do dialeto Cielo](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) (subcampos 48/54/60/61/62/63 por fluxo) e [referências ISO](../referencias/iso8583/).

| DE | Uso nesta spec | Direção | Formato/Domínio |
| :-- | :-- | :-- | :-- |
| 3 | Processing code por produto (`002000` débito/voucher; account type `60` p/ voucher no dialeto do simulador) | req/resp (eco) | n 6 |
| 4 | Valor; **aprovação parcial** em DEBT_RECOVERY (response < request) | req/resp | n 12 |
| 18 | MCC (merchant ou sub-merchant) — validação transporte/PAT | req | n 4 (`4111`/`4112`/`4789` transit; `5411`/`5812` PAT) |
| 22 | POS Entry Mode (`071` contactless nos validadores) | req | n 3 |
| 43 | Soft descriptor + nome/cidade/UF do sub-merchant (posicional 25+13+2+2) | req | ans 40 |
| 48 | **Tag 92 TLV** (`01`=tax_id, `02`=soft descriptor, `03`=MCC) e SE26/SE33 (MC); coexistência com tag de parcelamento | req/resp (eco) | LLLVAR TLV |
| 54 | Additional Amounts — saldo voucher, bloco de 20 chars `AA TT CCC S N12` (`60` + `02` + `986` + `C` + saldo) | resp (só aprovação) | an..120 |
| 60 | Flags transit (deferred auth, agregação) conforme dialeto | req | LLLVAR |
| 62/63 | Dados de facilitador no formato Visa / subcampos por fluxo (matriz Cielo) | req/resp (eco) | LLLVAR |

**Exemplo de Tag 92 (STORY-010):** `921C010E123456780001990206LOJA0103045411` — Tag `92` len 28; subtag `01` len 14 (`12345678000199`), subtag `02` len 6 (`LOJA01`), subtag `03` len 4 (`5411`). O eco do DE48 no X210 é validado pela suíte. Ausência da Tag 92 para MID facilitador → DE39 `30` (format error) no simulador; o Huginn bloqueia antes (400 `FACILITATOR_DATA_REQUIRED`/`SUB_MERCHANT_NOT_FOUND`), portanto o `30` só aparece em teste de contorno direto ao socket.

**Recuperação de débito (STORY-006, RULE-11 do simulador):**

| Centavos do request | DE39 | DE4 response | Resultado no Huginn |
| :-- | :-- | :-- | :-- |
| `.80` | `00` | = request | `APPROVED` (recuperação total) |
| `.81` | `00` | < request | `PARTIALLY_APPROVED` + `approved_amount` |
| `.85` | `51` | — | `DECLINED` |

## 8. Modelo de Dados

**Vanir (PostgreSQL Global):**

```sql
-- V42__sub_merchants.sql
CREATE TABLE sub_merchants (
    sub_merchant_id         VARCHAR(15)  PRIMARY KEY,          -- DE48-SE33 / Tag 92 compatível
    facilitator_merchant_id VARCHAR(36)  NOT NULL REFERENCES merchants (merchant_id),
    tax_id                  VARCHAR(14)  NOT NULL,             -- CNPJ/CPF (BACEN 3.886)
    name                    VARCHAR(22)  NOT NULL,
    mcc                     VARCHAR(4)   NOT NULL,
    address                 VARCHAR(48)  NOT NULL,
    city                    VARCHAR(13)  NOT NULL,
    state                   VARCHAR(2)   NOT NULL,
    postal_code             VARCHAR(9)   NOT NULL,
    country_code            VARCHAR(3)   NOT NULL DEFAULT '076',
    phone                   VARCHAR(13),
    soft_descriptor         VARCHAR(13)  NOT NULL,
    status                  VARCHAR(10)  NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending','Active','Suspended','Closed')),
    created_at              TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    UNIQUE (facilitator_merchant_id, tax_id)
);

CREATE INDEX idx_sub_merchants_facilitator
    ON sub_merchants (facilitator_merchant_id, status);

-- Parametrização das verticais (allowlist transporte + matriz PAT)
CREATE TABLE vertical_mcc_rules (
    rule_id     BIGSERIAL PRIMARY KEY,
    vertical    VARCHAR(15) NOT NULL
        CHECK (vertical IN ('TRANSIT','VOUCHER_FOOD','VOUCHER_MEAL')),
    mcc         VARCHAR(4)  NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (vertical, mcc)
);
```

**Huginn (`payment_events` — migration por Cell):**

```sql
-- V42__vertical_fields.sql
ALTER TABLE payment_events
    ADD COLUMN approved_amount        BIGINT,   -- NULL quando igual a amount
    ADD COLUMN voucher_balance_cents  BIGINT;   -- NULL fora de voucher aprovado

ALTER TABLE payment_events DROP CONSTRAINT payment_events_status_check;
ALTER TABLE payment_events ADD CONSTRAINT payment_events_status_check CHECK (status IN
    ('PENDING','APPROVED','CONFIRMED','DECLINED','TIMEOUT','UNDONE','REVERSED','REFUNDED',
     'PENDING_PREAUTH','PRE_AUTHORIZED','PRE_AUTH_CANCELLED','CAPTURE_EXPIRED',
     'PARTIALLY_APPROVED'));
```

`transit_type` e `sub_merchant_id` já existem (§3.6 do Huginn). Retenção/particionamento (pg_partman diário, 90 dias) inalterados. `sub_merchants` entra na trilha de auditoria de master data padrão do Vanir (append-only).

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- Transit mantém o tier agressivo (socket 5s / deadline 7s / SDK 10s) — as validações novas de vertical (allowlist MCC, matriz PAT, sub-merchant) adicionam **< 1ms p99** ao authorize (tudo resolvido em cache L2; zero I/O extra no caminho feliz).
- Voucher e sub-adquirência seguem SLO padrão do authorize (p95 < 150ms, 99,95%).
- Propagação de cadastro/alteração de sub-merchant até o hot path (Vanir → Kafka → invalidação L2): **< 10s p95**.
- Parse do DE54 e montagem da Tag 92: cobertos por golden files na b8583 (byte a byte), sem custo adicional mensurável (> 0,1ms) no pack/unpack.

## 10. Segurança

- Sub-merchant validado contra cadastro do Vanir impede facilitador de inventar lojista (mitiga lavagem de MCC — transaction laundering); `merchant_id` do facilitador continua vindo do certificado mTLS.
- Conformidade BACEN Circular 3.886 (tax_id do sub-merchant obrigatório) validada no cadastro (Vanir) e no hot path (Huginn).
- Dados de sub-merchant não são sensíveis PCI, mas entram na trilha de auditoria de master data (quem cadastrou/alterou, via padrão do Vanir).
- DE54/saldo nunca é logado com PAN correlacionável (mesma política de logs do §3.7); `voucher_balance` não é persistido associado a `pan_token` em claro em nenhum log.
- Ameaça específica: facilitador suspenso continuando a transacionar por cache stale — mitigada pela invalidação por evento + TTL de 3600s como teto (referenciar SPEC-004).

## 11. Observabilidade

- Métricas existentes ampliadas: `huginn_transit_total{mode, txn_type}` ganha label `result`; `huginn_facilitator_total{facilitator_id}` ganha `sub_merchant_present`.
- Novas: `huginn_partial_approval_total{vertical}`, `huginn_partial_approval_delta_cents` (histograma solicitado−aprovado), `huginn_voucher_balance_returned_total`, `huginn_sub_merchant_rejected_total{reason="not_found|inactive|mcc_mismatch"}`, `huginn_vertical_block_total{rule}`, `huginn_protocol_error_total{type="de4_mismatch"}`.
- Dashboard por vertical: TPS, approval rate, parciais, recusas por MCC/PAT — por adquirente.
- Alerta: `huginn_protocol_error_total{type="de4_mismatch"}` > 0 → P2 (adquirente respondendo DE4 divergente fora de debt recovery).

## 12. Critérios de Aceite

```gherkin
Cenário: Transporte com MCC válido aprovado (PV-001)
  Dado um merchant de transporte com MCC "4111" e um tap AGGREGATED com aggregation_id
  Quando envio o authorize de débito com valor "10,00"
  Então a transação é aprovada com response_code "00"
  E o request ISO contém DE18 "4111" e as flags de transit no DE60

Cenário: Varejo bloqueado em validador de transporte (PV-002)
  Dado uma regra VALIDATION de vertical TRANSIT ativa
  Quando envio um authorize com MCC "5411" a partir de um terminal de transporte
  Então recebo 400 TRANSACTION_NOT_PERMITTED sem envio à adquirente

Cenário: Deferred authorization TAP_IN (PV-003)
  Dado um tap TAP_IN com amount 0 e deferred_authorization true
  Quando envio o authorize de débito contactless
  Então o request ISO contém DE4 "000000000000" e a flag de diferimento no DE60
  E a transação termina CONFIRMED após a X202

Cenário: Recuperação de débito com aprovação parcial (PV-004)
  Dado uma transação DEBT_RECOVERY de "100,81" contra o simulador
  Quando a adquirente responde DE39 "00" com DE4 "50,00"
  Então o Huginn responde status PARTIALLY_APPROVED com approved_amount "50,00"
  E payment_events registra amount=10081 e approved_amount=5000
  E a X202 confirma o valor aprovado (5000)

Cenário: Recuperação total e falha de recuperação (PV-005)
  Dado transações DEBT_RECOVERY de "25,80" e "10,85"
  Quando processadas pelo simulador
  Então a de "25,80" termina APPROVED com approved_amount ausente
  E a de "10,85" termina DECLINED com response_code "51"

Cenário: DE4 divergente fora de debt recovery é erro de protocolo (PV-006)
  Dado um authorize comum cuja resposta traz DE4 menor que o request
  Quando o Huginn valida a resposta
  Então a transação termina DECLINED
  E a métrica huginn_protocol_error_total{type="de4_mismatch"} é incrementada

Cenário: Voucher aprovado devolve saldo (PV-007)
  Dado um authorize de voucher aprovado pelo simulador
  Quando o X210 contém DE54 "6002986C000000005000"
  Então o response ao SDK contém voucher_balance de 5000 centavos em BRL
  E quando a transação é recusada o campo voucher_balance está ausente

Cenário: Voucher refeição em MCC de mercado (PAT) (PV-008)
  Dado um facilitador com sub-merchant de MCC "5411"
  Quando envio um voucher refeição para esse sub-merchant
  Então recebo 400 VOUCHER_MCC_MISMATCH sem envio à adquirente

Cenário: Facilitador com sub-merchant não cadastrado (PV-009)
  Dado um merchant facilitador ativo no Vanir
  Quando envio um authorize com payment_facilitator.sub_merchant.id inexistente
  Então recebo 400 SUB_MERCHANT_NOT_FOUND
  E após cadastrar o sub-merchant no Vanir e o MasterDataChanged invalidar o cache
  Então a mesma transação é aceita e o DE48 contém a Tag 92 com tax_id, nome e MCC

Cenário: Sub-merchant suspenso é rejeitado (PV-010)
  Dado um sub-merchant com status Suspended
  Quando envio um authorize referenciando esse sub-merchant
  Então recebo 400 SUB_MERCHANT_NOT_FOUND
  E a métrica huginn_sub_merchant_rejected_total{reason="inactive"} é incrementada

Cenário: Coexistência de tags no DE48 (PV-011)
  Dado um crédito parcelado de facilitador (12 parcelas)
  Quando a mensagem é montada
  Então o DE48 contém a Tag 92 e os dados de parcelamento sem sobrescrita
  E o echo do DE48 no X210 é validado pela suíte

Cenário: Timeout de adquirente no tier transit (PV-012)
  Dado um TID de validador com flag TIMEOUT no simulador
  Quando envio um authorize transit (socket 5s / deadline 7s)
  Então recebo 504 TIMEOUT em no máximo 7 segundos
  E a transação termina no estado TIMEOUT

Cenário: Circuit breaker aberto bloqueia a vertical sem afetar as demais (PV-013)
  Dado o circuit breaker da adquirente de voucher em OPEN (bulkhead isolado)
  Quando envio um voucher e um débito retail roteados para adquirentes distintas
  Então o voucher recebe 502 em menos de 100ms
  E o débito retail é aprovado normalmente

Cenário: SiP com verticais (PV-014)
  Dado o Huginn em modo SiP
  Quando envio um débito transit dentro do sip_max_amount e um DEBT_RECOVERY
  Então o transit é aprovado em SiP e drenado sem duplicata após a recuperação
  E o DEBT_RECOVERY é recusado em SiP (exige resposta online do emissor)

Cenário: Regras de vertical resolvidas em cache (PV-015)
  Dado o contexto do facilitador quente no cache L2
  Quando envio 1000 authorizes de facilitador
  Então nenhuma consulta adicional ao PostgreSQL é feita para validar sub-merchant
  E o p99 do span huginn.validate não excede 1ms sobre o baseline

Cenário: Propagação de cadastro em até 10 segundos (PV-016)
  Dado um sub-merchant recém-criado no Vanir
  Quando o evento MasterDataChanged é publicado em bifrost.masterdata.changes
  Então em até 10 segundos um authorize referenciando o sub-merchant é aceito
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | Verificação |
| :-- | :-- | :-- | :-- |
| **S1 — Vertical no routing** | Fields novos (`transaction.vertical`, `merchant.mcc`, `sub_merchant.mcc`) + derivação + allowlist MCC transporte (tabela `vertical_mcc_rules`) + PV-001/PV-002/PV-015 | M | e2e STORY-005 verde; regra assinada pelo Svalinn avaliada em < 1ms |
| **S2 — Transit avançado** | Deferred auth/agregação (DE60), debt recovery com aprovação parcial (`approved_amount`, `PARTIALLY_APPROVED`, migration `V42__vertical_fields.sql`) + PV-003..PV-006, PV-012 | G | e2e STORY-006 verde (série .80/.81/.85) nas 2 variantes de dialeto |
| **S3 — Voucher/PAT** | Parsing/repasse do DE54, matriz PAT no Vanir + PV-007/PV-008 | M | e2e STORY-007 verde; golden files DE54 na b8583 |
| **S4 — Sub-adquirência** | CRUD `sub_merchants` no Vanir + propagação L2 + validação no hot path + montagem Tag 92/DE43/DE48/DE62-63 por dialeto + PV-009..PV-011, PV-016 | G | e2e STORY-010/011/012 verdes (inclui coexistência de tags e matriz PAT de facilitador) |
| **S5 — Resiliência e fechamento** | PV-013/PV-014 (CB + SiP nas verticais), métricas/dashboard, OpenAPI atualizado | P | matriz produto × cenário 100% verde no CI; sem regressão nas suítes SPEC-040/041 |

- **DoR (verificável):** SPEC-024 com status `done` (simulador respondendo STORY-005..007/010..012 no dev env); SPEC-040 no CI como gate; allowlist de MCC de transporte e matriz PAT aprovadas pelo negócio e registradas em `vertical_mcc_rules`.
- **DoD (verificável):** PV-001..PV-016 verdes no CI nas duas variantes de dialeto; contratos REST atualizados (OpenAPI do Huginn e do Vanir); docs Huginn/Vanir/Muninn atualizados (`PARTIALLY_APPROVED`, `voucher_balance`); zero regressão nas suítes SPEC-040/041.

## 14. Referências

- Fontes legadas transformadas: [`STORY-005`](../../v1/Bifrost/docs/stories/BIF-001/STORY-005.md) (MTT/KFT, MCC 4111/4789, DE39 57), [`STORY-006`](../../v1/Bifrost/docs/stories/BIF-001/STORY-006.md) (debt recovery, série .80/.81/.85, DE4 modificado), [`STORY-007`](../../v1/Bifrost/docs/stories/BIF-001/STORY-007.md) (DE54 20 chars, account type 60, PAT), [`STORY-010`](../../v1/Bifrost/docs/stories/BIF-001/STORY-010.md)/[`STORY-011`](../../v1/Bifrost/docs/stories/BIF-001/STORY-011.md)/[`STORY-012`](../../v1/Bifrost/docs/stories/BIF-001/STORY-012.md) (Tag 92 TLV, coexistência de tags, matriz MCC×voucher 5411/5812, recusa 30).
- Referências v3: [`v3/referencias/dialeto-cielo/cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) (matrizes de bits por produto/fluxo), [`v3/referencias/iso8583/`](../referencias/iso8583/).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (jornadas 5.3, 5.6–5.8; contratos 4.3–4.5; routing §2.4; modelo §3.6), [`v2/services/vanir.md`](../../v2/services/vanir.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
