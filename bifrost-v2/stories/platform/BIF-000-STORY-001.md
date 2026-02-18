# História: Camada de Tipos e Formatação de Primitivos ISO

**ID:** STORY-001

## 1. Dependências

| Blocked By | Blocks                          |
| :--------- | :------------------------------ |
| -          | STORY-003, STORY-005, STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                |
| :------ | :-------------------- |
| RULE-03 | Alinhamento e Padding |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero uma camada
de utilitários que represente e formate todos os tipos primitivos
definidos na norma ISO 8583, garantindo que cada campo respeite
seu tipo de dado, tamanho, alinhamento e regras de padding para
evitar corrupção do offset da mensagem.

A norma ISO 8583 (versões 1987, 1993 e 2003) define os seguintes
**tipos primitivos de conteúdo** para os data elements:

### 3.1 Tipos de Conteúdo (Content Types)

| Tipo | Nome Completo           | Caracteres Permitidos                      |
| :--- | :---------------------- | :----------------------------------------- |
| a    | Alphabetic              | A-Z, a-z e espaço em branco                |
| n    | Numeric                 | 0-9                                        |
| s    | Special                 | Caracteres especiais (pontuação, símbolos) |
| an   | Alphanumeric            | a + n (letras e dígitos)                   |
| as   | Alpha-Special           | a + s (letras e especiais)                 |
| ns   | Numeric-Special         | n + s (dígitos e especiais)                |
| ans  | Alphanumeric-Special    | a + n + s (letras, dígitos e especiais)    |
| anp  | Alphanum. + Pad (2021)  | a + n + pad char (espaço ou zero)          |
| ansb | Alphanum. + Binary      | a + n + s + b (misto texto/binário)        |
| b    | Binary                  | Dados binários brutos (bytes/octetos)      |
| z    | Track 2 / Track 3       | Charset ISO/IEC 7813 (Track 2) e 4909      |
| x+n  | Signed Numeric (Amount) | 'C' (crédito) ou 'D' (débito) + dígitos    |
| xn   | Fee Amount (2021)       | Sinal implícito + n (sem separador '+')    |

### 3.2 Detalhamento por Tipo

#### `a` — Alphabetic

- **Caracteres:** letras do alfabeto latino (A-Z, a-z) e espaço.
- **Alinhamento:** left-justified (alinhado à esquerda).
- **Padding:** preenchido com espaços `' '` à direita.
- **Exemplo:** Campo `a 10` com valor `"VISA"` →
  `"VISA      "` (6 espaços à direita).

#### `n` — Numeric

- **Caracteres:** somente dígitos (0-9).
- **Alinhamento:** right-justified (alinhado à direita).
- **Padding:** preenchido com zeros `'0'` à esquerda.
- **Encoding ASCII:** cada dígito ocupa 1 byte (ex: `"12"` =
  `0x31 0x32`).
- **Encoding BCD (Packed):** dois dígitos por byte
  (ex: `"12"` = `0x12`). Para quantidade ímpar de dígitos,
  o nibble superior do primeiro byte é preenchido com `0x0`
  (ex: `"123"` = `0x01 0x23`).
- **Exemplo:** Campo `n 12` com valor `"15050"` →
  `"000000015050"`.

#### `s` — Special Characters

- **Caracteres:** caracteres especiais e de pontuação
  (ex: `.`, `,`, `-`, `/`, `@`, `#`, `*`, `(`, `)`, etc.).
- **Alinhamento:** left-justified.
- **Padding:** preenchido com espaços `' '` à direita.
- **Uso:** raramente sozinho; mais comum em combinação
  (`as`, `ns`, `ans`).

#### `an` — Alphanumeric

- **Caracteres:** letras (A-Z, a-z) e dígitos (0-9).
- **Alinhamento:** left-justified.
- **Padding:** preenchido com espaços `' '` à direita.
- **Exemplo:** Campo `an 16` com valor `"POS01A"` →
  `"POS01A          "` (10 espaços à direita).

#### `as` — Alpha-Special

- **Caracteres:** letras (A-Z, a-z) e caracteres especiais.
- **Alinhamento:** left-justified.
- **Padding:** preenchido com espaços `' '` à direita.
- **Uso:** campos com nomes que podem conter acentos ou
  hifens, mas sem dígitos.

#### `ns` — Numeric-Special

- **Caracteres:** dígitos (0-9) e caracteres especiais.
- **Alinhamento:** left-justified.
- **Padding:** preenchido com espaços `' '` à direita.
- **Uso:** campos como datas formatadas (`"2026-02-11"`),
  valores com separador decimal, etc.

#### `ans` — Alphanumeric-Special

- **Caracteres:** letras, dígitos e caracteres especiais.
  É o tipo mais permissivo para dados textuais.
- **Alinhamento:** left-justified.
- **Padding:** preenchido com espaços `' '` à direita.
- **Exemplo:** Campo `ans 40` com valor `"Rua ABC, 123"` →
  `"Rua ABC, 123"` + 28 espaços à direita.

#### `b` — Binary

- **Caracteres:** dados binários puros (sequência de bytes).
- **Comprimento:** sempre medido em **bytes** (8 bits),
  com mínimo de 1 byte.
- **Alinhamento:** sem alinhamento (passthrough).
- **Padding:** sem padding — o dado deve ter o tamanho exato.
- **Representação:** geralmente serializado/deserializado como
  array de bytes ou string hexadecimal.
- **Uso:** bitmaps, PINs criptografados, MACs, hashes.
- **Exemplo:** Bitmap primário (campo 1, `b 8`) →
  8 bytes = 64 bits representando campos 1-64.

#### `z` — Track 2 / Track 3 Data

- **Charset:** definido pela ISO/IEC 7813 (Track 2) e
  ISO/IEC 4909 (Track 3).
- **Caracteres:** dígitos 0-9, separadores `=` (ou `D`),
  e caracteres de controle de trilha.
- **Encoding:** pode ser transmitido em BCD onde cada
  caractere ocupa um nibble (4 bits).
- **Alinhamento:** left-justified.
- **Padding:** preenchido com `'F'` (nibble `0xF`) à
  direita para completar o último byte quando ímpar.
- **Uso:** campo 35 (Track 2) e campo 36 (Track 3).
- **Exemplo:** `"4111111111111111=2612"` (PAN + separador
  - data de expiração).

#### `x+n` — Signed Numeric (Amount)

- **Formato:** 1 byte de sinal + `n` dígitos numéricos.
- **Sinal:** `'C'` para valores positivos (crédito) ou
  `'D'` para valores negativos (débito).
- **Alinhamento dos dígitos:** right-justified, zero-padded.
- **Uso:** campos de valor financeiro com indicação de
  direção (ex: campo 17 no padrão de conciliação).
- **Exemplo:** Campo `x+n 16` com valor crédito de 1500 →
  `"C000000000001500"`.

#### `anp` — Alphanumeric with Pad Character (2021)

- **Introduzido na ISO 8583:2021** para campos que
  permitem caracteres alfanuméricos com preenchimento
  por pad character (espaço ou zero).
- **Alinhamento:** depende do contexto — pode ser
  left-justified ou right-justified.
- **Uso:** Retrieval Reference Number (bit 37, `anp 12`)
  e Approval Code (bit 38, `anp 6`).
- **Diferença do `an`:** o `anp` explicita que o
  caractere de padding faz parte da representação
  válida do campo.

#### `ansb` — Alphanumeric-Special-Binary (2021)

- **Introduzido na ISO 8583:2021** para campos compostos
  que misturam dados textuais e binários.
- **Caracteres:** letras, dígitos, especiais e bytes
  binários brutos.
- **Uso:** campos compostos com datasets/sub-elementos
  como Message Error Indicator (bit 18, `ansb..140`),
  Card Acceptor Name/Location (bit 43, `ansb..9999`),
  e Additional Response Data (bit 44, `ansb..9999`).
- **Regra de parsing:** o conteúdo interno é estruturado
  via datasets (sub-elementos com tags numéricos).

#### `xn` — Fee Amount (2021)

- **Variante da ISO 8583:2021** para sub-elementos de
  fee amounts (ex: bit 46, sub-elemento 46-2).
- **Formato:** `xn 13` — 1 byte de sinal (`C`/`D`) +
  12 dígitos numéricos (currency + minor unit + value).
- **Diferença do `x+n`:** na versão 2021, a notação
  omite o `+`, e o campo inclui currency code e minor
  unit embutidos no valor.

### 3.3 Tipos de Comprimento (Length Types)

| Tipo    | Descrição                      | Tamanho Máx. |
| :------ | :----------------------------- | :----------- |
| Fixed   | Comprimento fixo (sem prefixo) | Definido     |
| LVAR    | Prefixo de 1 dígito            | 9            |
| LLVAR   | Prefixo de 2 dígitos           | 99           |
| LLLVAR  | Prefixo de 3 dígitos           | 999          |
| LLLLVAR | Prefixo de 4 dígitos           | 9999         |

Para campos de comprimento variável, o prefixo indica
a quantidade de caracteres (ou bytes, para binário) que
se seguem.

**Encoding do prefixo:**

- **ASCII:** cada dígito do prefixo ocupa 1 byte.
- **BCD:** o prefixo é compactado (2 dígitos por byte).

### 3.4 Representações de Dados na ISO 8583

Na ISO 8583, um mesmo dado pode ser **representado** de
formas diferentes dependendo do contexto: armazenamento,
transmissão, debug ou visualização humana. Entender as
representações é fundamental para implementar conversões
corretas — especialmente entre **hexadecimal e binário**,
essencial para a leitura de bitmaps.

**Representação** é a forma como um valor é expresso em
um determinado sistema numérico ou codificação. O valor
subjacente é o mesmo; o que muda é como ele é escrito,
transmitido ou exibido.

#### 3.4.1 Sistemas Numéricos

| Sistema     | Base | Símbolos         | Uso na ISO 8583      |
| :---------- | :--- | :--------------- | :------------------- |
| Binário     | 2    | `0`, `1`         | Bitmaps (bit a bit)  |
| Decimal     | 10   | `0`-`9`          | Campos numéricos (n) |
| Hexadecimal | 16   | `0`-`9`, `A`-`F` | Bitmaps serializados |

#### 3.4.2 Tabela de Conversão Hex ↔ Binário

Esta tabela é a referência essencial para interpretar
bitmaps. Cada caractere hexadecimal corresponde a
exatamente **4 bits** (1 nibble):

| Hex | Binário | Dec | Hex | Binário | Dec |
| :-- | :------ | :-- | :-- | :------ | :-- |
| `0` | `0000`  | 0   | `8` | `1000`  | 8   |
| `1` | `0001`  | 1   | `9` | `1001`  | 9   |
| `2` | `0010`  | 2   | `A` | `1010`  | 10  |
| `3` | `0011`  | 3   | `B` | `1011`  | 11  |
| `4` | `0100`  | 4   | `C` | `1100`  | 12  |
| `5` | `0101`  | 5   | `D` | `1101`  | 13  |
| `6` | `0110`  | 6   | `E` | `1110`  | 14  |
| `7` | `0111`  | 7   | `F` | `1111`  | 15  |

**Exemplo prático — leitura de bitmap:**

```text
Bitmap Hex: "7220000000800000"

Conversão char a char:
  7    2    2    0    0    0    0    0
 0111 0010 0010 0000 0000 0000 0000 0000

  0    0    8    0    0    0    0    0
 0000 0000 1000 0000 0000 0000 0000 0000

Bits ativos (posição 1-based, MSB first):
  Bit 2 ✓  Bit 3 ✓  Bit 4 ✓
  Bit 7 ✓  Bit 11 ✓  Bit 41 ✓
```

#### 3.4.3 Codificações de Caracteres

Diferente dos sistemas numéricos, as **codificações**
definem como caracteres são mapeados para bytes:

| Codificação | Descrição                     | Bytes/Char |
| :---------- | :---------------------------- | :--------- |
| ASCII       | Padrão americano (7 bits)     | 1          |
| EBCDIC      | Padrão IBM mainframe (8 bits) | 1          |

**Exemplo — caractere `'5'`:**

| Codificação | Valor do Byte |
| :---------- | :------------ |
| ASCII       | `0x35`        |
| EBCDIC      | `0xF5`        |

#### 3.4.4 Formatos de Compactação

A ISO 8583 usa formatos de **compactação** que alteram
quantos bytes um dado ocupa:

| Formato    | Descrição                     | Exemplo          |
| :--------- | :---------------------------- | :--------------- |
| ASCII      | 1 dígito = 1 byte             | `"12"` = 2 bytes |
| BCD Packed | 2 dígitos = 1 byte (compacto) | `"12"` = 1 byte  |
| Binary Raw | Bytes diretos, sem conversão  | `0xAB` = 1 byte  |
| Hex String | 1 nibble = 1 char ASCII (0-F) | `0xAB` = `"AB"`  |

#### 3.4.5 De-Para por Componente ISO

Cada parte da mensagem ISO pode usar uma combinação
diferente de representação e compactação:

| Componente     | Representação comum           | Alternativa             |
| :------------- | :---------------------------- | :---------------------- |
| MTI            | ASCII (`0x31 0x32 0x30 0x30`) | BCD (`0x12 0x00`)       |
| Bitmap         | Hex String (16/32 chars)      | Binary Raw (8/16 bytes) |
| Campos `n`     | ASCII (1 byte/dígito)         | BCD (2 dígitos/byte)    |
| Campos `a/ans` | ASCII (1 byte/char)           | EBCDIC (1 byte/char)    |
| Campos `b`     | Binary Raw (N bytes)          | Hex String (2N chars)   |
| Campos `z`     | ASCII (1 byte/char)           | BCD (2 chars/byte)      |
| Prefixo LLVAR  | ASCII (`0x31 0x36` = "16")    | BCD (`0x16`)            |
| Prefixo LLLVAR | ASCII (`0x30 0x31 0x36`)      | BCD (`0x00 0x16`)       |

**Exemplo — valor `"1500"` em cada representação:**

```text
ASCII:      0x31 0x35 0x30 0x30  (4 bytes)
BCD Packed: 0x15 0x00            (2 bytes)
Hex String: "31353030"           (8 chars)
Binário:    00010101 00000000    (2 bytes)
Decimal:    1500                 (valor numérico)
```

### 3.5 Encodings Suportados pela Biblioteca

| Encoding | Aplicação                        | Detalhe                          |
| :------- | :------------------------------- | :------------------------------- |
| ASCII    | Campos textuais (a, an, ans)     | 1 byte por caractere             |
| EBCDIC   | Sistemas legados mainframe       | Tabela de codificação IBM        |
| BCD      | Campos numéricos (n) compactados | 2 dígitos por byte (packed)      |
| Hex      | Bitmaps e campos binários (b)    | 1 nibble por char hex (0-F)      |
| Binary   | Dados brutos (b)                 | Bytes diretos, sem transformação |

### 3.6 Constructed e Composite Data Elements (2021)

A ISO 8583:2021 introduz dois conceitos importantes
que afetam o parsing e a formatação de campos:

#### Constructed Data Elements

Marcados com `X` na coluna "Cons" do Annex C, são
campos cujos **sub-elementos possuem semântica fixa**
definida pela norma. Exemplos:

| Bit | Nome            | Sub-elementos                            |
| :-- | :-------------- | :--------------------------------------- |
| 3   | Processing Code | 3-1 (TxType), 3-2/3-3 (AccType)          |
| 4   | Amount Tx       | 4-1 (Currency), 4-2 (Minor), 4-3 (Value) |
| 12  | Date/Time Local | 12-1 (Date), 12-2 (Time)                 |
| 22  | POS Data Code   | 22-1 a 22-4 (4 nibbles de 4b)            |
| 46  | Amounts Fees    | 46-1 (Fee Type), 46-2 (Amount)           |

A biblioteca deve suportar parsing posicional desses
sub-elementos quando operando no dialeto 2021.

> **Annex J — Retroporte para versões anteriores:**
> O Annex J recomenda explicitamente que implementações
> das versões 1987 e 1993 que desejem usar os novos
> data elements **adicionem suporte ao tipo Composite**
> (Clause 4.4.3). Portanto, a engine de parsing deve
> suportar Constructed e Composite DEs em **todos os
> dialetos**, não apenas no 2021.

#### Composite Data Elements (Datasets)

Marcados com `X` na coluna "Comp" do Annex C, são
campos que usam **datasets** (conjuntos de sub-campos
com tags numéricos). Os datasets seguem a convenção:

- Tags `XX-01` a `XX-69`: dados de request.
- Tags `XX-71` a `XX-73`: dados de request (alias).
- Tags `XX-02` a `XX-70`: dados de response.
- Tags `XX-72` a `XX-74`: dados de response (alias).

Exemplos de campos com datasets:

| Bit | Nome                   | Datasets             |
| :-- | :--------------------- | :------------------- |
| 34  | E-Commerce Data        | 34-01..05, 34-71..77 |
| 43  | Card Acceptor Name/Loc | 43-01/71             |
| 44  | Additional Response    | 44-71                |
| 49  | Verification Data      | 49-01..02, 49-71..72 |
| 51  | Customer Related Data  | 51-01..03, 51-71..73 |

### 3.7 Referência: Annex B.1 (Símbolos)

As colunas "Format" e "Representation" do Annex C
usam as seguintes convenções:

| Símbolo   | Significado                       |
| :-------- | :-------------------------------- |
| `..`      | Comprimento variável (até máx.)   |
| `LLVAR`   | Prefixo de 2 dígitos              |
| `LLLVAR`  | Prefixo de 3 dígitos              |
| `LLLLVAR` | Prefixo de 4 dígitos (2021)       |
| `X`       | Constructed (sub-elementos fixos) |
| `Comp`    | Composite (datasets)              |
| `n 16`    | Numérico fixo de 16 posições      |
| `ans..99` | Alfanum-especial variável até 99  |

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Especificação dos tipos primitivos ISO
      (a, n, s, an, as, ns, ans, b, z, x+n) definida.
- [ ] Regras de padding e alinhamento por tipo documentadas.
- [ ] Comportamento de encoding (ASCII, BCD, Binary)
      por tipo documentado.
- [ ] Regras para campos de comprimento variável
      (LLVAR, LLLVAR) definidas.

### DoD Local (Definition of Done)

- [ ] Formatação de todos os tipos primitivos
      (a, n, s, an, as, ns, ans, b, z, x+n)
      implementada e validada.
- [ ] Tratamento de valores nulos ou vazios coberto.
- [ ] Validação por tipo implementada (rejeitar caracteres
      inválidos para cada tipo).
- [ ] Suporte a encoding ASCII e BCD para tipo `n`.
- [ ] Suporte a encoding BCD para tipo `z`.
- [ ] Classe `IsoFormatter` documentada com Javadoc.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo
  fluxos de Sucesso, Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência
  atualizados.
- **Persistência:** 100% das Requests e Responses salvas
  no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Especificação Técnica dos Tipos:**

| Tipo | Descrição            | Charset                  | Padding        | Direção   |
| :--- | :------------------- | :----------------------- | :------------- | :-------- |
| a    | Alphabetic           | A-Z, a-z, espaço         | `' '` direita  | Left-pad  |
| n    | Numeric              | 0-9                      | `'0'` esquerda | Right-pad |
| s    | Special              | Especiais                | `' '` direita  | Left-pad  |
| an   | Alphanumeric         | A-Z, a-z, 0-9            | `' '` direita  | Left-pad  |
| as   | Alpha-Special        | A-Z, a-z, especiais      | `' '` direita  | Left-pad  |
| ns   | Numeric-Special      | 0-9, especiais           | `' '` direita  | Left-pad  |
| ans  | Alphanumeric-Special | A-Z, a-z, 0-9, especiais | `' '` direita  | Left-pad  |
| b    | Binary               | Bytes (0x00-0xFF)        | Sem padding    | -         |
| z    | Track 2/3            | 0-9, =, D, ctrl          | `'F'` direita  | Left-pad  |
| x+n  | Signed Numeric       | C/D + 0-9                | `'0'` esquerda | Right-pad |

## 6. Diagramas

```mermaid
flowchart LR
    Input["Valor Raw"] --> Formatter["IsoFormatter"]
    Formatter --> TypeA["Tipo a: Right-pad ' '"]
    Formatter --> TypeN["Tipo n: Left-pad '0'"]
    Formatter --> TypeAN["Tipo an: Right-pad ' '"]
    Formatter --> TypeANS["Tipo ans: Right-pad ' '"]
    Formatter --> TypeB["Tipo b: Passthrough"]
    Formatter --> TypeZ["Tipo z: Right-pad 'F'"]
    Formatter --> TypeXN["Tipo x+n: Sinal + Left-pad '0'"]
    TypeA --> Output["Campo ISO Formatado"]
    TypeN --> Output
    TypeAN --> Output
    TypeANS --> Output
    TypeB --> Output
    TypeZ --> Output
    TypeXN --> Output
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Formatação de campo Alphabetic (a 10)
  DADO o valor "VISA"
  QUANDO formatado para campo ISO tipo a com tamanho 10
  ENTÃO o resultado deve ser "VISA      "
    com 6 espaços à direita

Cenario: Formatação de Valor Monetário (n 12)
  DADO o valor decimal "150.50"
  QUANDO formatado para o campo ISO tipo n com tamanho 12
  ENTÃO o resultado deve ser "000000015050"

Cenario: Formatação de ID de Terminal (ans 8)
  DADO o valor "POS01"
  QUANDO formatado para o campo ISO tipo ans com tamanho 8
  ENTÃO o resultado deve ser "POS01   "
    com 3 espaços no final

Cenario: Formatação de Track 2 (z 37)
  DADO o valor "4111111111111111=2612"
  QUANDO formatado para campo ISO tipo z com tamanho 37
  ENTÃO o resultado deve conter o dado original
    seguido de nibbles 'F' para completar o byte

Cenario: Formatação de Amount com sinal (x+n 16)
  DADO o valor crédito de "1500"
  QUANDO formatado para campo ISO tipo x+n com tamanho 16
  ENTÃO o resultado deve ser "C000000000001500"

Cenario: Formatação de campo Alphanumeric (an 16)
  DADO o valor "POS01A"
  QUANDO formatado para campo ISO tipo an com tamanho 16
  ENTÃO o resultado deve ser "POS01A          "
    com 10 espaços à direita

Cenario: Rejeição de caractere inválido para tipo n
  DADO o valor "12A45"
  QUANDO formatado para campo ISO tipo n com tamanho 10
  ENTÃO deve lançar exceção informando caractere inválido

Cenario: Encoding BCD para campo numérico
  DADO o valor "123"
  QUANDO formatado para campo ISO tipo n com encoding BCD
  ENTÃO o resultado binário deve ser 0x01 0x23

Cenario: Tratamento de valor nulo
  DADO um valor nulo
  QUANDO formatado para qualquer tipo ISO
  ENTÃO deve aplicar padding padrão do tipo
    preenchendo o campo inteiro
```

## 8. Sub-tarefas

- [ ] [Dev] Criar enum `IsoFieldType` com todos os tipos
      primitivos (a, n, s, an, as, ns, ans, b, z, x+n).
- [ ] [Dev] Criar classe `IsoFormatter` com métodos de
      formatação por tipo.
- [ ] [Dev] Implementar validação de charset por tipo.
- [ ] [Dev] Implementar suporte a encoding ASCII e BCD.
- [ ] [Dev] Implementar padding/alinhamento por tipo.
- [ ] [Test] Validar comportamento com strings nulas
      ou vazias.
- [ ] [Test] Validar rejeição de caracteres inválidos
      para cada tipo.
- [ ] [Test] Validar encoding BCD para tipo n e z.
