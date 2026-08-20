---
id: SPEC-021
title: "Simulador — Vendas Financeiras 1200 (Débito, Crédito, Parcelado)"
phase: 2
services: [simulador]
depends_on: [SPEC-020]
status: ready
sources:
  - v1/Bifrost/docs/stories/BIF-001/BIF-001.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-002.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-003.md
v2_refs:
  - v2/02-padroes-globais.md
  - v2/services/huginn.md
---

# SPEC-021 — Simulador — Vendas Financeiras 1200 (Débito, Crédito, Parcelado)

## 1. Objetivo

Habilitar o `bifrost-simulator` a atuar como autorizador de **Financial Transaction (MTI 1200 → 1210)** para os produtos débito à vista, crédito à vista e crédito parcelado (lojista e emissor). A decisão de autorização é determinística, dirigida pela **Regra dos Centavos** (RULE-001 do épico BIF-001), com validação estrutural rigorosa da mensagem, geração de RRN/Auth Code e persistência idempotente de todas as transações em PostgreSQL 16.

## 2. Valor de Negócio

- **Problema:** certificar o fluxo `authorize` do Huginn (credit, debit, parcelado) exige respostas previsíveis por cenário — aprovação, saldo insuficiente, erro genérico — impossíveis de forçar em adquirentes reais.
- **Beneficiários:** QA/certificação do Huginn, desenvolvedores do b8583 (validação de pack/unpack por produto), times de POS/gateway.
- **Métrica de sucesso:** suíte de certificação do Huginn executa a matriz completa de centavos e produtos contra o simulador com resultados 100% determinísticos e reproduzíveis.

## 3. Escopo

- Handler `1200 → 1210` com validação estrutural rigorosa (campos mandatórios, formatos e tamanhos conforme ISO 8583:1993, [Annex C](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md)).
- **Regra dos Centavos (RULE-001)** como decisor do DE 39.
- Produtos: débito à vista (Processing Code `00xxxx`), crédito à vista (`003000` ou DE 48 `0100`), parcelado lojista e parcelado emissor via DE 48.
- Parsing e **echo** do DE 48 (dados de parcelamento) na resposta.
- Geração de RRN (DE 37) sempre, e Auth Code (DE 38) somente quando aprovado.
- Persistência da transação (além do log bruto da SPEC-020) com **idempotência** por chave natural.
- Rejeição de Processing Code incompatível com venda (ex.: `30xxxx` Balance Inquiry → DE 39 `12`).

## 4. Fora de Escopo

- Regra de timeout por TID/MID (RULE-002) — o hook existe no pipeline, mas o cadastro de flags e sua precedência são entregues na [SPEC-023](SPEC-023-simulador-cadastro-estabelecimentos.md).
- Cancelamento (`1420`) e pré-autorização/captura (`1100`) — [SPEC-022](SPEC-022-simulador-cancelamento-preauth.md).
- Transporte, voucher e sub-adquirência — [SPEC-024](SPEC-024-simulador-produtos-especiais.md).
- Validação criptográfica (ARQC/PIN block) — o simulador não valida criptografia EMV.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-020 | Servidor socket, framing, dispatcher por MTI e persistência de logs. |
| Serviço/Infra v2 | PostgreSQL 16 | Tabela `transactions` com constraint de idempotência. |
| Serviço/Infra v2 | Huginn (consumidor) | Fluxos `authorize` debit/credit do Huginn são o cliente certificado. |

## 6. Arquitetura e Design

Pipeline de processamento do `1200`:

```mermaid
flowchart TD
    A["1200 recebido (unpack b8583)"] --> B{"Validação estrutural OK?"}
    B -- "não" --> R30["1210 DE 39='30' (Format Error)"]
    B -- "sim" --> C{"Processing Code de venda?"}
    C -- "não" --> R12["1210 DE 39='12' (Invalid Transaction)"]
    C -- "sim" --> H["Hook RULE-002 (timeout — SPEC-023)"]
    H --> D["Regra dos Centavos sobre DE 4"]
    D --> E{"Aprovada ('00')?"}
    E -- "sim" --> F["Gera RRN (DE 37) + Auth Code (DE 38)"]
    E -- "não" --> G["Gera RRN (DE 37), sem DE 38"]
    F --> P["Persiste transação (idempotente)"]
    G --> P
    P --> S["Pack 1210 + echo dos DEs mandatórios e DE 48"]
```

**Regra dos Centavos (RULE-001, extraída de BIF-001/STORY-002)** — algoritmo: `centavos = valor do DE 4 (n 12, em centavos) mod 100`; a decisão é **exclusivamente** por esse resultado. Tabela exaustiva (finais específicos têm precedência; qualquer final não listado aprova):

| Final (centavos) | DE 39 | Cenário de negócio |
| :-- | :-- | :-- |
| `,05` | `05` (Do Not Honor) | Erro genérico |
| `,12` | `12` (Invalid Transaction) | Transação inválida |
| `,51` | `51` (Insufficient Funds) | Saldo insuficiente |
| `,91` | `91` (Issuer Inoperative) | Emissor indisponível |
| `,96` | `96` (System Malfunction) | Erro de sistema |
| `,80` / `,81` / `,85` | reservados | Série recovery — semântica na [SPEC-024](SPEC-024-simulador-produtos-especiais.md); enquanto a SPEC-024 não estiver ativa, caem no default `00` |
| **Qualquer outro final** (`,00`–`,04`, `,06`–`,11`, `,13`–`,50`, `,52`–`,79`, `,82`–`,84`, `,86`–`,90`, `,92`–`,95`, `,97`–`,99`) | `00` (Approved) | Transação aprovada |

Ordem de precedência: finais específicos (`05/12/51/91/96`) > série `,8x` (quando SPEC-024 ativa) > default `00`. Exemplos: `100,00` → `00`; `50,51` → `51`; `10,05` → `05`; `77,77` → `00`.

**Geração de DE 37 / DE 38 (formatos exatos):**

- **RRN (DE 37, an 12):** `MMDDhh` (extraído do DE 7 da request) + STAN (6 dígitos do DE 11). Ex.: DE 7 = `0820143005`, STAN `123456` ⇒ RRN `082014123456`. Determinístico — a retransmissão idempotente reproduz o mesmo RRN.
- **Auth Code (DE 38, an 6):** 6 caracteres do alfabeto `[A-Z0-9]` gerados com `SecureRandom`; presente **somente** quando DE 39 = `00`; persistido para replay idempotente.

**Parcelamento (DE 48, formato posicional simples da STORY-003):** `IITT` — posições 1-2 = quantidade de parcelas (`01`..`99`), posições 3-4 = tipo (`00` = à vista/sem juros, `01` = parcelado lojista, `02` = parcelado emissor). O simulador valida a consistência e **ecoa o DE 48 integralmente** no `1210`, confirmando o parcelamento aceito. Validação exata:

| Condição | Resultado |
| :-- | :-- |
| `II` numérico `01`..`99` e `TT` ∈ {`00`,`01`,`02`} e (`II=01` ⇔ `TT=00`) | Válido — deriva `product` e `installments` |
| `II=01` com `TT` ∈ {`01`,`02`}, ou `II>=02` com `TT=00` | Inconsistente ⇒ DE 39 `30` |
| Tamanho ≠ 4 ou caracteres não numéricos | Malformado ⇒ DE 39 `30` |
| DE 48 ausente | Crédito à vista (equivale a `0100`); débito ignora DE 48 |

**Idempotência:** retransmissão do mesmo `1200` (mesma chave `STAN + DE 7 + TID`) não cria segunda transação — o simulador reprocessa a resposta a partir do registro existente e devolve o mesmo DE 39/37/38. Implementação: `INSERT ... ON CONFLICT (idempotency_key, created_at) DO NOTHING`; em conflito (inclusive sob retransmissão **concorrente**, garantido pela constraint UNIQUE), o registro vencedor é relido e a resposta é remontada a partir dele.

## 7. Contratos

- **REST:** N/A.
- **Eventos Kafka:** N/A.
- **ISO 8583** — matriz de bits `1200 → 1210` por produto ([Annex C](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md)):

| Bit | Nome | Formato | Débito | Crédito à vista | Parcelado | Resp (1210) | Origem / Regra |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| MTI | Message Type | n 4 | M | M | M | M | **Generate** (`1210`) |
| 2 | PAN | n..19 | M | M | M | M | **Echo** (mascarado na persistência) |
| 3 | Processing Code | n 6 | M (`00xxxx`) | M (`003000`) | M (`003000`) | M | **Echo** (valida tipo de venda) |
| 4 | Amount | n 12 | M | M | M | M | **Echo** (entrada da Regra dos Centavos) |
| 7 | Transmission Date/Time | n 10 | M | M | M | M | **Echo** |
| 11 | STAN | n 6 | M | M | M | M | **Echo** |
| 12 | Time, Local | n 6 | M | M | M | M | **Echo** |
| 13 | Date, Local | n 4 | M | M | M | M | **Echo** |
| 22 | POS Entry Mode | n 3 | M | M | M | M | **Echo** |
| 37 | RRN | an 12 | - | - | - | M | **Generate** (data + STAN) |
| 38 | Auth Code | an 6 | - | - | - | C | **Generate** se DE 39 = `00` |
| 39 | Response Code | an 2 | - | - | - | M | **Generate** (Regra dos Centavos) |
| 41 | Terminal ID | ans 8 | M | M | M | M | **Echo** (chave do hook RULE-002) |
| 42 | Merchant ID | ans 15 | M | M | M | M | **Echo** |
| 48 | Additional Data — Private | ans... | - | C (`0100`) | **M** (`IITT`) | C | **Echo** integral |
| 49 | Currency Code | n 3 | M (`986`) | M | M | M | **Echo** |

**Erros estruturais e de negócio (DE 39 gerado antes da Regra dos Centavos):**

| Condição | DE 39 |
| :-- | :-- |
| Campo mandatório ausente (2, 3, 4, 7, 11, 12, 13, 22, 41, 42, 49) | `30` (Format Error) |
| Formato/tamanho inválido (ex.: DE 4 não numérico, DE 2 > 19 dígitos) | `30` |
| DE 48 presente mas malformado/inconsistente (tabela acima) | `30` |
| Processing Code incompatível com venda (ex.: `30xxxx` Balance Inquiry) | `12` (Invalid Transaction) |

Nas rejeições estruturais a resposta ecoa os DEs presentes e gera RRN; DE 38 nunca é gerado.

## 8. Modelo de Dados

Complementa `iso_messages` (SPEC-020) com a visão transacional:

```sql
CREATE TABLE transactions (
    id               BIGINT GENERATED ALWAYS AS IDENTITY,
    idempotency_key  TEXT        NOT NULL, -- stan|de7|terminal_id
    mti              CHAR(4)     NOT NULL,
    processing_code  CHAR(6)     NOT NULL,
    product          TEXT        NOT NULL CHECK (product IN ('DEBIT','CREDIT','INSTALLMENT_MERCHANT','INSTALLMENT_ISSUER')),
    pan_masked       VARCHAR(19) NOT NULL,
    amount           NUMERIC(12,2) NOT NULL,
    installments     SMALLINT,
    stan             CHAR(6)     NOT NULL,
    rrn              CHAR(12)    NOT NULL,
    auth_code        CHAR(6),
    response_code    CHAR(2)     NOT NULL,
    terminal_id      VARCHAR(8)  NOT NULL,
    merchant_id      VARCHAR(15) NOT NULL,
    status           TEXT        NOT NULL DEFAULT 'COMPLETED',
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (id, created_at),
    UNIQUE (idempotency_key, created_at)
) PARTITION BY RANGE (created_at);

CREATE INDEX idx_transactions_stan_date ON transactions (stan, created_at);
CREATE INDEX idx_transactions_idem ON transactions (idempotency_key);
```

- Particionamento diário, retenção 30 dias. `status` evolui na SPEC-022 (`REVERSED`, `PENDING`, `CAPTURED`).

## 9. Requisitos Não-Funcionais

Herda [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência:** < 1s p99 e < 100ms p50 por autorização (DoD do épico), exceto timeouts forçados (SPEC-023).
- **Determinismo:** mesma entrada ⇒ mesma decisão de DE 39, sempre (requisito de certificação); RRN determinístico (DE 7 + STAN).
- **Throughput:** 500 TPS sustentados com persistência síncrona, com no mínimo 100 conexões simultâneas (herdado da SPEC-020).

## 10. Segurança

- PAN nunca persistido em claro: `pan_masked` (BIN + 4 últimos) em `transactions` e em `parsed_fields` de `iso_messages` (higiene PCI-DSS mesmo com massa de teste).
- Componente restrito à rede de laboratório (herda SPEC-020); ameaças e segredos conforme SPEC-004.
- Auth Code gerado com `SecureRandom` para evitar previsibilidade indevida em suítes que validem unicidade.

## 11. Observabilidade

- **Métricas:** `simulator_authorizations_total{product,response_code}`, `simulator_authorization_duration_seconds{product}`, `simulator_idempotent_replays_total`, `simulator_validation_errors_total{reason}`.
- **Traces:** span filho do span de mensagem (SPEC-020) com atributos `iso.product`, `iso.installments`, `iso.response_code`.
- **Logs:** decisão da Regra dos Centavos logada com valor e RC resultante (PAN mascarado).
- **Dashboard:** "Simulador — Autorizações" com distribuição de RC por produto (valida que a suíte exercitou toda a matriz).

## 12. Critérios de Aceite

```gherkin
Cenário: Débito aprovado com sucesso
  Dado uma transação 1200 de débito com valor "100.00" (000000010000)
  Quando processada pelo simulador
  Então deve retornar MTI 1210 com Response Code (DE 39) "00"
  E deve conter Auth Code (DE 38) preenchido
  E o RRN (DE 37) deve ser gerado

Cenário: Débito recusado por saldo insuficiente
  Dado uma transação 1200 de valor "50.51" (000000005051)
  Quando processada pelo simulador
  Então deve retornar MTI 1210 com Response Code "51"
  E o campo Auth Code (DE 38) NÃO deve estar presente

Cenário: Crédito parcelado aprovado (12x)
  Dado uma transação 1200 de crédito com valor terminando em ".00"
  E o campo DE 48 contém "1202" (12 parcelas, parcelado emissor)
  Quando processada
  Então deve retornar Response Code "00"
  E o campo DE 48 deve ser retornado idêntico na resposta

Cenário: Crédito à vista aprovado
  Dado uma transação 1200 de crédito
  E o campo DE 48 está ausente ou contém "0100" (1 parcela)
  Quando processada
  Então deve retornar Response Code "00"

Cenário: Erro de formato no Processing Code
  Dado uma transação 1200 com Processing Code "300000" (Balance Inquiry)
  Quando processada pelo handler de venda
  Então deve rejeitar com Response Code "12" (Invalid Transaction)

Cenário: Retransmissão idempotente
  Dado uma transação 1200 já autorizada com STAN "123456"
  Quando a mesma mensagem é retransmitida com STAN, DE 7 e TID idênticos
  Então o simulador deve responder com o mesmo DE 39, RRN e Auth Code originais
  E não deve criar uma segunda transação no banco

Cenário: Matriz completa de centavos
  Dado transações 1200 com finais ",05", ",12", ",51", ",91" e ",96"
  Quando processadas
  Então os Response Codes devem ser "05", "12", "51", "91" e "96" respectivamente
  E qualquer outro final não mapeado (ex.: ",07", ",33", ",77", ",99") deve retornar "00"

Cenário: Campo mandatório ausente
  Dado uma transação 1200 sem o DE 22 (POS Entry Mode)
  Quando processada
  Então deve rejeitar com Response Code "30" (Format Error)
  E a resposta NÃO deve conter Auth Code (DE 38)
  E a request e a response devem estar persistidas em iso_messages

Cenário: DE 48 de parcelamento malformado
  Dado uma transação 1200 de crédito com DE 48 = "AB99"
  Quando processada
  Então deve rejeitar com Response Code "30"

Cenário: Retransmissão idempotente concorrente
  Dado duas cópias idênticas de um 1200 (mesmos STAN, DE 7 e TID)
  Quando são processadas simultaneamente em conexões diferentes
  Então exatamente uma transação deve existir no banco
  E ambas as respostas devem conter o mesmo DE 39, RRN e Auth Code
```

## 13. Plano de Entrega

Fatias nomeadas (tamanhos: P = pequena, M = média, G = grande):

| Fatia | Escopo | Tamanho |
| :-- | :-- | :-- |
| S1 — Débito com Regra dos Centavos | Validação estrutural (tabela de erros `30`/`12`) + handler `1200` débito + tabela exaustiva de centavos | M |
| S2 — Geração e persistência | RRN determinístico + Auth Code (`SecureRandom`) + tabela `transactions` + idempotência `ON CONFLICT` | M |
| S3 — Crédito à vista | Detecção por DE 3/DE 48, parsing/echo do DE 48, validação `IITT` | P |
| S4 — Parcelado lojista/emissor | Derivação de `product`/`installments` + matriz de testes por produto | P |

- **DoR (verificável antes de iniciar S1):**
  - [ ] SPEC-020 entregue (socket + dispatcher + `iso_messages` funcionais no compose).
  - [ ] Tabela exaustiva de centavos (§6) e tabela de erros estruturais (§7) aprovadas pelo time do Huginn.
  - [ ] Formato do DE 48 (`IITT`) e formatos de RRN/Auth Code acordados com o time do Huginn.
- **DoD (verificável ao concluir S4):**
  - [ ] Cobertura > 90% (relatório da CI).
  - [ ] Testes de integração cobrindo toda a matriz de centavos (5 finais específicos + 3 não mapeados) e os três produtos.
  - [ ] Idempotência validada sob retransmissão concorrente (teste com 2 threads: 1 registro, respostas idênticas).
  - [ ] 100% das requests/responses persistidas (asserção por contagem em `iso_messages`).

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/BIF-001.md` (RULE-001), `STORY-002.md`, `STORY-003.md`.
- Norma: [`../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md), [`Annex D — Code Listings`](../referencias/iso8583/ISO_8583_2021_Annex_D_Code_Listings.md).
- Documentos v2: [`../../v2/services/huginn.md`](../../v2/services/huginn.md), [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
