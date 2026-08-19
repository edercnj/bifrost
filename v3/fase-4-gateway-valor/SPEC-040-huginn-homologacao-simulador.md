---
id: SPEC-040
title: "Huginn — Homologação contra o Simulador (Adquirente de Teste)"
phase: 4
services: [huginn, simulador]
depends_on: [SPEC-012, SPEC-021, SPEC-022, SPEC-023]
status: proposed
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
- **Métrica de sucesso:** suíte e2e verde no CI cobrindo 100% das jornadas transacionais da [seção 5 do Huginn](../../v2/services/huginn.md); cenários de falha (timeout, decline, circuit breaker aberto, SiP) reproduzíveis com um comando.

## 3. Escopo

- Cadastro do simulador como adquirente `SIMULADOR` no Vanir, roteável via Routing Rules (`ROUTING` estática apontando merchants de teste para `SIMULADOR`).
- Conector ISO 8583 do Huginn falando com o simulador via **pool TCP persistente** (parâmetros da [seção 3.10](../../v2/services/huginn.md)), com dialeto b8583 configurável por ambiente: **ISO 1993 (1xxx)** como default do simulador e **ISO 1987 (0xxx)** como variante de regressão do dialeto.
- Suíte e2e cobrindo:
  - **3 pernas:** X200 → X210 → X202 (authorize + confirmação), incluindo store-and-forward da X202 (`pending_confirmations`);
  - **Desfazimento:** X420/X430 antes da confirmação (APPROVED → UNDONE);
  - **Blind reversal:** X400/X410 com header `x-failover-origin` (cenário cross-cell);
  - **Echo:** X800/X810 como health probe do pool (`validation_interval`) e no warmup de startup.
- Cenários de erro dirigidos pelas regras do simulador (épico [BIF-001](../../v1/Bifrost/docs/stories/BIF-001/BIF-001.md)):
  - **RULE-001 (Regra dos Centavos):** `xx,00` → aprovada (`00`), `xx,51` → saldo insuficiente (`51`), `xx,05` → erro genérico (`05`);
  - **RULE-002 (Flag TIMEOUT por TID/MID):** sleep de 35s (ou drop de conexão) forçando o timeout tiered do Huginn (card-present 12s / CNP 30s / transit 5s) e, em sequência, a abertura do **circuit breaker** por adquirente (sliding window 20 calls, 50% failure — [GAP-HUG-002](../../v2/huginn-gap-analysis.md));
  - **SiP:** derrubada controlada do PostgreSQL da Cell no dev env para validar o ciclo HEALTHY → DEGRADED → DRAINING → HEALTHY com drenagem idempotente pós-recuperação.
- Execução da suíte no dev env (SPEC-001, Docker Compose/K8s local) e como job obrigatório no CI (gate de merge para mudanças no `huginn-core` e no conector ISO 8583).
- Relatório de homologação gerado pela suíte (matriz jornada × dialeto × resultado).

## 4. Fora de Escopo

- Fluxos de pré-autorização/captura X100 — cobertos pela SPEC-041.
- Produtos transporte, voucher e sub-adquirência contra o simulador — cobertos pela SPEC-042 (que depende da SPEC-024).
- Dialetos proprietários de adquirentes reais (ex.: Cielo) — a gestão de dialetos/parâmetros é a SPEC-044; a certificação com adquirente real fica fora do v3 fase 4.
- Testes de carga/performance (a suíte é funcional; benchmark é iniciativa separada).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-012 | Dialetos ISO 1987/1993 na b8583 (pack/unpack usado pelos dois lados) |
| Spec | SPEC-021, SPEC-022, SPEC-023 | Simulador operacional: socket/echo, fluxos financeiros 1200/1210, cancelamento/desfazimento 1420 |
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
- **Flags de comportamento no simulador via cadastro de MID/TID** (STORY-009 do épico): a suíte provisiona MIDs/TIDs com flag `TIMEOUT` para os cenários de resiliência, sem alterar payloads.
- **Asserts em três planos:** resposta REST (contrato da seção 4.8 do Huginn), estado em `payment_events` (state machine 2.1) e persistência no banco do simulador (100% das requests/responses salvas — DoD global do BIF-001).

## 7. Contratos

- **REST:** nenhum endpoint novo. A suíte consome os endpoints existentes do Huginn (`/api/v1/{credit|debit|voucher}/authorize`, `/api/v1/undo`, `/api/v1/refund`, `/api/v1/reverse`) e a API de cadastro do simulador (MID/TID + flags).
- **Eventos Kafka:** nenhum tópico novo. A suíte assina `bifrost.transactions.<stamp>.<cell>` (outbox) e `bifrost.reconciliation` (eventos `ConfirmationFailed` e reconciliação cross-cell) para asserts assíncronos.
- **ISO 8583:** MTIs exercitados (X-notation; ver [referências ISO 8583](../referencias/iso8583/)):

| MTI genérico | ISO 1987 | ISO 1993 | Fluxo validado |
| :-- | :-- | :-- | :-- |
| X200/X210 | 0200/0210 | 1200/1210 | authorize (crédito à vista/parcelado, débito, refund) |
| X202 | 0202 | 1202 | confirmação (advice, store-and-forward) |
| X420/X430 | 0420/0430 | 1420/1430 | desfazimento pré-confirmação |
| X400/X410 | 0400/0410 | 1400/1410 | blind reversal cross-cell |
| X800/X810 | 0800/0810 | 1800/1810 | echo test (health probe do pool + warmup) |

## 8. Modelo de Dados

N/A — nenhuma tabela nova. A suíte valida as tabelas existentes do Huginn (`payment_events` particionada, `pending_confirmations`, `cross_cell_reconciliation`) e usa o banco do simulador (PostgreSQL 16) apenas como fonte de asserts.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- Suíte e2e completa (2 dialetos × todas as jornadas) executa em **< 10 min** no CI (cenários de timeout usam socket timeout reduzido por override de adquirente — ex.: 3s — para não esperar 35s reais em todos os casos; ao menos 1 cenário valida o tier real de card-present).
- Flakiness < 1%: cenários assíncronos (X202 retry, drenagem SiP, outbox) usam polling com deadline, nunca sleeps fixos.

## 10. Segurança

- mTLS entre suíte e Huginn com certificados de teste emitidos pela cadeia de dev do Svalinn (SPEC-004); cert binding `merchant_id` validado inclusive nos cenários negativos (`CERT_MISMATCH`).
- PANs de teste (BIN ranges reservados de homologação) — nunca PANs reais; `pan_token` de teste gerado pelo fluxo padrão.
- O adquirente `SIMULADOR` só existe em ambientes não-produtivos: regra de validação no Vanir impede seu cadastro em Stamps de produção.

## 11. Observabilidade

- A suíte verifica as métricas do próprio Huginn como parte dos asserts: `huginn_circuit_breaker_state{acquirer="SIMULADOR"}` (transição CLOSED→OPEN→HALF_OPEN→CLOSED), `huginn_acquirer_pool_active/idle`, `huginn_sip_active`, `huginn_x202_failed_total`, `huginn_outbox_lag_ms`.
- Dashboard "Homologação Simulador" no Grafana de dev: matriz de jornadas × resultado da última execução, com link para o trace (W3C `trace_id` retornado no response).
- Logs da suíte publicados como artifact do CI (inclui dump hex das mensagens ISO trocadas, via log do simulador).

## 12. Critérios de Aceite

```gherkin
Cenário: Ciclo completo de 3 pernas aprovado
  Dado um merchant de teste roteado para a adquirente SIMULADOR com dialeto ISO 1993
  Quando envio um authorize de crédito com valor "100,00" e sinalizo a conclusão
  Então o Huginn recebe X210 com response_code "00" e responde APPROVED
  E envia a X202 e a transação termina no estado CONFIRMED
  E o evento é publicado no tópico Kafka do outbox

Cenário: Decline pela Regra dos Centavos
  Dado o mesmo merchant de teste
  Quando envio um authorize com valor "50,51"
  Então o simulador responde X210 com DE39 "51"
  E o Huginn responde 200 DECLINED e registra o estado DECLINED

Cenário: Timeout por flag de TID abre o circuit breaker
  Dado um TID cadastrado no simulador com a flag TIMEOUT
  Quando envio transações suficientes para preencher a sliding window de 20 chamadas com mais de 50% de falha
  Então o circuit breaker da adquirente SIMULADOR transiciona para OPEN
  E a próxima transação falha rápido sem consumir retries
  E após o wait_duration o circuito passa por HALF_OPEN e fecha com TIDs saudáveis

Cenário: Desfazimento antes da confirmação
  Dado uma transação no estado APPROVED cuja X202 ainda não foi enviada
  Quando envio POST /api/v1/undo com a mesma idempotency_key
  Então o Huginn envia X420 e recebe X430
  E a transação termina no estado UNDONE

Cenário: Blind reversal com dialeto ISO 1987
  Dado a suíte executando na variante de dialeto ISO 1987
  Quando envio POST /api/v1/reverse com header "x-failover-origin: cell-01"
  Então o Huginn envia 0400 e recebe 0410
  E a transação é registrada como REVERSED

Cenário: SiP absorve indisponibilidade do PostgreSQL
  Dado o PostgreSQL da Cell derrubado pelo cenário de caos do dev env
  Quando envio um authorize dentro do sip_max_amount do merchant
  Então a transação é aprovada em modo SiP e persistida no buffer criptografado
  E quando o PostgreSQL retorna, o buffer é drenado sem duplicatas (idempotency_key)
```

## 13. Plano de Entrega

- **Fatia 1:** cadastro do adquirente `SIMULADOR` (Vanir + Routing Rule assinada) e conectividade Huginn→simulador com pool + warmup X800, dialeto ISO 1993.
- **Fatia 2:** suíte e2e das 3 pernas + decline por centavos (RULE-001) + desfazimento X420.
- **Fatia 3:** blind reversal X400 + matriz de dialeto ISO 1987.
- **Fatia 4:** cenários de resiliência — flag TIMEOUT (RULE-002) → timeout tiered → circuit breaker; caos de PostgreSQL → SiP + drenagem.
- **Fatia 5:** integração no CI (gate de merge) + relatório de homologação + dashboard.
- **DoR:** SPEC-012 e SPEC-021/022/023 entregues; dev env (SPEC-001) sobe Huginn + simulador + infra com um comando.
- **DoD:** suíte verde no CI nas duas variantes de dialeto; todos os cenários da seção 12 automatizados; relatório de homologação publicado como artifact; documentação de execução local no README da fase 4.

## 14. Referências

- Fontes legadas transformadas: [`v1/Bifrost/docs/stories/BIF-001/BIF-001.md`](../../v1/Bifrost/docs/stories/BIF-001/BIF-001.md) (regras RULE-001/RULE-002 e DoD do simulador).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (state machine §2.1, pool §3.10, circuit breaker §3.11, SiP §3.4, X202 §3.5, jornadas §5), [`v2/huginn-gap-analysis.md`](../../v2/huginn-gap-analysis.md) (GAP-HUG-001, GAP-HUG-002, GAP-HUG-004, GAP-HUG-005), [`v2/services/vanir.md`](../../v2/services/vanir.md), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Referências ISO: [`v3/referencias/iso8583/`](../referencias/iso8583/).
