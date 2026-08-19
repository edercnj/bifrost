---
id: SPEC-042
title: "Huginn — Produtos Transporte, Voucher e Sub-Adquirência"
phase: 4
services: [huginn, vanir, muninn]
depends_on: [SPEC-040, SPEC-024]
status: proposed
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
- **Métrica de sucesso:** matriz produto × cenário 100% verde contra o simulador; zero transações de facilitador aceitas sem sub-merchant válido; aprovação parcial de debt recovery refletida corretamente no valor persistido e no response ao SDK.

## 3. Escopo

- **Routing Rules Engine — dimensão de produto/vertical:** novos `field` nas conditions: `transaction.product` (já derivado do endpoint), `transaction.vertical` (`TRANSIT`, `VOUCHER_FOOD`, `VOUCHER_MEAL`, `RETAIL`, derivada de `transit`/BIN/MCC), `merchant.mcc` e `sub_merchant.mcc`. Permite regras como "voucher → adquirente da bandeira de benefício" e validações como "transit exige MCC 4111/4112/4789".
- **Transporte (STORY-005/006):**
  - validação de MCC de transporte (allowlist configurável no Vanir; recusa local `TRANSACTION_NOT_PERMITTED` espelhando DE39 `57`);
  - **agregação** (`AGGREGATED` + `aggregation_id`): correlação dos taps do período no `request_metadata` e ODA mandatória (Mastercard);
  - **deferred authorization** (TAP_IN amount=0) com flags no DE60 conforme dialeto;
  - **recuperação de débito** (`DEBT_RECOVERY` + `debt_recovery_original_id`): suporte a **aprovação parcial** — quando a adquirente responde DE39 `00` com DE4 menor que o solicitado, o Huginn persiste `approved_amount` e devolve ao SDK `status: PARTIALLY_APPROVED` com o valor efetivado.
- **Voucher (STORY-007/012):**
  - repasse do **saldo remanescente (DE54, Additional Amounts)** no response (`voucher_balance`), parseado no formato `AA TT CCC S NNNNNNNNNNNN` (account type 60, amount type 02);
  - validação PAT para facilitadores: voucher alimentação ⇒ `sub_merchant.mcc` compatível com mercado (ex.: 5411); voucher refeição ⇒ restaurante (ex.: 5812) — matriz configurável no Vanir.
- **Sub-adquirência (STORY-010/011/012):**
  - **cadastro de sub-merchants no Vanir** (`/api/v1/merchants/{id}/sub-merchants`), vinculados ao merchant facilitador; dados da seção 4.3 do Huginn (tax_id, mcc, endereço, soft_descriptor);
  - propagação ao **contexto do merchant** no cache L2 via `MasterDataChanged` — o Huginn valida `payment_facilitator.sub_merchant.id` contra o cadastro (`400 SUB_MERCHANT_NOT_FOUND` se ausente/inativo);
  - montagem por dialeto: DE43 (soft descriptor + localização), DE48-SE26/SE33 (Mastercard), DE62/63 (Visa) e **Tag 92 TLV em DE48** para dialetos que a exigem (padrão do simulador/legado, ver [matriz Cielo](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) para os subcampos 48/61/62/63 por fluxo);
  - coexistência de tags no DE48 (sub-merchant + parcelamento) sem sobrescrita.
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
    Resp --> Persist["payment_events\n(approved_amount, voucher_balance)"]
```

Decisões de design:

- **Vertical é derivada, nunca enviada:** `TRANSIT` (campo `transit` presente), `VOUCHER_*` (endpoint voucher + tipo do BIN/matriz PAT), `RETAIL` (default). Mantém o princípio de campos derivados (§2.3 do Huginn).
- **Aprovação parcial é explícita no contrato:** `status: PARTIALLY_APPROVED` só é emitido quando `transit.transaction_type = DEBT_RECOVERY` e DE4 do response < DE4 do request; nos demais casos, divergência de DE4 é erro de protocolo (transação vai a DECLINED + alerta).
- **Validação de sub-merchant no hot path via cache L2:** o cadastro inteiro do facilitador (sub-merchants ativos) entra no contexto do merchant (`txn:ctx:*`), sem consulta extra ao PG no caminho feliz.
- **Montagem de campos privados por dialeto na b8583:** a decisão MC (DE48-SE26/SE33) vs Visa (DE62/63) vs Tag 92 (dialeto legado/simulador) fica no Dialect, não no domínio — o domínio entrega o objeto `payment_facilitator` canônico.

## 7. Contratos

- **REST (deltas):**
  - Response do authorize ganha `approved_amount` (presente quando difere de `amount`) e `voucher_balance` (`{currency, amount_cents}`, presente apenas em voucher aprovado); novo `status: PARTIALLY_APPROVED`.
  - Novos códigos 400: `TRANSACTION_NOT_PERMITTED`, `SUB_MERCHANT_NOT_FOUND`, `VOUCHER_MCC_MISMATCH`.
  - Vanir: `POST/GET/PUT /api/v1/merchants/{id}/sub-merchants` (CRUD, state machine Pending → Active → Suspended → Closed).
- **Eventos Kafka:** `MasterDataChanged` passa a cobrir alterações de sub-merchants (invalidação de `txn:ctx:{merchant_id}:*`); sem tópico novo.
- **ISO 8583** (ver [matriz por produto do dialeto Cielo](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) e [referências ISO](../referencias/iso8583/)):

| DE | Uso nesta spec | Direção |
| :-- | :-- | :-- |
| 4 | Aprovação parcial em DEBT_RECOVERY (response < request) | resp |
| 18 | MCC (merchant ou sub-merchant) — validação transporte/PAT | req |
| 43 | Soft descriptor + nome/cidade/UF do sub-merchant | req |
| 48 | Tag 92 TLV (`01`=tax_id, `02`=soft descriptor, `03`=MCC) e SE26/SE33 (MC) | req/resp (echo) |
| 54 | Additional Amounts — saldo voucher (`6002986C…`, 20 chars) | resp |
| 60 | Flags transit (deferred auth, agregação) conforme dialeto | req |
| 62/63 | Dados de facilitador no formato Visa / subcampos por fluxo (matriz Cielo) | req/resp |

## 8. Modelo de Dados

- **Vanir (PostgreSQL Global):** nova tabela `sub_merchants` (`id`, `facilitator_merchant_id` FK, `tax_id`, `name`, `mcc`, `address/city/state/postal_code/country_code`, `soft_descriptor`, `status`, `created_at/updated_at`), índice por `(facilitator_merchant_id, status)`.
- **Huginn (`payment_events`):** novos campos `approved_amount BIGINT` (NULL quando igual a `amount`) e `voucher_balance_cents BIGINT` (NULL fora de voucher); `transit_type` e `sub_merchant_id` já existem (§3.6). `status` CHECK ganha `PARTIALLY_APPROVED` (não-terminal; segue para CONFIRMED como o APPROVED).
- Retenção/particionamento inalterados.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- Transit mantém o tier agressivo (socket 5s / deadline 7s / SDK 10s) — as validações novas de vertical não podem adicionar > 1ms p99 (tudo resolvido em cache L2).
- Voucher e sub-adquirência seguem SLO padrão do authorize (p95 < 150ms).

## 10. Segurança

- Sub-merchant validado contra cadastro do Vanir impede facilitador de inventar lojista (mitiga lavagem de MCC — transaction laundering); `merchant_id` do facilitador continua vindo do certificado mTLS.
- Conformidade BACEN Circular 3.886 (tax_id do sub-merchant obrigatório) validada no cadastro (Vanir) e no hot path (Huginn).
- Dados de sub-merchant não são sensíveis PCI, mas entram na trilha de auditoria de master data (quem cadastrou/alterou, via padrão do Vanir).
- DE54/saldo nunca é logado com PAN correlacionável (mesma política de logs do §3.7).

## 11. Observabilidade

- Métricas existentes ampliadas: `huginn_transit_total{mode, txn_type}` ganha label `result`; `huginn_facilitator_total{facilitator_id}` ganha `sub_merchant_present`.
- Novas: `huginn_partial_approval_total{vertical}`, `huginn_partial_approval_delta_cents` (histograma solicitado−aprovado), `huginn_voucher_balance_returned_total`, `huginn_sub_merchant_rejected_total{reason}`, `huginn_vertical_block_total{rule}`.
- Dashboard por vertical: TPS, approval rate, parciais, recusas por MCC/PAT — por adquirente.

## 12. Critérios de Aceite

```gherkin
Cenário: Transporte com MCC válido aprovado
  Dado um merchant de transporte com MCC "4111" e um tap AGGREGATED com aggregation_id
  Quando envio o authorize de débito com valor "10,00"
  Então a transação é aprovada com response_code "00"
  E o request ISO contém DE18 "4111" e as flags de transit no DE60

Cenário: Varejo bloqueado em validador de transporte
  Dado uma regra VALIDATION de vertical TRANSIT ativa
  Quando envio um authorize com MCC "5411" a partir de um terminal de transporte
  Então recebo 400 TRANSACTION_NOT_PERMITTED sem envio à adquirente

Cenário: Recuperação de débito com aprovação parcial
  Dado uma transação DEBT_RECOVERY de "100,81" contra o simulador
  Quando a adquirente responde DE39 "00" com DE4 "50,00"
  Então o Huginn responde status PARTIALLY_APPROVED com approved_amount "50,00"
  E payment_events registra amount=10081 e approved_amount=5000

Cenário: Voucher aprovado devolve saldo
  Dado um authorize de voucher aprovado pelo simulador
  Quando o X210 contém DE54 "6002986C000000005000"
  Então o response ao SDK contém voucher_balance de R$ 50,00 em BRL
  E quando a transação é recusada o campo voucher_balance está ausente

Cenário: Voucher refeição em MCC de mercado (PAT)
  Dado um facilitador com sub-merchant de MCC "5411"
  Quando envio um voucher refeição para esse sub-merchant
  Então recebo 400 VOUCHER_MCC_MISMATCH

Cenário: Facilitador com sub-merchant não cadastrado
  Dado um merchant facilitador ativo no Vanir
  Quando envio um authorize com payment_facilitator.sub_merchant.id inexistente
  Então recebo 400 SUB_MERCHANT_NOT_FOUND
  E após cadastrar o sub-merchant no Vanir e o MasterDataChanged invalidar o cache
  Então a mesma transação é aceita e o DE48 contém a Tag 92 com tax_id, nome e MCC

Cenário: Coexistência de tags no DE48
  Dado um crédito parcelado de facilitador (12 parcelas)
  Quando a mensagem é montada
  Então o DE48 contém a Tag 92 e os dados de parcelamento sem sobrescrita
  E o echo do DE48 no X210 é validado pela suíte
```

## 13. Plano de Entrega

- **Fatia 1:** dimensão vertical no routing engine (fields novos + derivação) + validação de MCC transporte + e2e STORY-005.
- **Fatia 2:** deferred auth/agregação (DE60) + debt recovery com aprovação parcial (`approved_amount`, `PARTIALLY_APPROVED`) + e2e STORY-006.
- **Fatia 3:** parsing/repasse do DE54 (saldo voucher) + e2e STORY-007.
- **Fatia 4:** cadastro de sub-merchants no Vanir + propagação L2 + validação no hot path + montagem Tag 92/DE43/DE48/DE62-63 por dialeto + e2e STORY-010/011/012 (inclui matriz PAT).
- **DoR:** SPEC-024 entregue (simulador com os produtos); SPEC-040 no CI; matriz PAT e allowlist de MCC aprovadas pelo negócio.
- **DoD:** matriz produto × cenário verde no CI; contratos REST atualizados (OpenAPI); docs Huginn/Vanir/Muninn atualizados; sem regressão nas suítes SPEC-040/041.

## 14. Referências

- Fontes legadas transformadas: [`STORY-005`](../../v1/Bifrost/docs/stories/BIF-001/STORY-005.md) (MTT/KFT, MCC), [`STORY-006`](../../v1/Bifrost/docs/stories/BIF-001/STORY-006.md) (debt recovery, aprovação parcial), [`STORY-007`](../../v1/Bifrost/docs/stories/BIF-001/STORY-007.md) (DE54, PAT), [`STORY-010`](../../v1/Bifrost/docs/stories/BIF-001/STORY-010.md)/[`STORY-011`](../../v1/Bifrost/docs/stories/BIF-001/STORY-011.md)/[`STORY-012`](../../v1/Bifrost/docs/stories/BIF-001/STORY-012.md) (Tag 92, coexistência de tags, matriz MCC×voucher).
- Referências v3: [`v3/referencias/dialeto-cielo/cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) (matrizes de bits por produto/fluxo), [`v3/referencias/iso8583/`](../referencias/iso8583/).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (jornadas 5.3, 5.6–5.8; contratos 4.3–4.5; routing §2.4), [`v2/services/vanir.md`](../../v2/services/vanir.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
