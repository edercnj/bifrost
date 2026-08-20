---
id: SPEC-012
title: "b8583 — Dialeto Cielo (TEF Dedicado)"
phase: 1
services: [b8583, huginn]
depends_on: [SPEC-011]
status: ready
sources:
  - v3/referencias/dialeto-cielo/cielo-mapa-bits.md
  - v3/referencias/dialeto-cielo/cielo-matriz-mensagens.md
v2_refs:
  - v2/services/huginn.md
---

# SPEC-012 — b8583 — Dialeto Cielo (TEF Dedicado)

## 1. Objetivo

Entregar o primeiro dialeto de adquirente real da b8583: o **dialeto Cielo TEF Dedicado** (Especificação Técnica e Funcional 4.1-09d), construído sobre a infraestrutura de dialetos da SPEC-011. Inclui o packager completo com todos os BITs e subcampos proprietários da Cielo, o parse em dois níveis para campos compostos (BIT → subcampos identificados), a matriz de obrigatoriedade de BITs por fluxo transacional e a suíte de conformidade com golden files. Habilita o conector ISO 8583 do Huginn a transacionar com o Host Cielo.

## 2. Valor de Negócio

- **Problema:** a Cielo é a primeira adquirente-alvo da plataforma e seu protocolo diverge substancialmente do ISO 8583 base — campos privados com estrutura TLLV proprietária, prefixos em BCD, código de resposta de 3 posições. Sem um dialeto validado contra a spec oficial, cada divergência vira incidente de produção com o Host.
- **Beneficiários:** Huginn (roteamento para Cielo em produção); merchants (aprovação nas jornadas de crédito, débito e cancelamento); QA (golden files permitem regressão automática do protocolo).
- **Métrica de sucesso:** 100% dos golden files (vetores de mensagens por fluxo) passando byte a byte; matriz de obrigatoriedade validada automaticamente no pack; zero divergências abertas contra a spec 4.1-09d nos fluxos priorizados (crédito, débito, cancelamento).

## 3. Escopo

- **Packager Cielo completo** com todos os BITs e subcampos definidos no [mapa BIT-a-BIT](../referencias/dialeto-cielo/cielo-mapa-bits.md) — a tabela da seção 7 lista os principais; a lista exaustiva (incluindo cada subcampo e seus domínios de valores) é normativa na referência.
- **Parse em dois níveis** para os campos compostos proprietários (BITs 47, 53, 54, 55, 57, 60, 61, 62, 63): nível 1 abre o BIT (prefixo LLLVAR BCD); nível 2 itera blocos `Tamanho do Subcampo (2 BCD) + Identificador do Subcampo (1 BCD) + payload`, com registry de subcampos por identificador.
- **Matriz de obrigatoriedade de BITs por fluxo** ([matriz de mensagens](../referencias/dialeto-cielo/cielo-matriz-mensagens.md)): crédito (fluxos 01/05), débito (fluxos 03/04/15/18/32), moedeiro (fluxo 19) e cancelamento (fluxo 06), nas direções SEND e RECV — com validação opcional no pack (M = obrigatório; condicionais por nota).
- **Testes de conformidade com golden files:** vetores hex de mensagens completas (request e response) por fluxo, verificados byte a byte no pack e campo a campo no unpack.
- **Divergências Cielo × ISO 8583:1987 base documentadas** (seção 6) e cobertas por teste.
- Integração com o mascaramento da SPEC-011: trilhas (BITs 35/45) criptografadas conforme Anexo M da spec Cielo transitam como binário opaco e são sempre mascaradas em dump.

## 4. Fora de Escopo

- Lógica de negócio dos fluxos (seleção de fluxo, retentativa, confirmação 1204, desfazimento) → conector Cielo do Huginn (v2 §2.1/§3.7).
- Criptografia de trilhas/PAN (Anexo M) e DUKPT/PIN block — executadas no ambiente PCI do conector; a b8583 apenas transporta os bytes.
- Carga de tabelas de parametrização Cielo (tabelas 1B, 3E, 5X, 6B, 7C, C0, F0...) e fluxo de inicialização do terminal — o dialeto serializa os BITs envolvidos (ex.: 61/04, 63/01), mas a orquestração é do consumidor.
- Dialetos de outras adquirentes (Rede, Stone) → specs futuras da fase 1.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-011 | Infraestrutura de dialetos (loader, herança, X-notation, dump mascarado) |
| Spec | SPEC-010 | Engine core (sub-parsers TLV/posicional, BCD, exceptions tipadas) |
| Serviço/Infra v2 | [Huginn](../../v2/services/huginn.md) | Consumidor: conector Cielo (pool TCP, circuit breaker por adquirente) |
| Referência | Spec Cielo TEF Dedicado 4.1-09d | Fonte normativa transcrita em [`../referencias/dialeto-cielo/`](../referencias/dialeto-cielo/cielo-mapa-bits.md) |

## 6. Arquitetura e Design

O dialeto Cielo é declarado **code-first** (a estrutura TLLV proprietária excede o schema JSON genérico da SPEC-011) estendendo o dialeto base, e registrado como `Packager` imutável `"cielo-tef-4.1"`.

```mermaid
flowchart TD
    Base["Dialeto base (SPEC-011)"] --> Cielo["CieloDialect (code-first)"]
    Cielo --> Pk["Packager 'cielo-tef-4.1' (imutável)"]
    Pk --> N1["Nível 1: BITs (bitmap + prefixos BCD)"]
    N1 --> N2["Nível 2: subcampos TLLV<br/>(TamSub 2 BCD + Id 1 BCD + payload)"]
    N2 --> Reg["SubfieldRegistry por BIT<br/>(47, 53, 54, 55, 57, 60, 61, 62, 63)"]
    Pk --> Matrix["Matriz de obrigatoriedade por fluxo<br/>(validação opcional no pack)"]
```

**Decisões de design:**

1. **Parse em dois níveis:** o unpack do nível 1 entrega o valor bruto do BIT; o nível 2 é resolvido por um `SubfieldParser` Cielo (variação do `TlvParser` da SPEC-010 com length BCD e identificador numérico), retornando `Map<subId, valor>` tipado. O pack faz o caminho inverso, calculando `Tamanho do Subcampo` automaticamente.
2. **Matriz como dado, não código:** a obrigatoriedade por fluxo é uma tabela declarativa (`fluxo × direção × BIT/subcampo → M | condicional(nota) | ausente`) validável no pack (modo STRICT) ou apenas reportável (LENIENT) — espelhando os modos da SPEC-010.
3. **Golden files:** vetores hex versionados no repositório da lib, um conjunto por fluxo × direção, derivados dos exemplos da spec 4.1-09d; qualquer mudança de serialização quebra o teste de conformidade. Estratégia detalhada abaixo.

**Estratégia de golden files (vetores de conformidade):**

- **Estrutura de diretório** (recursos de teste da lib):

```text
src/test/resources/cielo/golden/
├── credito-01/
│   ├── send/
│   │   ├── 001-venda-credito-avista-aprovada.golden
│   │   ├── 002-venda-credito-parcelada.golden
│   │   └── 003-venda-credito-emv-senha-online.golden
│   └── recv/
│       ├── 001-resposta-aprovada-000.golden
│       ├── 002-resposta-negada-com-display.golden
│       └── 003-resposta-emv-arpc-scripts.golden
├── credito-05/            # mesma convenção send/recv
├── debito-03/ … debito-32/
├── moedeiro-19/
└── cancelamento-06/
    ├── send/001-cancelamento-com-transacao-original.golden
    └── recv/001-resposta-cancelamento-aprovado.golden
```

- **Formato do arquivo `.golden`** — cabeçalho de metadados, mensagem completa em hex e decodificação esperada campo a campo (subcampos com notação `bit/sub`):

```yaml
meta:
  descricao: "Venda crédito à vista aprovada (fluxo 01)"
  fluxo: credito-01
  direcao: send
  mti: "1200"
  spec_ref: "TEF Dedicado 4.1-09d — exemplo de mensagem financeira"
hex: |
  31323030 F2380425 89E08020 00000000 04000022
  16411111 11111111 00300000 00000150 50 ...      # mensagem completa, 16 bytes/linha
decoded:
  mti: "1200"
  3: "003000"
  4: "000000015050"
  11: "123456"
  24: "0001"            # BCD já decodificado para dígitos
  39: null              # ausente no SEND
  47/04: "00000000000000"
  61/01: "AXRRCCCCCVVY"
  61/14: "..."
  62/05: "..."
```

- **Harness de conformidade** (JUnit 5): um `@ParameterizedTest` descobre todos os `*.golden` do classpath e, para cada vetor, executa três asserts — (1) **pack**: serializar `decoded` e comparar byte a byte com `hex`; (2) **unpack**: desserializar `hex` e comparar campo a campo (incluindo subcampos nível 2) com `decoded`; (3) **roundtrip**: `unpack(hex) → pack → bytes` idêntico ao original. Falha reporta o primeiro offset divergente com dump hex mascarado do trecho.
- **Inventário mínimo de vetores** (DoD das fatias S5/S6): crédito 01 e 05 — 3 SEND + 3 RECV cada (aprovada, negada, EMV); débito — 2 SEND + 2 RECV por variação relevante (senha online, Compre&Saque); moedeiro 19 — 2 SEND + 2 RECV (TIBC 1.0 e 3.0); cancelamento 06 — 1 SEND + 1 RECV. Total mínimo: **24 vetores**.
- **Higiene de dados**: PANs somente da faixa de teste (BIN `411111...`), trilhas sintéticas, chaves fictícias; job de CI roda verificação Luhn sobre os `.golden` e falha se encontrar PAN válido fora da faixa de teste (seção 10).

**Divergências Cielo × ISO 8583:1987 base (documentadas e testadas):**

| Aspecto | ISO 8583:1987 base | Dialeto Cielo TEF | Impacto na engine |
| :-- | :-- | :-- | :-- |
| Prefixo LLVAR | 2 dígitos ASCII | **1 byte BCD** (ex.: BITs 31, 34, 35, 43, 45, 53) | Encoding de prefixo por campo |
| Prefixo LLLVAR | 3 dígitos ASCII | **2 bytes BCD** (ex.: BITs 47, 54, 55, 57, 60, 61, 62, 63) | Encoding de prefixo por campo |
| DE-39 Response Code | `an 2` (`00` = aprovado) | **3 posições ASC** (`000` = Transação OK; ≠ 000 → descritivo no BIT 63/06) | Tamanho e semântica de aprovação |
| DE-23 Card Sequence Number | `n 3` | **1 byte BCD** (Tag EMV 5F34) | Tamanho/encoding |
| DE-24 | NII `n 3` | **Solução de autorização (fluxo do Host), 2 BCD** — tabela 7C; `0900` na 1ª inicialização | Semântica proprietária |
| DE-41 Terminal ID | `ans 8` | 8 ASC — Número Lógico do Terminal (tabela 1B) | Compatível, semântica própria |
| DE-42 Merchant ID | `ans 15` | **8 bytes BCD** — `EEEEEEEEEEEE` (cod. estab.) + `LLLL` (cod. loja) | Tamanho, tipo e estrutura posicional |
| DE-49 Currency Code | `n 3` | **2 bytes BCD** no formato `0NNN` (tabela 6C) | Compactação BCD |
| DE-54 Additional Amounts | Blocos posicionais de 20 chars | Pares `Código do valor (1 BCD) + Valor (5 BCD, 9(8)V99)`; código `99` = fim | Sub-parser proprietário |
| DE-55 ICC Data | BER-TLV EMV direto | Envelope TLLV proprietário (subcampos 01/02 moedeiro TIBC, 07) — EMV de fato transita nos **BITs 62/05 (envio) e 62/07 (resposta: tag 91 ARPC, tags 71/72 issuer scripts)** | Roteamento de dados EMV distinto do padrão |
| Campos privados 60–63 | `ans` livre | Estrutura TLLV com dezenas de subcampos identificados (ver seção 7) | Registry de subcampos por BIT |
| Trilhas (35/45) | `z`/`an` em claro | **Criptografadas conforme Anexo M** antes do envio ao Host | Conteúdo binário opaco; sem validação de charset |
| MTI | `0xxx` | Numeração `1xxx` (1200/1210, confirmação **1204**, advice 1220) | Dialeto declara `mtiVersion` própria + MTIs proprietários |

## 7. Contratos

- **REST / Eventos Kafka:** N/A — biblioteca embarcada.
- **ISO 8583 — principais BITs do dialeto Cielo** (extrato do [mapa BIT-a-BIT](../referencias/dialeto-cielo/cielo-mapa-bits.md); lista exaustiva na referência):

| BIT | Nome (Cielo) | Tam | Tipo | Observações |
| :-- | :-- | :-- | :-- | :-- |
| 23 | Número sequencial do cartão (Tag 5F34) | 1 | BCD | Identifica conta do cartão adicional |
| 24 | Solução de autorização (fluxo do Host) | 2 | BCD | Tabela 7C; `0900` na 1ª inicialização; BR Code: `0001` crédito, `0004` débito, `0012` refeição/alimentação |
| 31 | Identificação do cartão (BR Code) | LLVAR | ASC | Prefixo 1 BCD |
| 34 | Código de Segurança (CVV) | LLVAR | ASC | 1º byte: 1=coletado, 2=ilegível, 9=não possui; demais 5 bytes com o código |
| 35 | Trilha 2 (Tag 57) | LLVAR | BIN | Criptografada (Anexo M) no envio ao Host |
| 38 | Código de autorização | 6 | ASC | No cancelamento, código da transação original |
| 39 | Código de resposta (Tag 8A) | 3 | ASC | `000` = OK; ≠ 000 → descritivo no BIT 63/06 |
| 41 | Número Lógico do Terminal (Tag 9F1C) | 8 | ASC | Tabela 1B |
| 42 | Código do Estabelecimento (Tag 9F16) | 8 | BCD | `EEEEEEEEEEEE`+`LLLL`, zeros à esquerda |
| 43 | Código de Estabelecimento do Acquirer | LLVAR | BCD | Estabelecimento físico do terminal |
| 45 | Trilha 1 | LLVAR | ASC | Criptografada (Anexo M) |
| 47 | Dados estatísticos | LLLVAR | TLLV | Sub 04 (telecom da transação anterior), sub 07 (suprimentos TEF móvel) |
| 49 | Código da moeda (Tag 5F2A) | 2 | BCD | Formato `0NNN`, tabela 6C; DCC usa moeda selecionada |
| 52 | PIN Block | 8 | BIN | Senha criptografada |
| 53 | Tipo de criptografia | LLVAR | BCD/BIN | 01=DUKPT (OP1–OP3), 02=Master/Session Key (OP4), 03=DUKPT 3DES |
| 54 | Valores adicionais | LLLVAR | BCD | Pares código (01 taxa serviço, 02 Compre&Saque, 03 taxa embarque, 05 valor efetivo do cancelamento, 35 valor original PP, 61 saldo, 63/64 parcela/entrada...) + valor 9(8)V99; `99` encerra |
| 55 | Dados moedeiro | LLLVAR | TLLV | Sub 01 (TIBC 1.0), 02 (TIBC 3.0), 07 |
| 56 | Token e PAR | 29 | ASC | Uso exclusivo do produto transporte |
| 57 | Programa Promocional (PP) | LLLVAR | TLLV | Sub 01 (confirmação resgate TEF), 02 (XLS Server: código/mensagem de resposta, comprovante PP, e-cupons) |
| 60 | Informações adicionais | LLLVAR | TLLV | Sub 01 (tabelas 3E/D4/D6), 02 (produtos tabela 5X), 04 (Pague Conta: código de barras 44 pos.), 26 (parcelamento: parcelas/juros/CET), 33 (DCC) |
| 61 | Dados do terminal/transação | LLLVAR | TLLV | Sub 01 (id do software `AXRRCCCCCVVY`), 04 (inicialização), 05 (versão de tabelas), 06 (DUKPT/KSI), 08 (parcelamento: tipo/parcelas/risco), 09 (transação original p/ cancelamento: documento+data+número lógico), 10 (fallback), 13, 14, 19, 21... |
| 62 | Dados EMV | LLLVAR | TLLV | Sub 05 (confirmação EMV TEF), 07 (resposta EMV do Host: ARPC tag 91, scripts tags 71/72), 08 (confirmação tarja/BR Code), 10 (indicativo de confirmação online `S` → enviar 1204), 29 (código da venda) |
| 63 | Dados do Host | LLLVAR | TLLV | Sub 01 (carga de tabelas), 06 (mensagem para display — descritivo do DE-39), 07 (tabela 6B), 08 (impressão), 13 (ECI e-commerce), 29, 31, 37, 38... |

- **Matriz de obrigatoriedade por fluxo** — transcrição completa da [matriz de mensagens](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) (transações de autorização, spec 4.1-09d). Legenda: **M** = mandatório; número = condicional segundo a nota correspondente da spec; `-` = ausente. Colunas: **Cr** = Créditos (fluxos 01 e 05), **Db** = Débitos (fluxos 03, 04, 15, 18 e 32), **Mo** = Moedeiro (fluxo 19), **Ca** = Cancelamento (fluxo 06), nas direções SEND (S) e RECV (R). Esta tabela é o **dado declarativo** carregado pelo `FlowValidator` — qualquer divergência com a referência é bug.

| BIT | Sub | Cr S | Cr R | Db S | Db R | Mo S | Mo R | Ca S | Ca R |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| 02 | — | 07 | - | 07 | - | M | - | 07 | - |
| 03 | — | M | M | M | M | M | M | M | M |
| 04 | — | M | 12 | M | 12 | M | - | 19 | - |
| 11 | — | M | M | M | M | M | M | M | M |
| 12 | — | M | M | M | M | M | M | M | M |
| 14 | — | 02 | - | 02 | - | M | - | 02 | - |
| 22 | — | M | - | M | - | M | - | M | - |
| 23 | — | 28 | - | 28 | - | - | - | 28 | - |
| 24 | — | M | - | M | - | M | - | M | - |
| 31 | — | 01 | - | 01 | - | - | - | 01 | - |
| 34 | — | 08 | - | 08 | - | - | - | 08 | - |
| 35 | — | 01 | - | 01 | - | - | - | 01 | - |
| 38 | — | 04 | 13 | 04 | 13 | M | 13 | 19 | 13 |
| 39 | — | 32 | M | 32 | M | - | M | - | M |
| 41 | — | M | M | M | M | M | M | M | M |
| 42 | — | M | - | M | - | M | - | 19 | - |
| 43 | — | M | - | M | - | M | - | M | - |
| 45 | — | 01 | - | 01 | - | - | - | 01 | - |
| 47 | 04 | M | - | M | - | M | - | M | - |
| 47 | 07 | 30 | - | 30 | - | 30 | - | 30 | - |
| 49 | — | M | - | M | - | M | - | M | - |
| 52 | — | 06 | - | 06 | - | 06 | - | 06 | - |
| 53 | — | 06 | - | 06 | - | 06 | - | 06 | - |
| 54 | 01 | 08 | - | 08 | - | - | - | - | - |
| 54 | 02 | - | - | 08 | - | - | - | - | - |
| 54 | 03 | 08 | - | 08 | - | - | - | - | - |
| 54 | 04 | - | - | 08 | - | - | - | - | - |
| 54 | 05 | - | - | - | - | - | - | M | - |
| 54 | 06 | 29 | - | 29 | - | - | - | - | - |
| 54 | 08 | 33 | - | - | - | - | - | - | - |
| 54 | 09 | 35 | - | 35 | - | 35 | - | 35 | - |
| 54 | 10 | 42 | - | - | - | - | - | - | - |
| 54 | 32 | - | - | - | 14 | - | - | - | - |
| 54 | 33 | - | - | - | 14 | - | - | - | - |
| 54 | 34 | - | - | - | 14 | - | - | - | - |
| 54 | 35 | - | 12 | - | 12 | - | - | - | - |
| 54 | 55 | - | 12 | - | - | - | - | - | - |
| 55 | 01 | - | - | - | - | 15 | - | - | - |
| 55 | 02 | - | - | - | - | 16 | - | - | - |
| 55 | 07 | 09 | - | 09 | - | - | - | 09 | - |
| 56 | — | - | 12 | - | 12 | - | - | - | 12 |
| 57 | 02 | - | 12 | - | 12 | - | - | - | - |
| 60 | 01 | 10 | - | 10 | - | 10 | - | - | - |
| 60 | 02 | 10 | - | 10 | - | 10 | - | - | - |
| 60 | 03 | 18 | - | 18 | - | - | - | - | - |
| 60 | 04 | 08 | - | 08 | - | - | - | - | - |
| 60 | 26 | 39 | - | - | - | - | - | - | - |
| 60 | 33 | 33 | - | - | - | - | - | - | - |
| 61 | 01 | M | - | M | - | M | - | M | - |
| 61 | 08 | 08 | - | 08 | - | - | - | - | - |
| 61 | 09 | - | - | - | - | - | - | 19 | - |
| 61 | 10 | 22 | - | 22 | - | - | - | M | - |
| 61 | 13 | 23 | - | 23 | - | - | - | 23 | - |
| 61 | 14 | M | - | M | - | M | - | M | - |
| 61 | 19 | M | M | M | M | M | M | 19 | M |
| 61 | 21 | M | - | M | - | - | - | - | - |
| 61 | 22 | - | - | - | - | - | - | 19 | - |
| 61 | 36 | 38 | - | 38 | - | - | - | - | - |
| 61 | 39 | 34 | - | 34 | - | - | - | 34 | - |
| 61 | 40 | 38 | - | 38 | - | - | - | - | - |
| 61 | 41 | 01 | - | 01 | - | - | - | 01 | - |
| 61 | 42 | 38 | - | 38 | - | - | - | - | - |
| 61 | 44 | 01 | - | 01 | - | - | - | 01 | - |
| 61 | 45 | 01 | - | 01 | - | - | - | 01 | - |
| 62 | 05 | 17 | - | 17 | - | - | - | 17 | - |
| 62 | 07 | - | 12 | - | 12 | - | - | - | 12 |
| 62 | 08 | 17 | - | 17 | - | - | - | 17 | - |
| 62 | 10 | - | 12 | - | 12 | - | - | - | 12 |
| 62 | 11 | - | 12 | - | 12 | - | - | - | 12 |
| 62 | 29 | 17 | - | 17 | - | - | - | 17 | - |
| 63 | 05 | - | - | - | 14 | - | - | - | - |
| 63 | 06 | - | M | - | M | - | M | - | M |
| 63 | 07 | - | 12 | - | 12 | - | 12 | - | 12 |
| 63 | 08 | - | 12 | - | 12 | - | 12 | - | 12 |
| 63 | 22 | - | 12 | - | 12 | - | 12 | - | 12 |
| 63 | 28 | - | 12 | - | - | - | - | - | 12 |
| 63 | 29 | - | 14 | - | 14 | - | 14 | - | 14 |
| 63 | 31 | - | 14 | - | 14 | - | - | - | 14 |
| 63 | 32 | - | 12 | - | - | - | - | - | - |
| 63 | 33 | - | 12 | - | - | - | - | - | - |
| 63 | 37 | - | 12 | - | 12 | - | - | - | - |
| 63 | 38 | - | 12 | - | 12 | - | - | - | 12 |

> **Linhas ausentes em todos os fluxos de autorização** (presentes na referência, declaradas como `-` em todas as 8 colunas — mantidas no dado declarativo para fidelidade): BIT 13; 54/40–47; 57/01; 61/04, 61/05, 61/06, 61/15, 61/17, 61/18, 61/20, 61/29–35, 61/37, 61/38, 61/43; 63/01, 63/09, 63/10, 63/34, 63/36.

**API code-first do dialeto (Java 21 — pacote `com.bifrost.b8583.dialect.cielo`):**

```java
public final class CieloDialect {
    public static Packager packager();          // Packager imutável "cielo-tef-4.1"
    public static final String NAME = "cielo-tef-4.1";
}

public enum CieloFlow {                          // fluxos priorizados da spec 4.1-09d
    CREDITO_01, CREDITO_05,
    DEBITO_03, DEBITO_04, DEBITO_15, DEBITO_18, DEBITO_32,
    MOEDEIRO_19, CANCELAMENTO_06;
    public Set<BitRef> mandatoryBits(Direction direction);       // "M" da matriz acima
    public Set<BitRef> conditionalBits(Direction direction);     // condicionais com nota
}
public enum Direction { SEND, RECV }
public record BitRef(int bit, OptionalInt subfield) {}           // ex.: 61/09 → BitRef(61, 9)

public final class FlowValidator {               // matriz como dado, não código
    public ValidationReport validate(IsoMessage msg, CieloFlow flow,
                                     Direction direction, ValidationMode mode);
    // STRICT: BIT mandatório ausente → MissingMandatoryBitException(flow, bitRef)
    // LENIENT: retorna report com warnings e não lança
}

public final class CieloSubfieldParser implements SubElementParser-like {
    // Nível 2 TLLV: [TamSub 2 BCD][Id 1 BCD][payload] repetido até consumir o BIT
    public Map<Integer, byte[]> parse(byte[] bitPayload);        // subId → payload
    public byte[] pack(SequencedMap<Integer, byte[]> subFields); // calcula TamSub automaticamente
}
```

**Exemplo de uso — venda crédito (fluxo 01) e resposta:**

```java
Packager cielo = CieloDialect.packager();                       // startup, único por processo
String mti = GenericMti.X200.resolve(cielo.mtiVersion());       // "1200"

IsoMessage venda = new IsoMessage(mti);
venda.setField(3, "003000");  venda.setField(4, "000000015050");
venda.setField(11, "123456"); /* ... demais BITs M do fluxo 01 SEND ... */
new FlowValidator().validate(venda, CieloFlow.CREDITO_01, Direction.SEND,
                             ValidationMode.STRICT);            // matriz satisfeita
byte[] wire = cielo.packer().pack(venda);

IsoMessage resp = cielo.unpacker().unpack(hostBytes);           // RECV
String rc = resp.getField(39);                                  // "000" = aprovada (3 ASC)
String display = resp.getSubFields(63).get("06");               // mensagem do Host
boolean confirmar = "S".equals(resp.getSubFields(62).get("10")); // exige 1204
```

## 8. Modelo de Dados

N/A — biblioteca sem persistência. Golden files são recursos de teste versionados no repositório da b8583.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| Requisito | Alvo | Verificação |
| :-- | :-- | :-- |
| Pack/unpack mensagem Cielo completa (2 níveis) | **P50 < 1ms; P99 < 5ms** (mesmo budget da SPEC-010, incluindo decomposição de subcampos TLLV) | JMH com o golden file de crédito SEND completo |
| Throughput | **≥ 20.000 msg/s por core** (mensagem Cielo completa, nível 2 incluído) | JMH throughput mode |
| Thread-safety | Packager `cielo-tef-4.1` imutável, único por processo; 100 threads concorrentes sem falha | Teste de concorrência |
| Cobertura | **> 95% de linha, > 90% de branch**, incluindo todos os sub-parsers de nível 2 | JaCoCo gate no CI |
| Conformidade | **100% dos golden files** verdes (inventário mínimo de 24 vetores) por fluxo priorizado | Harness de conformidade no CI |
| Memória | **≤ 1,5MB** de footprint do packager Cielo (registry + subfield registries dos BITs 47–63) | Teste de footprint |

## 10. Segurança

- **PCI-DSS:** BITs 35/45 (trilhas) e 52 (PIN block) transitam pela lib como binário opaco (já criptografados pelo conector, Anexo M / DUKPT) e são sempre mascarados no dump (política da SPEC-011 estendida ao BIT 34 — código de segurança — e ao KSN do 61/06 e 63/45).
- **Golden files sem dados reais:** vetores usam PANs de teste (BIN 4111...), trilhas sintéticas e chaves fictícias; verificação automatizada no CI impede commit de PAN válido por dígito verificador (Luhn) fora da faixa de teste.
- Ameaças de parsing hostil (mensagens malformadas do Host) mitigadas pelas exceptions tipadas e validação de prefixo da SPEC-010 (referenciar SPEC-004).

## 11. Observabilidade

- Hooks da SPEC-010/011 com dimensão de dialeto: o Huginn expõe erros e latência de serialização Cielo em `huginn_phase_duration_seconds{phase="serialize"}` e `huginn_iso_errors_total{acquirer="cielo"}`.
- Erros de nível 2 identificam **BIT e identificador do subcampo** (ex.: `Bit 61/09: comprimento inválido`) para diagnóstico direto contra a spec 4.1-09d.
- Dump mascarado do dialeto imprime subcampos decompostos (nível 2), não apenas o blob do BIT.

## 12. Critérios de Aceite

```gherkin
Cenário: Pack de autorização de crédito conforme golden file
  Dado os campos mandatórios do fluxo 01 (crédito) preenchidos
  Quando serializar com o packager "cielo-tef-4.1"
  Então o resultado deve ser byte a byte idêntico ao golden file de crédito SEND
  E o prefixo do BIT 61 deve estar em BCD no formato LLLVAR de 2 bytes

Cenário: Unpack de resposta de crédito aprovada
  Dado o golden file de resposta de crédito RECV com DE-39 = "000"
  Quando o Unpacker processar a mensagem
  Então DE-39 deve ser "000" com 3 posições ASC
  E o subcampo 63/06 deve conter a mensagem de display do Host
  E os subcampos 62/07 devem expor as tags EMV 91, 71 e 72 quando presentes

Cenário: Parse em dois níveis do BIT 61
  Dado um BIT 61 contendo os subcampos 01, 14 e 19
  Quando o parser de nível 2 processar o campo
  Então deve retornar três subcampos identificados por 01, 14 e 19
  E cada subcampo deve ter o payload com o tamanho declarado no seu prefixo
  E a soma dos blocos deve consumir exatamente o tamanho do BIT 61

Cenário: Pack de cancelamento com dados da transação original
  Dado o fluxo 06 com BIT 54 código 05 (valor efetivo do cancelamento)
  E o subcampo 61/09 com número do documento, data (AAMMDD) e número lógico
  Quando serializar a mensagem
  Então o BIT 38 deve conter o código de autorização da transação original
  E a matriz de obrigatoriedade do fluxo 06 deve ser satisfeita

Cenário: Validação de matriz de obrigatoriedade em modo STRICT
  Dado o fluxo 19 (moedeiro) sem o BIT 02 (PAN) preenchido
  Quando serializar em modo STRICT
  Então deve lançar exceção informando o BIT mandatório ausente e o fluxo
  E em modo LENIENT deve registrar warning e serializar mesmo assim

Cenário: Subcampo 54 encerrado pelo código 99
  Dado um BIT 54 com os códigos de valor 01 e 03 seguidos do código 99
  Quando o parser processar o campo
  Então deve retornar dois valores no formato 9(8)V99
  E deve parar a leitura ao encontrar o código 99

Cenário: Divergência de prefixo BCD coberta por teste
  Dado o BIT 35 (Trilha 2) com 37 posições de dados
  Quando serializar com o dialeto Cielo
  Então o prefixo deve ocupar 1 byte BCD
  E o mesmo campo no dialeto base ISO deve ocupar 2 dígitos ASCII

Cenário: Confirmação online sinalizada pelo Host
  Dado uma resposta com subcampo 62/10 igual a "S"
  Quando o unpack expor os subcampos ao consumidor
  Então o consumidor deve conseguir identificar a exigência de envio da confirmação 1204
  E o dado deve estar acessível como subcampo tipado, não como blob

Cenário: Roundtrip completo por fluxo
  Dado os golden files de crédito, débito, moedeiro e cancelamento
  Quando executar unpack seguido de pack para cada vetor
  Então cada mensagem reserializada deve ser idêntica ao vetor original

Cenário: Dump mascarado de mensagem Cielo
  Dado uma mensagem Cielo com BITs 35, 45 e 52 preenchidos
  Quando gerar o ISO Dump
  Então trilhas e PIN block devem aparecer mascarados
  E os subcampos de nível 2 devem aparecer decompostos com seus identificadores

Cenário: Mensagem truncada no meio de um subcampo TLLV
  Dado um BIT 61 cujo prefixo do subcampo 09 declara 17 bytes
  E a mensagem termina após 10 bytes do payload
  Quando o parser de nível 2 processar
  Então deve lançar UnexpectedEndOfMessageException
  E o contexto deve citar "Bit 61/09", a posição do cursor e os bytes faltantes

Cenário: Soma dos subcampos excede o tamanho do BIT
  Dado um BIT 62 cujo prefixo LLLVAR declara 20 bytes
  E os prefixos internos dos subcampos somam 25 bytes
  Quando o parser de nível 2 processar
  Então deve lançar InvalidLengthPrefixException
  E informar o tamanho declarado do BIT versus o consumo dos subcampos

Cenário: Encoding de prefixo errado detectado
  Dado uma mensagem onde o prefixo do BIT 61 chega em ASCII ("045")
  E o dialeto Cielo espera 2 bytes BCD
  Quando o unpack processar em modo STRICT
  Então deve lançar InvalidLengthPrefixException ou InvalidFieldValueException
  E o contexto deve citar o BIT 61 e o encoding esperado (BCD)

Cenário: Definição divergente do ISO base coberta (DE-39 com 2 posições)
  Dado uma mensagem de resposta com DE-39 de apenas 2 posições ("00")
  Quando o unpack Cielo processar em modo STRICT
  Então o parsing deve falhar com exceção tipada citando o DE-39
  E a mensagem deve indicar o tamanho esperado de 3 posições ASC

Cenário: Performance com mensagem Cielo completa
  Dado o benchmark JMH com o golden file de crédito SEND completo
  Quando executar pack e unpack (incluindo nível 2) em um único core
  Então o P99 deve ser inferior a 5ms e o P50 inferior a 1ms
  E o throughput deve ser de no mínimo 20.000 mensagens/segundo por core
```

## 13. Plano de Entrega

**Fatias nomeadas (tamanho: P ≈ ≤2 dias, M ≈ 3–5 dias, G ≈ 1–2 semanas):**

| Fatia | Conteúdo | Tam. | DoR (verificável) | DoD (verificável) |
| :-- | :-- | :-- | :-- | :-- |
| **S1** | Definições de nível 1: BITs simples e prefixos BCD (23–56), com todas as divergências de tipo/tamanho da tabela da seção 6 | M | SPEC-011 S1–S3 mergeadas; [`cielo-mapa-bits.md`](../referencias/dialeto-cielo/cielo-mapa-bits.md) revisado | Cada linha da tabela de divergências coberta por ≥ 1 teste; prefixos BCD 1/2 bytes verdes |
| **S2** | `CieloSubfieldParser` TLLV (nível 2) + registry de subcampos dos BITs 47, 53, 54, 55, 57 | G | S1 mergeada; estrutura TLLV validada contra a spec 4.1-09d | Parse/pack simétricos por subcampo; BIT 54 com código `99` de término; erros citam `bit/sub` |
| **S3** | Registry de subcampos dos BITs 60, 61, 62, 63 (maior volume da spec) | G | S2 mergeada | Todos os subcampos das tabelas da seção 7 registrados e testados (inclusive 62/07 ARPC/scripts e 62/10) |
| **S4** | Matriz de obrigatoriedade por fluxo (dado declarativo da seção 7) + `FlowValidator` STRICT/LENIENT | M | S1 mergeada; matriz da seção 7 conferida contra [`cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) | Diff automatizado matriz-código × referência sem divergência; cenários STRICT/LENIENT verdes |
| **S5** | Golden files: crédito (01/05) e débito (03/04/15/18/32), SEND e RECV, + harness de conformidade | M | S3 mergeada; formato `.golden` da seção 6 aprovado; massa sintética aprovada pela segurança | ≥ 18 vetores de crédito/débito verdes (pack, unpack, roundtrip); CI com verificação Luhn ativa |
| **S6** | Golden files: cancelamento (06) e moedeiro (19); suíte de roundtrip completa e integração do dump mascarado | M | S4 e S5 mergeadas | Inventário mínimo de 24 vetores completo e verde; dump decompõe nível 2 mascarado; JMH da seção 9 no CI |

- **DoR da spec (atendido):** SPEC-011 especificada (`ready`) como base; referências [`cielo-mapa-bits.md`](../referencias/dialeto-cielo/cielo-mapa-bits.md) e [`cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) revisadas e transcritas nesta spec (matriz completa na seção 7); fluxos priorizados definidos (crédito, débito, cancelamento; moedeiro em S6) — pendente apenas o aceite da massa sintética pela segurança, exigido no DoR da fatia S5.
- **DoD da spec:** golden files 100% verdes nos fluxos priorizados (24+ vetores); matriz validada automaticamente contra a referência; tabela de divergências (seção 6) coberta por pelo menos um teste cada; dump mascarado auditado; cobertura > 95% linha / > 90% branch; documentação do dialeto publicada para o time do conector Cielo.

## 14. Referências

**Fontes normativas transformadas (v3/referencias):**

- [`v3/referencias/dialeto-cielo/cielo-mapa-bits.md`](../referencias/dialeto-cielo/cielo-mapa-bits.md) — Descrição dos BITs, spec Cielo TEF Dedicado 4.1-09d (págs. 266–285): lista exaustiva de BITs, subcampos e domínios
- [`v3/referencias/dialeto-cielo/cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) — Matriz de BITs por fluxo (créditos 01/05, débitos 03/04/15/18/32, moedeiro 19, cancelamento 06)
- [`v3/referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) — base ISO para a tabela de divergências

**Documentos v2 relacionados:**

- [`v2/services/huginn.md`](../../v2/services/huginn.md) — §2.1 (single-message TEF, X-notation), §3.7 (mapeamento REST ↔ ISO), §3.10/§3.11 (conector por adquirente)
- [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md) — padrões não-funcionais herdados
