---
id: SPEC-022
title: "Simulador — Cancelamento/Desfazimento (1420) e Pré-Autorização/Captura (1100/1200)"
phase: 2
services: [simulador]
depends_on: [SPEC-021]
status: proposed
sources:
  - v1/Bifrost/docs/stories/BIF-001/BIF-001.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-004.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-008.md
v2_refs:
  - v2/services/huginn.md
  - v2/02-padroes-globais.md
---

# SPEC-022 — Simulador — Cancelamento/Desfazimento (1420) e Pré-Autorização/Captura (1100/1200)

## 1. Objetivo

Completar o ciclo de vida transacional do `bifrost-simulator` com dois fluxos com estado: **Reversal (1420 → 1430)**, que localiza a transação original via DE 90 e a marca como estornada, e **Pré-Autorização (1100 → 1110)** seguida de **Captura via 1200 referenciada**, com máquina de estados `PENDING → CAPTURED`, expiração de pré-autorizações e suporte a captura de valor parcial. Isso permite certificar os fluxos `undo`, `reverse` e `confirm` do Huginn.

## 2. Valor de Negócio

- **Problema:** o desfazimento automático pós-timeout e o ciclo pré-auth/captura são os fluxos mais sensíveis do Huginn (integridade financeira) e hoje não há como exercitá-los de forma determinística, incluindo os cenários de erro (original não encontrada, dupla captura, valor divergente).
- **Beneficiários:** QA/certificação do Huginn (fluxos `X420`, `X400`, `confirm`), times de hotelaria/locadoras (HOSP), suporte.
- **Métrica de sucesso:** suíte do Huginn cobre autorização → timeout → desfazimento e pré-auth → captura (total, parcial, duplicada, expirada) apenas com o simulador.

## 3. Escopo

- Handler `1420 → 1430` com parser do DE 90 (Original Data Elements) e **matching** da transação original conforme os princípios de [ISO 8583 Annex F — Message and Transaction Matching](../referencias/iso8583/ISO_8583_2021_Annex_F_Message_and_Transaction_Matching.md).
- Atualização de status da original para `REVERSED`; resposta `00` (sucesso) ou `25` (Unable to Locate Record).
- Cenários de erro do cancelamento: original não encontrada (`25`), já cancelada (`94` — duplicated reversal), valor divergente da original (`64` — Original amount incorrect).
- Handler `1100 → 1110`: aprova via Regra dos Centavos, gera Auth Code e cria registro `PENDING`.
- Captura via `1200` referenciada (DE 38 obrigatório): localiza a pré-auth `PENDING`, aceita valor final `<=` valor reservado (captura parcial), transiciona para `CAPTURED`.
- **Expiração de pré-auth:** job que expira registros `PENDING` após TTL configurável (default 7 dias; configurável em minutos para testes); captura de pré-auth expirada é recusada.
- Rejeições da captura: pré-auth inexistente (`25`), já capturada (`94`), valor maior que o reservado (`64`), expirada (`54` — Expired).
- Idempotência dos três MTIs (retransmissão devolve a mesma resposta).

## 4. Fora de Escopo

- Refund/estorno pós-liquidação (`1220` advice ou MTI de crédito ao portador) — fase futura, se a certificação exigir.
- Reversal parcial (DE 95 Replacement Amounts) — futuro; nesta entrega o 1420 desfaz o valor integral.
- Regras de timeout por TID/MID — [SPEC-023](SPEC-023-simulador-cadastro-estabelecimentos.md) (mas o desfazimento gerado pelo Huginn após um timeout da SPEC-023 é exercitado aqui).
- Produtos especiais (transporte, voucher, sub-adquirência) — [SPEC-024](SPEC-024-simulador-produtos-especiais.md).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-021 | Tabela `transactions`, Regra dos Centavos, geração de RRN/Auth Code. |
| Serviço/Infra v2 | PostgreSQL 16 | Máquina de estados e índice de busca por STAN + data + TID. |
| Serviço/Infra v2 | Huginn (consumidor) | Fluxos `undo`/`reverse`/`confirm` do Huginn são os clientes certificados. |

## 6. Arquitetura e Design

### 6.1 Desfazimento (1420)

Chave de matching primária: **Original STAN + Original Date (MMDDhhmmss) + Terminal ID**, extraída do DE 90 (Annex F da norma descreve o matching por data elements da mensagem original).

```mermaid
sequenceDiagram
    participant POS as Huginn/POS
    participant Sim as Simulador
    participant DB as PostgreSQL 16

    POS->>Sim: 1420 [DE 90 = "1200" + STAN + Date + AcqID + FwdID]
    Sim->>Sim: parse DE 90
    Sim->>DB: SELECT original (stan, date, terminal_id)
    alt encontrada e status = COMPLETED
        Sim->>DB: UPDATE status = REVERSED (novo evento append)
        Sim-->>POS: 1430 (DE 39 = "00")
    else já REVERSED
        Sim-->>POS: 1430 (DE 39 = "94")
    else valor divergente
        Sim-->>POS: 1430 (DE 39 = "64")
    else não encontrada
        Sim-->>POS: 1430 (DE 39 = "25")
    end
```

### 6.2 Pré-Autorização e Captura (1100 → 1110, depois 1200)

```mermaid
stateDiagram-v2
    [*] --> PENDING : 1100 aprovado (gera Auth Code)
    PENDING --> CAPTURED : 1200 com DE 38 válido e valor <= reservado
    PENDING --> EXPIRED : TTL excedido (job de expiração)
    PENDING --> REVERSED : 1420 referenciando a pré-auth
    CAPTURED --> REVERSED : 1420 referenciando a captura
    EXPIRED --> [*]
```

Decisões:

- A captura é um `1200` comum com **DE 38 mandatório**; o dispatcher da SPEC-021 detecta a presença de correlação (DE 38 casando com pré-auth `PENDING`) e roteia para o fluxo de captura.
- Captura parcial: valor final `<=` reservado é aceito; o registro guarda `amount` (reservado) e `captured_amount` (final).
- Estados evoluem por **novos eventos append-only** em `transaction_events`, preservando o modelo somente-INSERT da plataforma; a visão corrente é materializada em `transactions.status`.

## 7. Contratos

- **REST / Kafka:** N/A.
- **ISO 8583:**

**Mapa de bits 1420 → 1430:**

| Bit | Nome | Formato | Req (1420) | Resp (1430) | Origem / Regra |
| :-- | :-- | :-- | :-- | :-- | :-- |
| MTI | Message Type | n 4 | M | M | **Generate** (`1430`) |
| 2 | PAN | n..19 | M | M | **Echo** |
| 4 | Amount | n 12 | M | M | **Echo** (comparado ao da original) |
| 11 | STAN | n 6 | M | M | **Echo** (novo STAN do 1420) |
| 39 | Response Code | an 2 | - | M | **Generate** (`00`/`25`/`64`/`94`) |
| 90 | Original Data Elements | n 42 | M | M | **Echo** (chave de matching) |

**Estrutura do DE 90 (42 dígitos):** pos 1-4 MTI original (`1200`), pos 5-10 STAN original, pos 11-20 data/hora original (`MMDDhhmmss`), pos 21-31 Acquirer ID original, pos 32-42 Forwarding ID original.

**Mapa de bits 1100 → 1110 (pré-auth) e 1200 captura:**

| Bit | 1100 | 1110 | 1200 (captura) | 1210 | Regra |
| :-- | :-- | :-- | :-- | :-- | :-- |
| MTI | M | M (`1110`) | M | M (`1210`) | **Generate** |
| 4 | M (valor estimado) | M | M (valor final `<=` reservado) | M | Parcial permitido |
| 38 | - | **Generate** | **M** (Auth da pré-auth) | **Echo** | Chave de correlação |
| 39 | - | **Generate** (Centavos) | - | **Generate** (`00`/`25`/`54`/`64`/`94`) | - |
| 90 | - | - | O | O | Referência opcional à original |

## 8. Modelo de Dados

Evolução do schema da SPEC-021 (PostgreSQL 16):

```sql
ALTER TABLE transactions
    ADD COLUMN captured_amount NUMERIC(12,2),
    ADD COLUMN expires_at      TIMESTAMPTZ;
-- status passa a aceitar: COMPLETED | PENDING | CAPTURED | REVERSED | EXPIRED

CREATE TABLE transaction_events (
    id             BIGINT GENERATED ALWAYS AS IDENTITY,
    transaction_id BIGINT      NOT NULL,
    event_type     TEXT        NOT NULL, -- AUTHORIZED | PRE_AUTHORIZED | CAPTURED | REVERSED | EXPIRED
    amount         NUMERIC(12,2),
    stan           CHAR(6),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

CREATE INDEX idx_tx_matching ON transactions (stan, terminal_id, created_at);
CREATE INDEX idx_tx_auth_code ON transactions (auth_code) WHERE status = 'PENDING';
```

- Índice parcial por `auth_code` para correlação de captura O(1).
- Job de expiração roda a cada minuto (`@Scheduled`), gerando eventos `EXPIRED`.

## 9. Requisitos Não-Funcionais

Herda [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência:** matching do 1420 e correlação da captura em < 1s p99 (query indexada).
- **Consistência:** transições de estado atômicas (transação de banco); dupla captura concorrente resulta em exatamente uma `CAPTURED` e uma rejeição `94`.
- **Expiração:** precisão de ±1 min sobre o TTL configurado.

## 10. Segurança

- Herda o perímetro de laboratório da SPEC-020 (rede de teste, sem exposição externa; ameaças conforme SPEC-004).
- PAN mascarado na persistência (herda SPEC-021).
- Integridade: transições de estado apenas via handlers ISO ou job de expiração — sem endpoint administrativo que altere estado (evita certificação contaminada).

## 11. Observabilidade

- **Métricas:** `simulator_reversals_total{response_code}`, `simulator_preauth_total{response_code}`, `simulator_captures_total{response_code,partial}`, `simulator_preauth_expired_total`, `simulator_matching_duration_seconds`.
- **Traces:** span do 1420/captura com atributos `iso.original_stan`, `iso.match_result`; link para o trace da transação original quando localizável.
- **Logs:** todo mismatch (não encontrada, valor divergente, dupla captura) logado com as chaves de busca usadas.
- **Dashboard:** "Simulador — Ciclo de Vida" com funil pré-auth → captura/expiração e taxa de matching de reversals.

## 12. Critérios de Aceite

```gherkin
Cenário: Desfazimento com sucesso
  Dado que existe uma transação 1200 aprovada com STAN 123456
  Quando recebo um 1420 com DE 90 referenciando o STAN 123456
  Então devo responder 1430 com Response Code "00"
  E a transação original deve estar marcada como REVERSED no banco

Cenário: Desfazimento de transação inexistente
  Dado que recebo um 1420 com DE 90 referenciando um STAN 999999 inexistente
  Quando processo o desfazimento
  Então devo responder 1430 com Response Code "25" (Unable to Locate Record)

Cenário: Desfazimento duplicado
  Dado uma transação já marcada como REVERSED
  Quando recebo um segundo 1420 referenciando a mesma original
  Então devo responder 1430 com Response Code "94"
  E o estado da transação não deve mudar

Cenário: Desfazimento com valor divergente
  Dado uma transação original aprovada com valor "100.00"
  Quando recebo um 1420 referenciando-a com DE 4 = "90.00"
  Então devo responder 1430 com Response Code "64" (Original amount incorrect)

Cenário: Pré-autorização com sucesso
  Dado que recebo 1100 com valor "500.00"
  Quando aprovada pela Regra dos Centavos
  Então devo retornar 1110 com Auth Code gerado
  E a transação deve ficar com status PENDING no banco

Cenário: Captura parcial de pré-autorização
  Dado uma pré-auth PENDING de "500.00" com Auth Code "XYZ123"
  Quando recebo 1200 com Auth Code "XYZ123" e valor "450.00"
  Então devo aprovar a captura com "00"
  E o status deve mudar para CAPTURED com captured_amount = 450.00

Cenário: Captura com valor acima do reservado
  Dado uma pré-auth PENDING de "500.00"
  Quando recebo 1200 de captura com valor "600.00"
  Então devo recusar com Response Code "64"

Cenário: Dupla captura
  Dado uma pré-auth já CAPTURED com Auth Code "XYZ123"
  Quando recebo novo 1200 de captura com o mesmo Auth Code
  Então devo recusar com Response Code "94"

Cenário: Captura de pré-autorização expirada
  Dado uma pré-auth PENDING com TTL de 1 minuto já excedido
  Quando o job de expiração marca a transação como EXPIRED
  E recebo um 1200 de captura referenciando seu Auth Code
  Então devo recusar com Response Code "54" (Expired)
```

## 13. Plano de Entrega

- Fatias sugeridas:
  1. Parser DE 90 + matching + 1420 fluxo feliz e `25`.
  2. Cenários de erro do reversal (`94`, `64`) + eventos append-only.
  3. Handler 1100 + estado PENDING.
  4. Captura via 1200 (total/parcial) + rejeições (`25`/`64`/`94`).
  5. Job de expiração + `54`.
- **DoR:** SPEC-021 entregue; estrutura do DE 90 validada com o Huginn; TTL default de pré-auth acordado; matriz de RCs de erro aprovada.
- **DoD:** cobertura > 90%; integração fim-a-fim (authorize → reversal → check status; 1100 → captura → dupla captura); teste de concorrência de dupla captura; 100% das mensagens persistidas.

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/STORY-004.md`, `v1/Bifrost/docs/stories/BIF-001/STORY-008.md`.
- Norma: [`../referencias/iso8583/ISO_8583_2021_Annex_F_Message_and_Transaction_Matching.md`](../referencias/iso8583/ISO_8583_2021_Annex_F_Message_and_Transaction_Matching.md), [`Annex C`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md).
- Documentos v2: [`../../v2/services/huginn.md`](../../v2/services/huginn.md) (fluxos undo/reverse/confirm), [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
