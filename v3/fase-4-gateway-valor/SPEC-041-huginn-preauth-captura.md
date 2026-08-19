---
id: SPEC-041
title: "Huginn — Pré-Autorização e Captura"
phase: 4
services: [huginn, muninn, vanir]
depends_on: [SPEC-040]
status: proposed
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
- **Métrica de sucesso:** fluxo 1100 → 1200 homologado ponta a ponta contra o simulador (STORY-008); zero capturas duplicadas ou órfãs em produção-piloto; reservas expiradas liberadas em ≤ 1h após o prazo.

## 3. Escopo

- **Novos estados e transições** na state machine (§2.1 do [Huginn](../../v2/services/huginn.md)): `PRE_AUTHORIZED`, `CAPTURE_EXPIRED` e `PRE_AUTH_CANCELLED`, com captura desaguando no ciclo existente (`PENDING → APPROVED → CONFIRMED`).
- **Novos endpoints:** `POST /api/v1/credit/preauthorize` e `POST /api/v1/capture` (pré-auth restrita a crédito nesta entrega).
- **Mapeamento MTI por dialeto (b8583):** X100/X110 (Authorization Request/Response) para a pré-autorização; captura como X200 com referência à pré-auth (DE38 `authorization_code` obrigatório + DE90/dados originais conforme dialeto).
- **Captura total e parcial:** `amount` da captura ≤ valor pré-autorizado; captura única (uma pré-auth → no máximo uma captura). Captura incremental/multi-parcial fica fora de escopo.
- **Expiração e liberação da reserva:** prazo configurável por merchant (`preauth_ttl_hours`, default 168h/7 dias, teto por adquirente); scheduler marca `CAPTURE_EXPIRED` e envia X400 (reversal da pré-auth) para liberar o limite do portador. Cancelamento explícito (`PRE_AUTH_CANCELLED`) via `POST /api/v1/undo` sobre a pré-auth.
- **Idempotência e ownership:** captura usa nova `idempotency_key` + `original_idempotency_key` da pré-auth, com Transaction Ownership (`WHERE ... AND merchant_id = ?` do certificado mTLS), mesmo contrato do refund (§5.11).
- **SiP:** pré-autorização e captura **não elegíveis a stand-in** — fail-fast 503 quando SiP ativo (reserva de fundos exige resposta online do emissor; aprovar offline criaria exposição sem lastro).
- **Vanir:** flag `preauth_enabled` (default false) e `preauth_ttl_hours` no contexto do merchant, propagados via `MerchantUpdated` → invalidação do cache L2.
- Suíte e2e contra o simulador (handler 1100 da STORY-008), acoplada ao pipeline da SPEC-040.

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

Extensão da state machine — estados existentes preservados, novos estados em destaque:

```mermaid
stateDiagram-v2
    [*] --> PENDING_PREAUTH: X100 enviado à adquirente
    PENDING_PREAUTH --> PRE_AUTHORIZED: X110 response_code 00 (DE38 gerado)
    PENDING_PREAUTH --> DECLINED: X110 recusou / regra bloqueou
    PENDING_PREAUTH --> TIMEOUT: context deadline excedido

    PRE_AUTHORIZED --> PENDING: capture — X200 com DE38 original
    PRE_AUTHORIZED --> PRE_AUTH_CANCELLED: undo da reserva (X400)
    PRE_AUTHORIZED --> CAPTURE_EXPIRED: preauth_ttl_hours excedido (scheduler + X400)

    PENDING --> APPROVED: X210 response_code 00
    APPROVED --> CONFIRMED: X202 confirmação

    DECLINED --> [*]
    TIMEOUT --> [*]
    PRE_AUTH_CANCELLED --> [*]
    CAPTURE_EXPIRED --> [*]
    CONFIRMED --> [*]
```

Decisões de design:

- **Captura reusa o ciclo single-message existente:** a X200 de captura entra no mesmo pipeline (pool, circuit breaker, X202 store-and-forward, outbox). O delta é o lookup da pré-auth (ownership + estado `PRE_AUTHORIZED`) e o carregamento do DE38 original.
- **Correlação:** `authorization_code` (DE38) + `original_idempotency_key`. A dupla captura é rejeitada pela transição de estado (`PRE_AUTHORIZED → PENDING` só ocorre uma vez; segunda tentativa recebe `INVALID_STATE_TRANSITION`), espelhando a rejeição `21/25` do simulador.
- **Scheduler de expiração** (Quarkus `@Scheduled`, 5 min): varre `payment_events` por pré-auths vencidas (consulta na partição quente + índice por status/created_at), envia X400 de liberação e registra `CAPTURE_EXPIRED`. Reusa a infraestrutura de retry do X202 para garantir a entrega do reversal.
- **Timeout tier:** pré-auth herda o tier por `input_mode` (card-present 12s / CNP 30s) — sem tier novo.

## 7. Contratos

- **REST:**

| Endpoint | Método | Request (delta) | Response (delta) |
| :-- | :-- | :-- | :-- |
| `/api/v1/credit/preauthorize` | POST | mesmo contrato do authorize (CardData, TerminalInfo, amount = estimativa) | `status: PRE_AUTHORIZED`, `authorization_code`, `preauth_expires_at` |
| `/api/v1/capture` | POST | `original_idempotency_key`, `authorization_code`, `amount` (≤ reservado), nova `idempotency_key` | `status: APPROVED/DECLINED`, ciclo segue para CONFIRMED via X202 |

  Erros específicos: 404 `TRANSACTION_NOT_FOUND` (ownership), 400 `INVALID_STATE_TRANSITION` (dupla captura, pré-auth expirada), 400 `AMOUNT_EXCEEDS_LIMIT` (captura > reserva), 400 `PREAUTH_NOT_ENABLED` (merchant sem a flag), 503 (SiP ativo).

- **Eventos Kafka:** sem tópico novo — `payment_events` (outbox) ganha os novos valores de `operation`/`status`; consumidores do Reporting Plane (SPEC-043) devem tolerar os novos estados.
- **ISO 8583** (ver [referências](../referencias/iso8583/)):

| MTI genérico | ISO 1987 | ISO 1993 | ISO 2021 | Uso |
| :-- | :-- | :-- | :-- | :-- |
| X100/X110 | 0100/0110 | 1100/1110 | 100/110 | Pré-autorização (reserva). DE38 gerado pela adquirente |
| X200/X210 | 0200/0210 | 1200/1210 | 200/210 | Captura (Sales Completion): DE38 **obrigatório** = eco da pré-auth; DE90/campos originais conforme dialeto |
| X400/X410 | 0400/0410 | 1400/1410 | 400/410 | Liberação da reserva (cancelamento explícito ou expiração) |

## 8. Modelo de Dados

Sem tabela nova. Alterações em `payment_events` (append-only, particionada — PostgreSQL 16):

| Alteração | Detalhe |
| :-- | :-- |
| `operation` | novos valores: `preauthorize`, `capture` |
| `status` CHECK | novos valores: `PENDING_PREAUTH`, `PRE_AUTHORIZED`, `PRE_AUTH_CANCELLED`, `CAPTURE_EXPIRED` |
| `preauth_expires_at TIMESTAMPTZ` | NULL exceto em pré-auths; base do scheduler de expiração |
| Índice parcial | `(status, preauth_expires_at) WHERE status = 'PRE_AUTHORIZED'` para a varredura de expiração |

Migration via ferramenta padrão da Cell (CloudNativePG); retenção/particionamento inalterados.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- `preauthorize` e `capture` com os mesmos SLOs do authorize (p95 < 150ms, 99.95%).
- Scheduler de expiração: reserva vencida liberada (X400 enviado) em ≤ 1h após `preauth_expires_at`; atraso > 6h → alerta P1.

## 10. Segurança

- Ownership obrigatório na captura e no cancelamento (`merchant_id` do certificado mTLS, nunca do payload) — mesmo padrão do §2.2 do Huginn.
- Pré-auth fora do SiP elimina exposição de reserva offline (referenciar modelo de ameaças da SPEC-004).
- `authorization_code` não é segredo, mas sozinho não autoriza captura: exige mTLS do merchant dono + `original_idempotency_key`.
- PCI-DSS: captura não reapresenta PAN quando o dialeto permite captura por referência; quando o dialeto exige DE2, aplica-se a detokenização em memória segura (§3.16).

## 11. Observabilidade

- Métricas novas: `huginn_preauth_total{result}`, `huginn_capture_total{result, type="full|partial"}`, `huginn_preauth_open_amount_cents` (gauge de reservas em aberto), `huginn_preauth_expired_total`, `huginn_preauth_release_failed_total` (X400 de liberação falhou — alerta P1 se > 0 em 1h).
- Spans OTel: `huginn.preauthorize` e `huginn.capture` com as mesmas fases do authorize (§3.9).
- Dashboard: funil pré-auth → captura (taxa de conversão, tempo médio até captura, curva de expiração).

## 12. Critérios de Aceite

```gherkin
Cenário: Pré-autorização aprovada
  Dado um merchant com preauth_enabled=true no Vanir
  Quando envio POST /api/v1/credit/preauthorize com valor "500,00"
  Então o Huginn envia X100 e recebe X110 com response_code "00" e DE38
  E a transação fica no estado PRE_AUTHORIZED com preauth_expires_at preenchido

Cenário: Captura parcial dentro da reserva
  Dado uma pré-auth PRE_AUTHORIZED de "500,00" com authorization_code "AUTH01"
  Quando envio POST /api/v1/capture com valor "450,00" e o authorization_code "AUTH01"
  Então o Huginn envia X200 com DE38="AUTH01" e recebe X210 aprovado
  E a transação segue o ciclo até CONFIRMED após a X202

Cenário: Dupla captura rejeitada
  Dado uma pré-auth já capturada
  Quando envio uma nova captura com outra idempotency_key para a mesma pré-auth
  Então recebo 400 INVALID_STATE_TRANSITION e nenhuma mensagem ISO é enviada

Cenário: Captura acima do valor reservado
  Dado uma pré-auth PRE_AUTHORIZED de "500,00"
  Quando envio uma captura de "600,00"
  Então recebo 400 AMOUNT_EXCEEDS_LIMIT

Cenário: Expiração libera a reserva
  Dado uma pré-auth PRE_AUTHORIZED cujo preauth_expires_at já passou
  Quando o scheduler de expiração executa
  Então o Huginn envia X400 de liberação à adquirente
  E a transação termina no estado CAPTURE_EXPIRED

Cenário: Pré-auth bloqueada em modo SiP
  Dado o Huginn em modo SiP (circuit breaker do PostgreSQL aberto)
  Quando envio POST /api/v1/credit/preauthorize
  Então recebo 503 sem gravação no buffer SiP

Cenário: Merchant sem a feature habilitada
  Dado um merchant com preauth_enabled=false
  Quando envio POST /api/v1/credit/preauthorize
  Então recebo 400 PREAUTH_NOT_ENABLED
```

## 13. Plano de Entrega

- **Fatia 1:** estados/transições novos no domain layer + migration de `payment_events` + flag no Vanir com propagação de cache.
- **Fatia 2:** endpoint `preauthorize` + mapeamento X100/X110 por dialeto na b8583 + e2e contra o simulador (fluxo 1100 da STORY-008).
- **Fatia 3:** endpoint `capture` (total/parcial, ownership, idempotência, dupla captura) + e2e 1100 → 1200.
- **Fatia 4:** scheduler de expiração + cancelamento explícito + métricas/dashboard.
- **DoR:** SPEC-040 entregue (pipeline e2e); handler 1100 do simulador disponível; definição de correlação (DE38 + original_idempotency_key) validada com a b8583.
- **DoD:** cenários da seção 12 verdes no CI nas duas variantes de dialeto; documentação do Huginn/Muninn/Vanir atualizada; sem regressão na suíte da SPEC-040.

## 14. Referências

- Fontes legadas transformadas: [`v1/Bifrost/docs/stories/BIF-001/STORY-008.md`](../../v1/Bifrost/docs/stories/BIF-001/STORY-008.md) (domínio 1100/captura, correlação por Auth Code, rejeição de dupla captura).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (state machine §2.1 estendida, ownership §2.2, X202 §3.5, timeout §3.1), [`v2/services/vanir.md`](../../v2/services/vanir.md) (configuração operacional do merchant), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Referências ISO: [`v3/referencias/iso8583/`](../referencias/iso8583/) (Annex E — message classes; Annex F — matching de mensagens).
