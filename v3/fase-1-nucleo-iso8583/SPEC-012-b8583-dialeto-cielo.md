---
id: SPEC-012
title: "b8583 — Dialeto Cielo (TEF Dedicado)"
phase: 1
services: [b8583, huginn]
depends_on: [SPEC-011]
status: proposed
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
3. **Golden files:** vetores hex versionados no repositório da lib (`src/test/resources/cielo/`), um por fluxo × direção, derivados dos exemplos da spec 4.1-09d; qualquer mudança de serialização quebra o teste de conformidade.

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

- **Matriz de obrigatoriedade por fluxo** (resumo da [matriz de mensagens](../referencias/dialeto-cielo/cielo-matriz-mensagens.md); M = mandatório, números = condição/nota da spec, `-` = ausente):

| Fluxo | Direção | BITs mandatórios (M) | Condicionais relevantes |
| :-- | :-- | :-- | :-- |
| Crédito (01/05) | SEND | 03, 04, 11, 12, 22, 24, 41, 42, 43, 47/04, 49, 61/01, 61/14, 61/19, 61/21 | 02 (nota 07), 14 (02), 23 (28), 35 (01), 38 (04), 52/53 (06 — senha online), 54/01·03 (08), 55/07 (09), 60/01·02 (10), 61/10 (22), 62/05·08 (17) |
| Crédito (01/05) | RECV | 03, 11, 12, 38 (13), 39, 41, 61/19, 63/06 | 04 (12), 54/35·55 (12), 56, 57/02, 62/07·10·11, 63/07·08·22·28·29·31·37·38 |
| Débito (03/04/15/18/32) | SEND | Mesmos M do crédito | 54/02·04 (08 — Compre&Saque débito); demais condicionais análogos |
| Débito (03/04/15/18/32) | RECV | 03, 11, 12, 38 (13), 39, 41, 61/19, 63/06 | 54/32·33·34 (14 — juros/TAC/IOF), 63/05 (14) |
| Moedeiro (19) | SEND | 02, 03, 04, 11, 12, 14, 22, 24, 41, 42, 43, 49, 61/01, 61/14, 61/19 | 47/07 (30), 52/53 (06), 55/01 (15 — TIBC 1.0), 55/02 (16 — TIBC 3.0), 60/01·02 (10) |
| Moedeiro (19) | RECV | 03, 11, 12, 39, 41, 61/19, 63/06 | 38 (13), 63/07·08·22·29 |
| Cancelamento (06) | SEND | 03, 11, 12, 22, 24, 41, 43, 49, 54/05 (valor efetivo), 61/10, 61/14 | 02 (07), 04 (19), 38 (19 — autorização original), 42 (19), 61/09 (19 — dados da transação original), 61/19 (19), 62/05·08 (17) |
| Cancelamento (06) | RECV | 03, 11, 12, 39, 41, 61/19, 63/06 | 38 (13), 56, 62/07·10·11, 63/07·08·22·28·29·31·38 |

## 8. Modelo de Dados

N/A — biblioteca sem persistência. Golden files são recursos de teste versionados no repositório da b8583.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| Requisito | Alvo |
| :-- | :-- |
| Pack/unpack mensagem Cielo completa (2 níveis) | P99 < 5ms (mesmo budget da SPEC-010, incluindo subcampos) |
| Thread-safety | Packager `cielo-tef-4.1` imutável, único por processo |
| Cobertura | > 95%, incluindo todos os sub-parsers de nível 2 |
| Conformidade | 100% dos golden files por fluxo priorizado (crédito, débito, cancelamento) |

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
```

## 13. Plano de Entrega

**Fatias sugeridas:**

1. Definições de nível 1: todos os BITs simples e prefixos BCD (23–56), com divergências de tipo/tamanho.
2. `SubfieldParser` TLLV Cielo (nível 2) + registry de subcampos dos BITs 47, 53, 54, 55, 57.
3. Registry de subcampos dos BITs 60, 61, 62, 63 (maior volume da spec).
4. Matriz de obrigatoriedade por fluxo (dados declarativos + validação STRICT/LENIENT).
5. Golden files: crédito (01/05) e débito (03/04/15/18/32), SEND e RECV.
6. Golden files: cancelamento (06) e moedeiro (19); suíte de roundtrip e integração do dump.

- **DoR:** SPEC-011 entregue; referências [`cielo-mapa-bits.md`](../referencias/dialeto-cielo/cielo-mapa-bits.md) e [`cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) revisadas; fluxos priorizados confirmados com o time do Huginn; massa de teste sintética aprovada pela segurança.
- **DoD:** golden files 100% verdes nos fluxos priorizados; matriz validada automaticamente; tabela de divergências (seção 6) coberta por pelo menos um teste cada; dump mascarado auditado; cobertura > 95%; documentação do dialeto publicada para o time do conector Cielo.

## 14. Referências

**Fontes normativas transformadas (v3/referencias):**

- [`v3/referencias/dialeto-cielo/cielo-mapa-bits.md`](../referencias/dialeto-cielo/cielo-mapa-bits.md) — Descrição dos BITs, spec Cielo TEF Dedicado 4.1-09d (págs. 266–285): lista exaustiva de BITs, subcampos e domínios
- [`v3/referencias/dialeto-cielo/cielo-matriz-mensagens.md`](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) — Matriz de BITs por fluxo (créditos 01/05, débitos 03/04/15/18/32, moedeiro 19, cancelamento 06)
- [`v3/referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) — base ISO para a tabela de divergências

**Documentos v2 relacionados:**

- [`v2/services/huginn.md`](../../v2/services/huginn.md) — §2.1 (single-message TEF, X-notation), §3.7 (mapeamento REST ↔ ISO), §3.10/§3.11 (conector por adquirente)
- [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md) — padrões não-funcionais herdados
