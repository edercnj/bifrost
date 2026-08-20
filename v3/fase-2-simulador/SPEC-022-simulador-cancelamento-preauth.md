---
id: SPEC-022
title: "Simulador — Cancelamento/Desfazimento (1420) e Pré-Autorização/Captura (1100/1200)"
phase: 2
services: [simulador]
depends_on: [SPEC-021]
status: ready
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

**Regras de matching (aplicadas nesta ordem; match estrito, sem fallback):**

1. **Parse do DE 90:** tamanho ≠ 42 ou caracteres não numéricos ⇒ `1430` com DE 39 = `30` (Format Error), sem consulta ao banco.
2. **Busca:** `stan = STAN original (DE 90 pos 5-10)` **e** `terminal_id = DE 41 do 1420`, com `created_at` na janela `[agora − 24h, agora]` e o `MMDDhhmmss` derivado do `created_at` (UTC) da candidata igual ao do DE 90 (pos 11-20). A janela de 24h elimina a ambiguidade de virada de ano inerente ao formato `MMDDhhmmss`.
3. **Cardinalidade:** 0 candidatas ⇒ `25`; > 1 candidata (STAN reutilizado dentro da janela) ⇒ usa a mais recente e loga WARN com as chaves.
4. **Valor:** DE 4 do `1420` deve ser **igual** ao `amount` da original (reversal integral — DE 95 fora de escopo) ⇒ divergência ⇒ `64`.
5. **Estado:** `COMPLETED`/`PENDING`/`CAPTURED` ⇒ reversão aceita (`00`, status → `REVERSED`); `REVERSED` ⇒ `94`; `EXPIRED` ⇒ `25` (pré-auth expirada não é reversível).

**Idempotência do 1420:** retransmissão do mesmo `1420` (mesma chave `STAN do 1420 + DE 7 + TID`) devolve a resposta original (inclusive `00`), sem gerar novo evento — distinta do caso `94`, que é um **segundo** desfazimento com STAN novo.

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
- **Expiração:** parâmetro `simulator.preauth.ttl-minutes` (default `10080` = 7 dias; configurável em minutos para testes). Job `@Scheduled` a cada 60s marca `PENDING` com `expires_at < now()` como `EXPIRED` (precisão ±1 min). `expires_at = created_at + TTL` é gravado na criação da pré-auth.
- Estados evoluem por **novos eventos append-only** em `transaction_events`, preservando o modelo somente-INSERT da plataforma; a visão corrente é materializada em `transactions.status`.

## 7. Contratos

- **REST / Kafka:** N/A.
- **ISO 8583:**

**Mapa de bits 1420 → 1430:**

| Bit | Nome | Formato | Req (1420) | Resp (1430) | Origem / Regra |
| :-- | :-- | :-- | :-- | :-- | :-- |
| MTI | Message Type | n 4 | M | M | **Generate** (`1430`) |
| 2 | PAN | n..19 | M | M | **Echo** |
| 4 | Amount | n 12 | M | M | **Echo** (comparado ao da original — igualdade exata) |
| 7 | Transmission Date/Time | n 10 | M | M | **Echo** |
| 11 | STAN | n 6 | M | M | **Echo** (novo STAN do 1420) |
| 12 | Time, Local | n 6 | M | M | **Echo** |
| 13 | Date, Local | n 4 | M | M | **Echo** |
| 39 | Response Code | an 2 | - | M | **Generate** (`00`/`25`/`30`/`64`/`94`) |
| 41 | Terminal ID | ans 8 | M | M | **Echo** (compõe a chave de matching) |
| 42 | Merchant ID | ans 15 | M | M | **Echo** |
| 49 | Currency Code | n 3 | M | M | **Echo** (`986`) |
| 90 | Original Data Elements | n 42 | M | M | **Echo** (chave de matching) |

**Estrutura do DE 90 (42 dígitos):** pos 1-4 MTI original (`1200`), pos 5-10 STAN original, pos 11-20 data/hora original (`MMDDhhmmss`), pos 21-31 Acquirer ID original, pos 32-42 Forwarding ID original.

**Mapa de bits 1100 → 1110 (pré-auth) e 1200 (captura) → 1210:**

| Bit | Nome | Formato | 1100 | 1110 | 1200 (captura) | 1210 | Origem / Regra |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| MTI | Message Type | n 4 | M | M (`1110`) | M | M (`1210`) | **Generate** |
| 2 | PAN | n..19 | M | M | M | M | **Echo** |
| 3 | Processing Code | n 6 | M | M | M | M | **Echo** |
| 4 | Amount | n 12 | M (valor estimado) | M | M (valor final `<=` reservado) | M | **Echo**; captura parcial permitida |
| 7 | Transmission Date/Time | n 10 | M | M | M | M | **Echo** |
| 11 | STAN | n 6 | M | M | M | M | **Echo** |
| 12 | Time, Local | n 6 | M | M | M | M | **Echo** |
| 13 | Date, Local | n 4 | M | M | M | M | **Echo** |
| 22 | POS Entry Mode | n 3 | M | M | M | M | **Echo** |
| 37 | RRN | an 12 | - | M | - | M | **Generate** (regra da SPEC-021) |
| 38 | Auth Code | an 6 | - | **Generate** (se DE 39 = `00`) | **M** (Auth da pré-auth) | **Echo** | Chave de correlação da captura |
| 39 | Response Code | an 2 | - | **Generate** (Regra dos Centavos) | - | **Generate** (`00`/`25`/`54`/`64`/`94`) | - |
| 41 | Terminal ID | ans 8 | M | M | M | M | **Echo** |
| 42 | Merchant ID | ans 15 | M | M | M | M | **Echo** |
| 49 | Currency Code | n 3 | M | M | M | M | **Echo** (`986`) |
| 90 | Original Data Elements | n 42 | - | - | O | O | Referência opcional à original |

**Matriz de rejeição da captura (avaliada nesta ordem):**

| Condição | DE 39 |
| :-- | :-- |
| DE 38 não casa com nenhuma pré-auth | `25` (Unable to Locate Record) |
| Pré-auth encontrada com status `EXPIRED` | `54` (Expired) |
| Pré-auth encontrada com status `CAPTURED` ou `REVERSED` | `94` (Duplicate) |
| DE 4 da captura > `amount` reservado | `64` (Original Amount Incorrect) |
| Pré-auth `PENDING` e DE 4 `<=` reservado | `00` (status → `CAPTURED`) |

## 8. Modelo de Dados

Evolução do schema da SPEC-021 (PostgreSQL 16):

```sql
ALTER TABLE transactions
    ADD COLUMN captured_amount NUMERIC(12,2),
    ADD COLUMN expires_at      TIMESTAMPTZ,
    ADD CONSTRAINT transactions_status_check
        CHECK (status IN ('COMPLETED','PENDING','CAPTURED','REVERSED','EXPIRED'));

CREATE TABLE transaction_events (
    id                     BIGINT GENERATED ALWAYS AS IDENTITY,
    transaction_id         BIGINT      NOT NULL,
    transaction_created_at TIMESTAMPTZ NOT NULL,
    event_type             TEXT        NOT NULL
        CHECK (event_type IN ('AUTHORIZED','PRE_AUTHORIZED','CAPTURED','REVERSED','EXPIRED')),
    amount                 NUMERIC(12,2),
    stan                   CHAR(6),
    created_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (id, created_at),
    FOREIGN KEY (transaction_id, transaction_created_at)
        REFERENCES transactions (id, created_at)
) PARTITION BY RANGE (created_at);

CREATE INDEX idx_tx_events_txid ON transaction_events (transaction_id, created_at);
CREATE INDEX idx_tx_matching ON transactions (stan, terminal_id, created_at);
CREATE INDEX idx_tx_auth_code ON transactions (auth_code) WHERE status = 'PENDING';
CREATE INDEX idx_tx_pending_expiry ON transactions (expires_at) WHERE status = 'PENDING';
```

- Índice parcial por `auth_code` para correlação de captura O(1).
- Job de expiração roda a cada minuto (`@Scheduled`), gerando eventos `EXPIRED`.

## 9. Requisitos Não-Funcionais

Herda [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência:** matching do 1420 e correlação da captura em < 1s p99 fim-a-fim; a query indexada de matching em < 50ms p99.
- **Throughput:** 100 TPS de reversals/capturas sustentados, simultâneos aos 500 TPS de autorização (SPEC-021).
- **Consistência:** transições de estado atômicas (transação de banco com `SELECT ... FOR UPDATE` do registro); dupla captura concorrente resulta em exatamente uma `CAPTURED` e uma rejeição `94`.
- **Expiração:** precisão de ±1 min sobre o TTL configurado (job a cada 60s; varredura via índice parcial `idx_tx_pending_expiry`).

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

Cenário: DE 90 malformado
  Dado um 1420 cujo DE 90 tem 40 dígitos (tamanho inválido)
  Quando processado
  Então devo responder 1430 com Response Code "30" (Format Error)
  E nenhuma consulta de matching deve ser executada

Cenário: Dupla captura concorrente
  Dado uma pré-auth PENDING de "500.00" com Auth Code "XYZ123"
  Quando dois 1200 de captura com o mesmo Auth Code chegam simultaneamente
  Então exatamente uma captura deve responder "00" com status CAPTURED
  E a outra deve responder "94"
  E o banco deve registrar exatamente um evento CAPTURED

Cenário: Reversal de pré-autorização pendente
  Dado uma pré-auth com status PENDING
  Quando recebo um 1420 com DE 90 referenciando-a
  Então devo responder 1430 com Response Code "00"
  E o status deve mudar de PENDING para REVERSED

Cenário: Retransmissão idempotente do 1420
  Dado um 1420 já processado com sucesso (DE 39 "00")
  Quando a mesma mensagem 1420 é retransmitida (mesmos STAN, DE 7 e TID)
  Então devo responder novamente "00" sem gerar novo evento REVERSED
```

## 13. Plano de Entrega

Fatias nomeadas (tamanhos: P = pequena, M = média, G = grande):

| Fatia | Escopo | Tamanho |
| :-- | :-- | :-- |
| S1 — Reversal fluxo feliz | Parser DE 90 (com `30` para malformado) + regras de matching (§6.1) + `1420` feliz e `25` | M |
| S2 — Erros do reversal | Cenários `94`/`64` + eventos append-only em `transaction_events` + idempotência do 1420 | P |
| S3 — Pré-autorização | Handler `1100 → 1110` + estado `PENDING` + `expires_at` | P |
| S4 — Captura | Roteamento por DE 38 + captura total/parcial + matriz de rejeição (`25`/`54`/`64`/`94`) + lock pessimista | M |
| S5 — Expiração | Job `@Scheduled` 60s + transição `EXPIRED` + rejeição `54` + índice parcial | P |

- **DoR (verificável antes de iniciar S1):**
  - [ ] SPEC-021 entregue (tabela `transactions`, Regra dos Centavos, RRN/Auth Code em produção de teste).
  - [ ] Estrutura do DE 90 (42 dígitos, §7) validada com o Huginn.
  - [ ] TTL default (`10080` min) e matriz de RCs de erro (`25`/`30`/`54`/`64`/`94`) aprovados.
- **DoD (verificável ao concluir S5):**
  - [ ] Cobertura > 90% (relatório da CI).
  - [ ] Integração fim-a-fim: authorize → reversal → verificação de status; `1100` → captura parcial → dupla captura; expiração com TTL de 1 min.
  - [ ] Teste de concorrência de dupla captura: exatamente uma `00` e uma `94`.
  - [ ] 100% das mensagens persistidas (asserção por contagem em `iso_messages`).

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/STORY-004.md`, `v1/Bifrost/docs/stories/BIF-001/STORY-008.md`.
- Norma: [`../referencias/iso8583/ISO_8583_2021_Annex_F_Message_and_Transaction_Matching.md`](../referencias/iso8583/ISO_8583_2021_Annex_F_Message_and_Transaction_Matching.md), [`Annex C`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md).
- Documentos v2: [`../../v2/services/huginn.md`](../../v2/services/huginn.md) (fluxos undo/reverse/confirm), [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
