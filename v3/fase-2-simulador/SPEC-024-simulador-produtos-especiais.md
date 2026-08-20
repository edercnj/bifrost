---
id: SPEC-024
title: "Simulador — Produtos Especiais (Transporte, Voucher, Sub-Adquirência)"
phase: 2
services: [simulador]
depends_on: [SPEC-021]
status: ready
sources:
  - v1/Bifrost/docs/stories/BIF-001/STORY-005.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-006.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-007.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-010.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-011.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-012.md
v2_refs:
  - v2/services/huginn.md
  - v2/02-padroes-globais.md
---

# SPEC-024 — Simulador — Produtos Especiais (Transporte, Voucher, Sub-Adquirência)

## 1. Objetivo

Estender o autorizador `1200 → 1210` do `bifrost-simulator` para os produtos especiais exigidos na certificação do Huginn: **transporte** (Mass Transit Transaction — MTT e Known Fare Transaction — KFT, com allowlist de MCC e recuperação de débito com aprovação parcial), **voucher** alimentação/refeição (retorno de saldo no DE 54, conformidade PAT) e **sub-adquirência** (Tag 92 no DE 48 com dados do facilitador e soft descriptor, inclusive coexistindo com parcelamento).

## 2. Valor de Negócio

- **Problema:** os fluxos `authorize` por produto do Huginn (debit, credit, voucher) e os arranjos de facilitadores exigem validações específicas (MCC, DE 54, TLV Tag 92) que nenhum ambiente de homologação permite forçar deterministicamente — inclusive os cenários de rejeição regulatória (PAT).
- **Beneficiários:** QA/certificação do Huginn, operadores de transporte/bilhetagem, emissores de benefício, facilitadores de pagamento (sub-adquirentes).
- **Métrica de sucesso:** a suíte de certificação cobre as matrizes MCC×produto (transporte e PAT), recuperação parcial de débito e payloads multi-tag do DE 48 com resultados 100% reproduzíveis.

## 3. Escopo

- **Transporte (MTT/KFT):** allowlist de MCC (DE 18) `4111` e `4789`; rejeição de MCC de varejo em perfil transporte com DE 39 `57`; suporte a entry mode contactless (`07x`).
- **Recuperação de débito (Debt Recovery):** série de centavos `,8x` — recuperação total (`,80` → `00`), parcial (`,81` → `00` com **DE 4 reduzido na resposta**) e falha (`,85` → `51`); persistência do valor solicitado vs aprovado.
- **Voucher (benefício/PAT):** identificação por Account Type `60` no DE 3; geração do DE 54 (Additional Amounts, bloco de 20 caracteres) com o saldo remanescente **apenas em aprovações**.
- **Sub-adquirência (débito, crédito, voucher):** parser TLV do DE 48 com **Tag 92** (sub-campos 01 = CPF/CNPJ do lojista, 02 = soft descriptor, 03 = MCC real); obrigatoriedade da Tag 92 para MIDs marcados como sub-adquirentes no cadastro (SPEC-023); coexistência Tag 92 + tag de parcelamento; validação cruzada MCC da Tag 92 × tipo de voucher (alimentação `5411`, refeição `5812`); echo integral do DE 48.
- Contratos de dados (matrizes de bits) e cenários Gherkin por fluxo.

## 4. Fora de Escopo

- Transações offline/store-and-forward de validadores (advice `1220/1221`) — futuro, se a certificação de transporte exigir.
- Cadastro dos perfis (flag `subAcquirer`, perfil transporte, tipo de voucher por MID) — a API é da [SPEC-023](SPEC-023-simulador-cadastro-estabelecimentos.md); aqui apenas se consome a configuração.
- Cancelamento/pré-auth destes produtos — mecânica genérica já coberta pela [SPEC-022](SPEC-022-simulador-cancelamento-preauth.md).
- Liquidação/agenda financeira de sub-adquirentes — fora do propósito do simulador.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-021 | Pipeline 1200/1210, Regra dos Centavos, persistência idempotente. |
| Spec | SPEC-023 (soft) | Perfis de MID/TID (transporte, voucher, sub-adquirente) e seeds. |
| Serviço/Infra v2 | PostgreSQL 16 | Colunas de produto especial em `transactions`. |
| Serviço/Infra v2 | Huginn (consumidor) | Fluxos `authorize` por produto (credit/debit/voucher) certificados contra o simulador. |

## 6. Arquitetura e Design

Os produtos especiais entram como **estratégias** no pipeline da SPEC-021, selecionadas pelo perfil do MID (cadastro) e pelos dados da mensagem (DE 3/18/48):

```mermaid
flowchart TD
    A["1200 validado (SPEC-021)"] --> B{"Perfil do MID / DE 3 / DE 18"}
    B -- "MCC 4111/4789 ou perfil transporte" --> T["TransitStrategy"]
    B -- "Account Type 60" --> V["VoucherStrategy"]
    B -- "MID sub-adquirente" --> S["SubAcquirerStrategy (pré-processador Tag 92)"]
    S --> T
    S --> V
    S --> C["Fluxo débito/crédito padrão"]
    T --> D["Regra dos Centavos (+ série ,8x)"]
    V --> D
    C --> D
    D --> R["1210 (echo DE 48, DE 54 se voucher aprovado)"]
```

Decisões de design:

- **Transporte:** perfil transporte no MID ativa a allowlist — MCC fora de `4111/4789` responde `57` antes da Regra dos Centavos; MCC válido segue a regra normal.
- **Recovery parcial (`,81`) — fórmula exata:** `aprovado_centavos = max(100, floor(solicitado_centavos / 2 / 100) * 100)` — metade do solicitado, truncada para múltiplo inteiro de R$ 1,00 (centavos `,00`), com piso de R$ 1,00. Exemplos: `100,81` ⇒ `50,00`; `33,81` ⇒ `16,00`; `2,81` ⇒ `1,00`; `1,81` ⇒ `1,00` (piso). Resposta `00` com DE 4 = aprovado; solicitado e aprovado persistidos separadamente.
- **DE 54 (STORY-007):** bloco fixo de 20 caracteres `AA TT CCC S NNNNNNNNNNNN` — Account Type `60`, Amount Type `02` (saldo atual), moeda `986`, sinal `C`, valor n12. **Saldo simulado determinístico:** valor fixo do parâmetro `simulator.voucher.balance-cents` (default `5000` ⇒ `6002986C000000005000`, R$ 50,00). Presente somente quando DE 39 = `00`.
- **Tag 92 (STORY-010):** DE 48 em TLV (gramática formal na §7.1); Tag 92 contém sub-TLV `01` (documento), `02` (soft descriptor), `03` (MCC do lojista real). Ausência da Tag 92 em MID sub-adquirente → `30` (Format Error); parser tolera múltiplas tags em qualquer ordem (Tag 92 + tag de parcelamento) sem sobrescrita.
- **Detecção de modo do DE 48:** MIDs marcados como **sub-adquirente** no cadastro (SPEC-023) usam DE 48 em modo **TLV**; os demais usam o modo **posicional `IITT`** da SPEC-021. No modo TLV, o parcelamento viaja na tag `01` com length `04` e value `IITT` (mesma gramática posicional).
- **PAT:** voucher alimentação exige MCC efetivo `5411`; refeição exige `5812`. Em sub-adquirência o MCC avaliado é o da **Tag 92** (lojista final); incompatibilidade → `57`.
- **Ordem de avaliação (fixa):** 1) allowlist de transporte (`57`); 2) obrigatoriedade/parse da Tag 92 (`30`); 3) validação PAT (`57`); 4) série `,8x` / Regra dos Centavos.

## 7. Contratos

- **REST / Kafka:** N/A.

### 7.1 Gramática TLV do DE 48 (modo sub-adquirente)

Codificação ASCII, sequência de blocos `T T L L V...V`:

- **Tag:** 2 caracteres.
- **Length:** 2 caracteres em **hexadecimal maiúsculo** (`00`–`FF`), tamanho do value em caracteres.
- **Value:** exatamente `length` caracteres; para a Tag `92`, o value é uma sequência de sub-TLVs com a mesma gramática.

Tags reconhecidas: `92` (sub-adquirência) e `01` (parcelamento, value `IITT` da SPEC-021); tags desconhecidas são preservadas e ecoadas sem interpretação. Ordem das tags é livre; tag repetida é erro.

**Exemplo canônico decomposto** (payload contíguo, sem separadores — Tag 92 seguida da tag de parcelamento):

DE 48 = `9224010E123456780001990206LOJA010304541101041202`

| Fragmento | Interpretação |
| :-- | :-- |
| `92` `24` | Tag 92, length `0x24` = 36 chars de value |
| `01` `0E` `12345678000199` | Sub-tag 01, length `0x0E` = 14 — CNPJ do lojista |
| `02` `06` `LOJA01` | Sub-tag 02, length 6 — soft descriptor |
| `03` `04` `5411` | Sub-tag 03, length 4 — MCC real do lojista |
| `01` `04` `1202` | Tag 01 (parcelamento), length 4 — 12 parcelas, tipo `02` (emissor) |

> Nota: o exemplo legado da STORY-010 (`921C...`) declarava length `0x1C` = 28 para um value de 36 chars; o contrato vigente é o desta tabela (`0x24`).

**Erros do parser TLV (todos ⇒ DE 39 `30`):** length não-hexadecimal; value truncado (stream termina antes de `length` chars); tag repetida; Tag 92 sem os três sub-TLVs `01`/`02`/`03`; MID sub-adquirente sem Tag 92.

### 7.2 Matrizes de bits por produto

- **ISO 8583** — deltas sobre a matriz base da SPEC-021 ([Annex C](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md)); os DEs base 2, 7, 11, 12, 13, 37, 38, 41, 42 e 49 herdam presença e regra de echo/geração da matriz da [SPEC-021](SPEC-021-simulador-vendas-1200.md):

| Bit | Nome | Formato | Transporte | Recovery | Voucher | Sub-adq. | Resp (1210) | Origem / Regra |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| 3 | Processing Code | n 6 | M (`00`) | M | M (Account Type `60`) | M | M | **Echo** |
| 4 | Amount | n 12 | M | M | M | M | M | **Echo**; **Modify** se final `,81` (valor menor) |
| 18 | MCC | n 4 | M (`4111`/`4789`) | M | M | M | M | **Echo** (validação allowlist / PAT) |
| 22 | POS Entry Mode | n 3 | M (`071` típico) | M | M | M | M | **Echo** |
| 39 | Response Code | an 2 | - | - | - | - | M | **Generate** (`57` MCC inválido; senão Centavos/série `,8x`) |
| 48 | Additional Data — Private | ans... | O | O | O | **M** (Tag 92; `30` se ausente) | C | **Echo** integral (todas as tags) |
| 54 | Additional Amounts | an...120 | - | - | - | - | C | **Generate** (bloco 20 chars, só se voucher aprovado) |

**Tabelas de referência:**

| Contexto | Valores |
| :-- | :-- |
| MCC transporte permitido | `4111` (Local Commuter Transport), `4789` (Transportation Services n.e.c.) |
| Série de centavos recovery | `,80` → `00` total; `,81` → `00` parcial (DE 4 reduzido); `,85` → `51` |
| PAT — voucher alimentação | MCC `5411` (mercado) |
| PAT — voucher refeição | MCC `5812` (restaurante) |
| Sub-TLVs da Tag 92 | `01` documento (CPF/CNPJ), `02` soft descriptor, `03` MCC do lojista |
| Fórmula do recovery parcial | `max(100, floor(solicitado_centavos / 2 / 100) * 100)` centavos |
| Saldo do DE 54 | `simulator.voucher.balance-cents` (default `5000` = R$ 50,00) |

## 8. Modelo de Dados

Evolução de `transactions` (SPEC-021), PostgreSQL 16:

```sql
ALTER TABLE transactions
    ADD COLUMN special_product   TEXT
        CHECK (special_product IN ('TRANSIT','RECOVERY','VOUCHER_FOOD','VOUCHER_MEAL')), -- NULL = produto padrão
    ADD COLUMN requested_amount  NUMERIC(12,2),  -- valor solicitado (recovery parcial)
    ADD COLUMN approved_amount   NUMERIC(12,2),  -- valor aprovado devolvido no DE 4
    ADD COLUMN sub_merchant_doc  VARCHAR(14),    -- Tag 92 / 01
    ADD COLUMN soft_descriptor   VARCHAR(25),    -- Tag 92 / 02
    ADD COLUMN sub_merchant_mcc  CHAR(4);        -- Tag 92 / 03

CREATE INDEX idx_tx_sub_merchant ON transactions (sub_merchant_doc, created_at)
    WHERE sub_merchant_doc IS NOT NULL;
```

- Mesmo particionamento/retensão da SPEC-021; auditoria do soft descriptor permite validar o extrato simulado do portador.

## 9. Requisitos Não-Funcionais

Herda [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência:** transporte é o caso mais sensível — validação MCC + resposta em < 500ms p99 (validadores de trânsito operam em janelas curtas); demais produtos mantêm < 1s p99; parse TLV do DE 48 em < 1ms por mensagem.
- **Throughput:** 500 TPS sustentados (herdado da SPEC-021), sem degradação com estratégias especiais ativas.
- **Determinismo:** valor parcial de recovery pela fórmula fixa da §6 e saldo do DE 54 fixo por configuração — asserções exatas na certificação.
- **Parser TLV:** robusto a tags desconhecidas (ignora e ecoa), sem falha por ordem de tags.

## 10. Segurança

- Herda perímetro de laboratório e mascaramento de PAN (SPEC-020/021); ameaças conforme SPEC-004.
- CPF/CNPJ da Tag 92 é dado pessoal (LGPD): logs registram documento truncado; a coluna `sub_merchant_doc` existe apenas em base de teste com massa sintética.
- Validação PAT (`57`) e obrigatoriedade da Tag 92 (`30`) impedem que suítes certifiquem fluxos fora de conformidade de bandeira/regulação.

## 11. Observabilidade

- **Métricas:** `simulator_special_authorizations_total{product,response_code}`, `simulator_mcc_rejections_total{profile}`, `simulator_recovery_partial_total`, `simulator_tag92_missing_total`, `simulator_de54_generated_total`.
- **Traces:** atributos `sim.special_product`, `sim.sub_merchant_mcc`, `sim.approved_amount` no span de autorização.
- **Logs:** venda de sub-adquirente loga o soft descriptor extraído (evidência de auditoria da STORY-010); recovery parcial loga solicitado vs aprovado.
- **Dashboard:** "Simulador — Produtos Especiais" com matrizes MCC×resultado e funil voucher (aprovado com/sem DE 54).

## 12. Critérios de Aceite

```gherkin
Cenário: Transação de transporte válida (MCC 4111)
  Dado uma transação 1200 com MCC (DE 18) "4111" e valor terminando em ".00"
  Quando processada
  Então deve retornar Response Code "00"
  E a transação deve ser classificada como Transporte

Cenário: Rejeição por MCC inválido em perfil transporte
  Dado que o MID está configurado com perfil Transporte
  E recebo uma transação 1200 com MCC "5411" (supermercado)
  Quando processada
  Então deve rejeitar com Response Code "57" (Transaction not permitted)

Cenário: Recuperação total de débito
  Dado uma transação de recovery com valor "25.80"
  Quando processada
  Então deve retornar Response Code "00"
  E o valor (DE 4) na resposta deve ser "25.80" (integral)

Cenário: Recuperação parcial de débito
  Dado uma transação de recovery com valor "100.81"
  Quando processada
  Então deve retornar Response Code "00"
  E o valor (DE 4) na resposta deve ser menor que "100.81"
  E o banco deve registrar valor solicitado e valor aprovado separadamente

Cenário: Recuperação falha (ainda sem saldo)
  Dado uma transação de recovery com valor "10.85"
  Quando processada
  Então deve retornar Response Code "51" (Insufficient Funds)

Cenário: Voucher aprovado com retorno de saldo
  Dado uma transação 1200 de voucher (Account Type 60)
  Quando aprovada com Response Code "00"
  Então deve incluir o campo DE 54 com 20 caracteres
  E o DE 54 deve iniciar com "6002986C" (saldo positivo em BRL)

Cenário: Voucher recusado sem saldo no DE 54
  Dado uma transação 1200 de voucher
  Quando recusada com Response Code "51"
  Então o campo DE 54 NÃO deve estar presente na resposta

Cenário: Débito sub-adquirente válido
  Dado uma transação de um MID configurado como sub-adquirente
  E o DE 48 contém a Tag 92 corretamente formatada (documento, nome, MCC)
  Quando processada
  Então deve aprovar com "00"
  E persistir o soft descriptor do sub-merchant
  E ecoar a Tag 92 na resposta

Cenário: Sub-adquirente sem identificação do lojista
  Dado uma transação de MID sub-adquirente sem a Tag 92 no DE 48
  Quando processada
  Então deve recusar com "30" (Format Error)

Cenário: Crédito parcelado sub-adquirente (multi-tag)
  Dado um 1200 de crédito cujo DE 48 contém Tag 92 (lojista) e a tag de parcelamento (12x)
  Quando processada
  Então deve aprovar "00", registrando parcelamento E lojista
  E retornar ambas as tags no DE 48 da resposta

Cenário: Voucher refeição em mercado (erro PAT)
  Dado uma transação de voucher refeição via sub-adquirente
  E a Tag 92 informa MCC "5411" (mercado)
  Quando processada
  Então deve rejeitar com "57"

Cenário: Voucher alimentação em mercado (sucesso PAT)
  Dado uma transação de voucher alimentação
  E o MCC efetivo é "5411"
  Quando processada e aprovada
  Então deve retornar Saldo (DE 54)

Cenário: Transporte válido com MCC 4789
  Dado uma transação 1200 com MCC (DE 18) "4789" e valor terminando em ".00"
  Quando processada
  Então deve retornar Response Code "00"

Cenário: Transporte com saldo insuficiente
  Dado uma transação 1200 com MCC "4111" e valor terminando em ".51"
  Quando processada
  Então deve rejeitar com Response Code "51" (a allowlist passou; a Regra dos Centavos decide)

Cenário: Voucher refeição em restaurante (sucesso PAT)
  Dado uma transação de voucher refeição
  E a Tag 92 informa MCC "5812" (restaurante)
  Quando processada e aprovada
  Então deve retornar Response Code "00" com Saldo (DE 54)

Cenário: Account Type não-voucher não ativa a lógica de voucher
  Dado uma transação 1200 com Account Type "10" (Savings) no DE 3
  Quando processada e aprovada
  Então a resposta NÃO deve conter o DE 54

Cenário: DE 48 TLV malformado
  Dado uma transação de MID sub-adquirente cujo DE 48 tem length "ZZ" (não hexadecimal)
  Quando processada
  Então deve rejeitar com Response Code "30" (Format Error)

Cenário: Ordem das tags é livre
  Dado um 1200 de crédito cujo DE 48 contém a tag de parcelamento ANTES da Tag 92
  Quando processada
  Então o resultado deve ser idêntico ao da ordem inversa
  E ambas as tags devem ser ecoadas na resposta
```

## 13. Plano de Entrega

Fatias nomeadas (espelham as stories de origem; tamanhos: P = pequena, M = média, G = grande):

| Fatia | Escopo | Origem | Tamanho |
| :-- | :-- | :-- | :-- |
| S1 — Transporte | Allowlist de MCC (`4111`/`4789`) + rejeição `57` + classificação `TRANSIT` | STORY-005 | P |
| S2 — Recovery | Série `,8x` + partial approval (fórmula da §6, Modify do DE 4) + persistência solicitado/aprovado | STORY-006 | M |
| S3 — Voucher | `VoucherStrategy` (Account Type `60`) + builder do DE 54 (20 chars, saldo configurável) | STORY-007 | P |
| S4 — Sub-adquirência débito | Parser TLV (§7.1) + obrigatoriedade da Tag 92 (`30`) + persistência das colunas Tag 92 | STORY-010 | M |
| S5 — Multi-tag e PAT | Coexistência Tag 92 + tag `01` (STORY-011) + validação cruzada MCC×voucher (`57`) (STORY-012) | STORY-011/012 | M |

- **DoR (verificável antes de iniciar S1):**
  - [ ] SPEC-021 entregue (pipeline 1200/1210 + Regra dos Centavos operacionais).
  - [ ] Perfis de MID (transporte/voucher/sub-adquirente) disponíveis via cadastro (SPEC-023) ou seeds `2800000008`/`2800000009`.
  - [ ] Matrizes MCC×produto (§7), fórmula do recovery parcial e saldo default do DE 54 (§6) aprovados.
- **DoD (verificável ao concluir S5):**
  - [ ] Cobertura > 90% (relatório da CI).
  - [ ] Integração cobrindo todas as matrizes: MCC transporte (2 válidos + 1 inválido), série `,8x` completa, PAT (4 combinações voucher×MCC), multi-tag.
  - [ ] Parser TLV testado com tags em ordens diversas, tag desconhecida e payloads malformados (`30`).
  - [ ] 100% das requests/responses persistidas; diagramas atualizados.

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/STORY-005.md`, `STORY-006.md`, `STORY-007.md`, `STORY-010.md`, `STORY-011.md`, `STORY-012.md`.
- Norma: [`../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) (DE 48/54), [`Annex D — Code Listings`](../referencias/iso8583/ISO_8583_2021_Annex_D_Code_Listings.md).
- Documentos v2: [`../../v2/services/huginn.md`](../../v2/services/huginn.md) (authorize por produto), [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Specs relacionadas: [SPEC-021](SPEC-021-simulador-vendas-1200.md), [SPEC-022](SPEC-022-simulador-cancelamento-preauth.md), [SPEC-023](SPEC-023-simulador-cadastro-estabelecimentos.md).
