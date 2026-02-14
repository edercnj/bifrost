# História: Dicionário de Data Elements (Registro dos Bits)

**ID:** STORY-003

## 1. Dependências

| Blocked By | Blocks               |
| :--------- | :------------------- |
| STORY-001  | STORY-005, STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                       |
| :------ | :--------------------------- |
| RULE-02 | Definição Flexível de Campos |
| RULE-04 | Tipagem Forte e Validação    |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero um
registro exaustivo de como cada Bit (2 a 128) deve ser tratado,
servindo como o "mapa" para o Packer e o Unpacker, para que o
sistema saiba automaticamente o formato, comprimento e tipo de
tamanho de cada Data Element.

O Data Element Registry é o **coração configurável** da
biblioteca. Ele define o "dialeto" ISO 8583 utilizado,
permitindo que diferentes adquirentes, bandeiras e processadores
operem com layouts de campos distintos sobre a mesma engine.

### 3.1 Conceito de Data Element

Cada Data Element (DE) na ISO 8583 é identificado pelo seu
número de bit (2 a 128) e possui os seguintes metadados:

| Atributo      | Descrição                                |
| :------------ | :--------------------------------------- |
| `bitNumber`   | Posição no bitmap (2-128)                |
| `name`        | Nome legível do campo (ex: "PAN")        |
| `format`      | Tipo primitivo ISO (a, n, an, ans, b, z) |
| `maxLength`   | Comprimento máximo em caracteres/bytes   |
| `lengthType`  | Tipo de comprimento (FIXED, LLVAR, etc.) |
| `encoding`    | Encoding aplicado (ASCII, BCD, Binary)   |
| `description` | Descrição funcional do campo             |

### 3.2 Tipos de Comprimento (Length Types)

O registry deve suportar todos os tipos de comprimento
previstos na norma:

| Tipo    | Prefixo   | Tamanho Máx. | Exemplo de Uso     |
| :------ | :-------- | :----------- | :----------------- |
| FIXED   | Nenhum    | Definido     | Campo 3 (n 6)      |
| LVAR    | 1 dígito  | 9            | Raro               |
| LLVAR   | 2 dígitos | 99           | Campo 2 (PAN)      |
| LLLVAR  | 3 dígitos | 999          | Campo 48 (AddData) |
| LLLLVAR | 4 dígitos | 9999         | Campo 55 (EMV)     |

O prefixo de comprimento pode ser transmitido em **ASCII**
(1 byte por dígito) ou **BCD** (compactado, 2 dígitos por
byte), conforme a configuração do packager.

### 3.3 Campos Compostos (Sub-elementos)

Alguns Data Elements contêm **sub-campos** (sub-elements)
que possuem sua própria estrutura interna. O registry deve
suportar a definição de **sub-element registries** para
esses campos, permitindo parsing recursivo.

Os principais campos compostos são detalhados na **seção
3.6** abaixo, com a estrutura interna de cada um.

### 3.4 Estratégia de Configuração

O registry suporta diferentes estratégias de carregamento
conforme RULE-02 (Definição Flexível de Campos):

| Estratégia  | Descrição                                  |
| :---------- | :----------------------------------------- |
| Code-first  | Definições criadas via API fluente/builder |
| JSON Config | Arquivo JSON com layout dos campos         |
| XML Config  | Formato compatível com jPOS/GenericPkg     |

Isso permite operar **múltiplos dialetos** simultaneamente:

```text
ISO8583 Base → Visa Dialect (herda e sobrescreve)
             → Mastercard Dialect
             → Cielo Dialect
             → Rede Dialect
```

### 3.5 Tabela Completa de Data Elements (Bits 2-128)

#### Bitmap Primário (Bits 2-64)

| Bit | Nome                                   | Fmt | Compr. | Tipo   |
| :-- | :------------------------------------- | :-- | :----- | :----- |
| 2   | Primary Account Number (PAN)           | n   | 19     | LLVAR  |
| 3   | Processing Code                        | n   | 6      | FIXED  |
| 4   | Amount, Transaction                    | n   | 12     | FIXED  |
| 5   | Amount, Settlement                     | n   | 12     | FIXED  |
| 6   | Amount, Cardholder Billing             | n   | 12     | FIXED  |
| 7   | Transmission Date and Time             | n   | 10     | FIXED  |
| 8   | Amount, Cardholder Billing Fee         | n   | 8      | FIXED  |
| 9   | Conversion Rate, Settlement            | n   | 8      | FIXED  |
| 10  | Conversion Rate, Cardholder Billing    | n   | 8      | FIXED  |
| 11  | System Trace Audit Number (STAN)       | n   | 6      | FIXED  |
| 12  | Local Transaction Time (hhmmss)        | n   | 6      | FIXED  |
| 13  | Local Transaction Date (MMDD)          | n   | 4      | FIXED  |
| 14  | Expiration Date (YYMM)                 | n   | 4      | FIXED  |
| 15  | Settlement Date                        | n   | 4      | FIXED  |
| 16  | Currency Conversion Date               | n   | 4      | FIXED  |
| 17  | Capture Date                           | n   | 4      | FIXED  |
| 18  | Merchant Category Code (MCC)           | n   | 4      | FIXED  |
| 19  | Acquiring Institution Country Code     | n   | 3      | FIXED  |
| 20  | PAN Extended, Country Code             | n   | 3      | FIXED  |
| 21  | Forwarding Institution Country Code    | n   | 3      | FIXED  |
| 22  | Point of Service Entry Mode            | n   | 3      | FIXED  |
| 23  | Card Sequence Number                   | n   | 3      | FIXED  |
| 24  | Network International Identifier (NII) | n   | 3      | FIXED  |
| 25  | Point of Service Condition Code        | n   | 2      | FIXED  |
| 26  | Point of Service Capture Code          | n   | 2      | FIXED  |
| 27  | Authorizing ID Response Length         | n   | 1      | FIXED  |
| 28  | Amount, Transaction Fee                | x+n | 8      | FIXED  |
| 29  | Amount, Settlement Fee                 | x+n | 8      | FIXED  |
| 30  | Amount, Transaction Processing Fee     | x+n | 8      | FIXED  |
| 31  | Amount, Settlement Processing Fee      | x+n | 8      | FIXED  |
| 32  | Acquiring Institution ID Code          | n   | 11     | LLVAR  |
| 33  | Forwarding Institution ID Code         | n   | 11     | LLVAR  |
| 34  | Primary Account Number, Extended       | ns  | 28     | LLVAR  |
| 35  | Track 2 Data                           | z   | 37     | LLVAR  |
| 36  | Track 3 Data                           | n   | 104    | LLLVAR |
| 37  | Retrieval Reference Number (RRN)       | an  | 12     | FIXED  |
| 38  | Authorization Identification Response  | an  | 6      | FIXED  |
| 39  | Response Code                          | an  | 2      | FIXED  |
| 40  | Service Restriction Code               | an  | 3      | FIXED  |
| 41  | Card Acceptor Terminal ID              | ans | 8      | FIXED  |
| 42  | Card Acceptor Identification Code      | ans | 15     | FIXED  |
| 43  | Card Acceptor Name/Location ★          | ans | 40     | FIXED  |
| 44  | Additional Response Data               | an  | 25     | LLVAR  |
| 45  | Track 1 Data                           | an  | 76     | LLVAR  |
| 46  | Additional Data — ISO                  | an  | 999    | LLLVAR |
| 47  | Additional Data — National             | an  | 999    | LLLVAR |
| 48  | Additional Data — Private ★            | ans | 999    | LLLVAR |
| 49  | Currency Code, Transaction             | n   | 3      | FIXED  |
| 50  | Currency Code, Settlement              | n   | 3      | FIXED  |
| 51  | Currency Code, Cardholder Billing      | n   | 3      | FIXED  |
| 52  | Personal ID Number (PIN) Data          | b   | 8      | FIXED  |
| 53  | Security Related Control Information   | n   | 16     | FIXED  |
| 54  | Additional Amounts ★                   | an  | 120    | LLLVAR |
| 55  | ICC/EMV System Related Data ★          | ans | 999    | LLLVAR |
| 56  | Customer Related Data ★ (J.2)          | ans | 999    | LLLVAR |
| 57  | Reserved (National)                    | ans | 999    | LLLVAR |
| 58  | Reserved (National)                    | ans | 999    | LLLVAR |
| 59  | Reserved (National)                    | ans | 999    | LLLVAR |
| 60  | Reserved (Private) ★                   | ans | 60     | LLLVAR |
| 61  | Reserved (Private) ★                   | ans | 999    | LLLVAR |
| 62  | Reserved (Private) ★                   | ans | 999    | LLLVAR |
| 63  | Reserved (Private) ★                   | ans | 999    | LLLVAR |
| 64  | Message Authentication Code (MAC)      | b   | 8      | FIXED  |

> **★** = Campo composto com sub-elementos (ver seção 3.6).

#### Bitmap Secundário (Bits 65-128)

| Bit | Nome                                | Fmt | Compr. | Tipo   |
| :-- | :---------------------------------- | :-- | :----- | :----- |
| 65  | Bitmap, Extended (Terciário)        | b   | 8      | FIXED  |
| 66  | Settlement Code                     | n   | 1      | FIXED  |
| 67  | Extended Payment Code               | n   | 2      | FIXED  |
| 68  | Receiving Institution Country Code  | n   | 3      | FIXED  |
| 69  | Settlement Institution Country Code | n   | 3      | FIXED  |
| 70  | Network Management Information Code | n   | 3      | FIXED  |
| 71  | Message Number                      | n   | 4      | FIXED  |
| 72  | Message Number, Last                | n   | 4      | FIXED  |
| 73  | Date, Action (YYMMDD)               | n   | 6      | FIXED  |
| 74  | Credits, Number                     | n   | 10     | FIXED  |
| 75  | Credits, Reversal Number            | n   | 10     | FIXED  |
| 76  | Debits, Number                      | n   | 10     | FIXED  |
| 77  | Debits, Reversal Number             | n   | 10     | FIXED  |
| 78  | Transfer, Number                    | n   | 10     | FIXED  |
| 79  | Transfer, Reversal Number           | n   | 10     | FIXED  |
| 80  | Inquiries, Number                   | n   | 10     | FIXED  |
| 81  | Authorizations, Number              | n   | 10     | FIXED  |
| 82  | Credits, Processing Fee Amount      | n   | 12     | FIXED  |
| 83  | Credits, Transaction Fee Amount     | n   | 12     | FIXED  |
| 84  | Debits, Processing Fee Amount       | n   | 12     | FIXED  |
| 85  | Debits, Transaction Fee Amount      | n   | 12     | FIXED  |
| 86  | Credits, Amount                     | n   | 16     | FIXED  |
| 87  | Credits, Reversal Amount            | n   | 16     | FIXED  |
| 88  | Debits, Amount                      | n   | 16     | FIXED  |
| 89  | Debits, Reversal Amount             | n   | 16     | FIXED  |
| 90  | Original Data Elements              | n   | 42     | FIXED  |
| 91  | File Update Code                    | an  | 1      | FIXED  |
| 92  | File Security Code                  | an  | 2      | FIXED  |
| 93  | Response Indicator                  | an  | 5      | FIXED  |
| 94  | Service Indicator                   | an  | 7      | FIXED  |
| 95  | Replacement Amounts                 | an  | 42     | FIXED  |
| 96  | Message Security Code               | b   | 8      | FIXED  |
| 97  | Amount, Net Settlement              | x+n | 16     | FIXED  |
| 98  | Payee                               | ans | 25     | FIXED  |
| 99  | Settlement Institution ID Code      | n   | 11     | LLVAR  |
| 100 | Receiving Institution ID Code       | n   | 11     | LLVAR  |
| 101 | File Name                           | ans | 17     | LLVAR  |
| 102 | Account Identification 1            | ans | 28     | LLVAR  |
| 103 | Account Identification 2            | ans | 28     | LLVAR  |
| 104 | Transaction Description             | ans | 100    | LLLVAR |
| 105 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 106 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 107 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 108 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 109 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 110 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 111 | Reserved (ISO)                      | ans | 999    | LLLVAR |
| 112 | Reserved (National)                 | ans | 999    | LLLVAR |
| 113 | Reserved (National)                 | ans | 999    | LLLVAR |
| 114 | Reserved (National)                 | ans | 999    | LLLVAR |
| 115 | Reserved (National)                 | ans | 999    | LLLVAR |
| 116 | Reserved (National)                 | ans | 999    | LLLVAR |
| 117 | Reserved (National)                 | ans | 999    | LLLVAR |
| 118 | Reserved (National)                 | ans | 999    | LLLVAR |
| 119 | Reserved (National)                 | ans | 999    | LLLVAR |
| 120 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 121 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 122 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 123 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 124 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 125 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 126 | Reserved (Private)                  | ans | 999    | LLLVAR |
| 127 | Reserved (Private) ★                | ans | 999    | LLLVAR |
| 128 | Message Authentication Code (MAC)   | b   | 8      | FIXED  |

> **★** = Campo composto com sub-elementos (ver seção 3.6).

### 3.6 Detalhamento de Campos Compostos (Sub-elementos)

Os campos marcados com ★ possuem estrutura interna que
deve ser tratada pelo registry. A seguir, o detalhamento
de cada um.

#### DE-43 — Card Acceptor Name/Location

Campo fixo de 40 posições dividido em sub-campos por
posição (position-based, não TLV):

| Pos   | Sub  | Nome               | Fmt | Compr. |
| :---- | :--- | :----------------- | :-- | :----- |
| 1-25  | 43.1 | Merchant Name      | ans | 25     |
| 26-38 | 43.2 | City               | ans | 13     |
| 39-40 | 43.3 | State/Country Code | ans | 2      |

**Regras:**

- Cada sub-campo é left-justified e padded com espaços.
- O parsing é feito por **posição fixa** (offset-based),
  não por prefixo de comprimento.
- Exemplo:

```text
"LOJA EXEMPLO            SAO PAULO    BR"
 ├── 43.1 (25 chars) ──┤├ 43.2 (13) ┤├┤
                                      43.3
```

#### DE-48 — Additional Data (Private)

Campo de comprimento variável (LLLVAR) com conteúdo
definido pelo adquirente/bandeira. Estrutura interna
tipicamente usa formato **TLV** (Tag-Length-Value) ou
**sub-field positional**.

**Formato TLV (mais comum):**

| Campo  | Descrição          | Tamanho   |
| :----- | :----------------- | :-------- |
| Tag    | Identificador      | 2-3 bytes |
| Length | Comprimento dado   | 2-3 bytes |
| Value  | Dados do sub-campo | Variável  |

**Exemplo de sub-campos (dialeto genérico):**

| Tag | Nome                   | Fmt | Compr. |
| :-- | :--------------------- | :-- | :----- |
| 01  | Installment Data       | n   | 2      |
| 02  | Installment Type       | n   | 2      |
| 03  | Terminal Serial Number | ans | 20     |
| 04  | Product Code           | an  | 6      |
| 05  | Currency Code (alt)    | n   | 3      |

**Regra de parsing:** ler tag + length + value em loop
até consumir todos os bytes do DE-48.

#### DE-54 — Additional Amounts

Campo variável (LLLVAR, max 120) contendo **blocos de
20 caracteres**, cada um representando um valor adicional:

| Pos  | Sub  | Nome          | Fmt | Compr. |
| :--- | :--- | :------------ | :-- | :----- |
| 1-2  | 54.1 | Account Type  | n   | 2      |
| 3-4  | 54.2 | Amount Type   | n   | 2      |
| 5-7  | 54.3 | Currency Code | n   | 3      |
| 8    | 54.4 | Amount Sign   | a   | 1      |
| 9-20 | 54.5 | Amount        | n   | 12     |

**Regras:**

- Podem existir **múltiplos blocos** de 20 chars
  (até 6 blocos em 120 chars).
- O campo total contém `N * 20` caracteres.
- Cada bloco segue a mesma estrutura fixa.
- `Amount Sign`: `C` = crédito, `D` = débito.

**Exemplo (2 blocos):**

```text
"10013560C000000015000020013560D000000002500"
 ├────── Bloco 1 (20) ─────┤├─── Bloco 2 (20) ───┤
```

Parsing do Bloco 1:

```text
Account Type: "10" (Savings)
Amount Type:  "01"
Currency:     "356" (INR)
Sign:         "C" (Crédito)
Amount:       "000000015000" → 150.00
```

#### DE-55 — ICC/EMV System Related Data

Campo variável (LLLVAR) com dados EMV em formato **BER-TLV**
(Basic Encoding Rules — Tag-Length-Value) conforme specs
EMVCo:

| Campo  | Descrição                 | Tamanho   |
| :----- | :------------------------ | :-------- |
| Tag    | EMV Tag ID                | 1-3 bytes |
| Length | Comprimento do dado (BER) | 1-3 bytes |
| Value  | Dados do tag              | Variável  |

**Tags EMV mais comuns:**

| Tag    | Nome                          | Fmt | Compr. |
| :----- | :---------------------------- | :-- | :----- |
| `9F26` | Application Cryptogram        | b   | 8      |
| `9F27` | Cryptogram Information Data   | b   | 1      |
| `9F10` | Issuer Application Data       | b   | 32     |
| `9F37` | Unpredictable Number          | b   | 4      |
| `9F36` | Application Transaction Cntr  | b   | 2      |
| `9F34` | CVM Results                   | b   | 3      |
| `9F33` | Terminal Capabilities         | b   | 3      |
| `9F35` | Terminal Type                 | n   | 1      |
| `95`   | Terminal Verification Results | b   | 5      |
| `9A`   | Transaction Date              | n   | 3      |
| `9C`   | Transaction Type              | n   | 1      |
| `5F2A` | Transaction Currency Code     | n   | 2      |
| `82`   | Application Interchange Prof. | b   | 2      |
| `84`   | Dedicated File Name           | b   | 16     |
| `9F09` | Application Version Number    | b   | 2      |
| `9F03` | Amount, Other (Authorised)    | n   | 6      |
| `9F1A` | Terminal Country Code         | n   | 2      |
| `9F02` | Amount, Authorised            | n   | 6      |

**Regras de parsing BER-TLV:**

- **Tag:** se o byte tem bits 1-5 todos `1` (`0x1F`),
  o tag continua no próximo byte.
- **Length:** se byte `< 0x80`, é o comprimento direto.
  Se `0x81`, o próximo byte é o comprimento. Se `0x82`,
  os próximos 2 bytes são o comprimento.
- Os tags são lidos em **loop** até consumir todos os
  bytes do DE-55.

**Exemplo binário:**

```text
9F2608 AABBCCDDEE112233    → Tag 9F26, Len 8, Val ...
9F2701 80                  → Tag 9F27, Len 1, Val 0x80
9F3303 E0F0C8              → Tag 9F33, Len 3, Val ...
```

#### DE-60, DE-61, DE-62, DE-63 — Reserved Private

Campos variáveis (LLLVAR) reservados para uso privado
por adquirentes e bandeiras. A estrutura interna varia
conforme o dialeto:

| Dialeto    | DE-60 Uso                          |
| :--------- | :--------------------------------- |
| Visa       | Additional POS Information         |
| Mastercard | Advice Reason Code (sub-fields)    |
| Cielo      | Dados do terminal (versão, config) |
| Rede       | Dados adicionais proprietários     |

**Estrutura típica (posicional):**

| Pos  | Sub  | Nome             | Fmt | Compr. |
| :--- | :--- | :--------------- | :-- | :----- |
| 1-2  | 60.1 | Private Use Code | n   | 2      |
| 3-4  | 60.2 | Terminal Type    | n   | 2      |
| 5-60 | 60.3 | Additional Data  | ans | 56     |

**Regra:** a estrutura exata deve ser configurável por
dialeto, pois cada adquirente/bandeira define seu próprio
layout para esses campos.

#### DE-127 — Reserved Private (Extended)

Campo variável (LLLVAR) reservado para uso privado
estendido. Em implementações como Postilion/ACI, o
DE-127 possui até **25 sub-campos** com estrutura
própria:

| Sub    | Nome                    | Fmt | Compr. | Tipo   |
| :----- | :---------------------- | :-- | :----- | :----- |
| 127.1  | Private Use             | ans | 999    | LLLVAR |
| 127.2  | Switch Key              | ans | 32     | LLVAR  |
| 127.3  | Routing Information     | ans | 48     | LLVAR  |
| 127.7  | Transaction Unique ID   | ans | 32     | LLVAR  |
| 127.8  | Token Assurance Data    | ans | 999    | LLLVAR |
| 127.9  | Confirmation Code       | ans | 32     | LLVAR  |
| 127.10 | Original Transaction ID | ans | 32     | LLVAR  |
| 127.22 | Additional POS Data     | ans | 999    | LLLVAR |
| 127.25 | Integrated Circuit Card | ans | 999    | LLLVAR |

**Regra:** DE-127 é tratado como um **campo composto
com bitmap próprio** em algumas implementações,
possuindo um sub-bitmap de 25 bits seguido dos
sub-campos.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Lista completa de Data Elements conforme norma ISO
      disponível.
- [ ] Regras de LVAR/LLVAR/LLLVAR/LLLLVAR documentadas.
- [ ] Estrutura de sub-elementos para campos compostos
      definida (DE-43, DE-48, DE-54, DE-55, DE-60..63,
      DE-127).
- [ ] Regras de parsing BER-TLV para DE-55 documentadas.
- [ ] Estratégia de configuração (code-first vs file-based)
      aprovada.
- [ ] Relação de dialetos a suportar (Visa, MC, etc.)
      priorizada.

### DoD Local (Definition of Done)

- [ ] Registry contendo as 128 definições implementado.
- [ ] Suporte a campos compostos (sub-elementos) funcional.
- [ ] Suporte a parsing posicional (DE-43, DE-54).
- [ ] Suporte a parsing TLV (DE-48).
- [ ] Suporte a parsing BER-TLV (DE-55).
- [ ] Suporte a sub-campos com bitmap próprio (DE-127).
- [ ] Consulta por número do bit retorna metadados corretos.
- [ ] Suporte a LVAR, LLVAR, LLLVAR e LLLLVAR implementado.
- [ ] Validação de conflito de definição implementada.
- [ ] API fluente/builder para criação de dialetos funcional.
- [ ] Classes documentadas com Javadoc.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos
  de Sucesso, Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência
  atualizados.
- **Persistência:** 100% das Requests e Responses salvas no
  banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

### Estrutura de Metadados (DataElementDef)

```java
record DataElementDef(
    int bitNumber,       // 2..128
    String name,         // "PAN", "Amount", etc.
    IsoFieldType format, // N, AN, ANS, B, Z, XN
    int maxLength,       // Comprimento máximo
    LengthType lengthType, // FIXED, LLVAR, LLLVAR...
    Encoding encoding,   // ASCII, BCD, BINARY
    String description,  // Descrição funcional
    SubElementParser subElementParser // null se simples
)
```

### Estratégias de Sub-Element Parsing

```java
sealed interface SubElementParser {
    Map<String, String> parse(byte[] data);
    byte[] pack(Map<String, String> subFields);
}

// Parsing posicional (DE-43, DE-54)
record PositionalParser(
    List<SubFieldDef> subFields
) implements SubElementParser { }

// Parsing TLV simples (DE-48)
record TlvParser(
    Map<String, SubFieldDef> tagDefs
) implements SubElementParser { }

// Parsing BER-TLV EMV (DE-55)
record BerTlvParser(
    Map<String, EmvTagDef> emvTags
) implements SubElementParser { }

// Parsing com sub-bitmap (DE-127)
record BitmappedParser(
    int bitmapSize,
    DataElementRegistry subRegistry
) implements SubElementParser { }
```

### Exemplos de Consulta

| Consulta               | Retorno Esperado               |
| :--------------------- | :----------------------------- |
| `get(3)`               | ProcCode, n, 6, FIXED, ASCII   |
| `get(2)`               | PAN, n, 19, LLVAR, ASCII       |
| `get(43)`              | MerchantName, ans, 40, FIXED   |
| `get(43).subParser()`  | PositionalParser(3 sub-campos) |
| `get(48)`              | AddData, ans, 999, LLLVAR      |
| `get(48).subParser()`  | TlvParser(tags)                |
| `get(55)`              | EMV Data, b, 999, LLLVAR       |
| `get(55).subParser()`  | BerTlvParser(emvTags)          |
| `get(127)`             | Private, ans, 999, LLLVAR      |
| `get(127).subParser()` | BitmappedParser(25, subReg)    |
| `get(200)`             | `null` ou Exception            |

## 6. Diagramas

```mermaid
classDiagram
    class DataElementRegistry {
        -Map~Integer, DataElementDef~ definitions
        +getDefinition(int bitNumber) DataElementDef
        +getAllDefinitions() List~DataElementDef~
        +hasDefinition(int bitNumber) boolean
        +getDialectName() String
    }
    class DataElementDef {
        +int bitNumber
        +String name
        +IsoFieldType format
        +int maxLength
        +LengthType lengthType
        +Encoding encoding
        +String description
        +SubElementParser subParser
        +hasSubElements() boolean
    }
    class LengthType {
        <<enumeration>>
        FIXED
        LVAR
        LLVAR
        LLLVAR
        LLLLVAR
        +int prefixDigits()
        +int maxValue()
    }
    class Encoding {
        <<enumeration>>
        ASCII
        BCD
        EBCDIC
        BINARY
    }
    class SubElementParser {
        <<interface>>
        +parse(byte[] data) Map
        +pack(Map subFields) byte[]
    }
    class PositionalParser {
        +List~SubFieldDef~ subFields
    }
    class TlvParser {
        +Map~String, SubFieldDef~ tagDefs
    }
    class BerTlvParser {
        +Map~String, EmvTagDef~ emvTags
    }
    class BitmappedParser {
        +int bitmapSize
        +DataElementRegistry subRegistry
    }
    class RegistryBuilder {
        +field(int bit, String name) FieldBuilder
        +extend(DataElementRegistry base) RegistryBuilder
        +build() DataElementRegistry
    }
    DataElementRegistry --> DataElementDef
    DataElementDef --> LengthType
    DataElementDef --> Encoding
    DataElementDef --> SubElementParser
    SubElementParser <|.. PositionalParser
    SubElementParser <|.. TlvParser
    SubElementParser <|.. BerTlvParser
    SubElementParser <|.. BitmappedParser
    BitmappedParser --> DataElementRegistry
    RegistryBuilder --> DataElementRegistry
```

```mermaid
flowchart LR
    Base["ISO 8583 Base Registry"]
    Base --> Visa["Visa Dialect"]
    Base --> MC["Mastercard Dialect"]
    Base --> Cielo["Cielo Dialect"]
    Base --> Rede["Rede Dialect"]
    Visa --> VisaPack["Visa Packager"]
    MC --> MCPack["MC Packager"]
    Cielo --> CieloPack["Cielo Packager"]
    Rede --> RedePack["Rede Packager"]
```

```mermaid
flowchart TD
    Field["Campo Composto"] --> Check{"Tipo de Parser?"}
    Check --> Pos["PositionalParser"]
    Check --> Tlv["TlvParser"]
    Check --> Ber["BerTlvParser"]
    Check --> Bmp["BitmappedParser"]
    Pos --> DE43["DE-43: por offset fixo"]
    Pos --> DE54["DE-54: blocos de 20 chars"]
    Tlv --> DE48["DE-48: TLV simples"]
    Ber --> DE55["DE-55: BER-TLV (EMV)"]
    Bmp --> DE127["DE-127: sub-bitmap + campos"]
```

### 3.7 Diferenças ISO 8583:2021 (Annex C)

Campos que mudaram significativamente entre as versões
1987/1993 e 2021. A biblioteca deve suportar ambas as
definições via dialetos configuráveis.

| Bit | Nome (1993)        | Formato 1993 | Formato 2021         |
| :-- | :----------------- | :----------- | :------------------- |
| 3   | Processing Code    | n 6 (fixo)   | an 6 (constructed)   |
| 4   | Amount Transaction | n 12         | n 16 (c/ currency)   |
| 5   | Amount Reconcil.   | n 12         | n 16 (c/ currency)   |
| 6   | Amount Billing     | n 12         | n 16 (c/ currency)   |
| 11  | STAN               | n 6          | n 12                 |
| 12  | Date/Time Local    | n 12         | n 14 (CCYYMM...)     |
| 18  | Merchant Cat. Code | n 4 (fixo)   | ansb..140 (LLLVAR)   |
| 22  | POS Entry Mode     | n 3          | b 16 (constructed)   |
| 25  | POS Condition Code | n 2          | n 4 (Message Rsn)    |
| 37  | Retrieval Ref. Nr. | an 12        | anp 12               |
| 38  | Approval Code      | an 6         | anp 6                |
| 39  | Response Code      | an 2         | n 4 (Action Code)    |
| 41  | Terminal ID        | ans 8        | ans 16               |
| 42  | Merchant ID        | ans 15       | ans..35 (LLVAR)      |
| 43  | Name/Location      | ans 40       | ansb..9999 (LLLLVAR) |
| 55  | ICC Data           | b..255       | b..9999 (LLLLVAR)    |

> **Nota:** o bit 18 na versão 2021 tornou-se
> "Message Error Indicator" (construído com
> sub-elementos 18-1 a 18-6). O MCC migrou para
> o bit 26.

#### DE-43 na versão 2021 (Datasets)

Na versão 2021, o bit 43 utiliza datasets com
sub-campos via tags numéricos (43-01/71):

| Sub-campo                  | Formato         |
| :------------------------- | :-------------- |
| Card Acceptor Name         | ans..50 LLVAR   |
| Card Acceptor City         | ans..50 LLVAR   |
| Card Acceptor Country Code | a 3             |
| Card Acceptor Street Addr  | ans..99 LLVAR   |
| Card Acceptor Postal Code  | ans 10          |
| Card Acceptor Phone        | ans 16          |
| Card Acceptor E-mail       | ans..99 LLVAR   |
| Card Acceptor URL          | ans..255 LLLVAR |

### 3.8 Códigos Relevantes (Annex D)

Resumo dos code listings do Annex D mais relevantes
para a engine de parsing e validação.

#### Action Codes (bit 39, 4 dígitos — versão 2021)

| Range     | Significado                      |
| :-------- | :------------------------------- |
| 0000-0999 | Aprovado                         |
| 1000-1999 | Negado (sem captura de cartão)   |
| 2000-2999 | Negado (com captura de cartão)   |
| 3000-3999 | Resultado de File Action         |
| 4000-4999 | Resultado de Reversal/Chargeback |
| 5000-5999 | Resultado de Reconciliação       |
| 6000-6999 | Resultado Administrativo         |
| 7000-7999 | Resultado de Fee Collection      |
| 8000-8999 | Resultado de Network Management  |
| 9000-9999 | Erros e ações de resposta        |

Códigos de aprovação mais comuns:

| Código | Descrição                   |
| :----- | :-------------------------- |
| 0000   | Approved or completed       |
| 0001   | Honour with identification  |
| 0002   | Approved for partial amount |
| 0085   | No reason to decline        |

Códigos de negação mais comuns:

| Código | Descrição                  |
| :----- | :------------------------- |
| 1000   | Do not honour              |
| 1001   | Expired card               |
| 1002   | Suspected fraud            |
| 1011   | Invalid card number        |
| 1016   | Not sufficient funds       |
| 1017   | Incorrect PIN              |
| 1029   | Suspected counterfeit card |

#### Account Type Codes (bits 3, 54)

| Range | Tipo de conta        |
| :---- | :------------------- |
| 00    | Default (não espec.) |
| 10-1Z | Savings Account      |
| 20-2Z | Cheque Account       |
| 30-3Z | Credit Facility      |
| 40-4Z | Universal Account    |
| 50-5Z | Investment Account   |
| 60-6Z | Electronic Purse     |
| 70-7Z | Benefit Account      |

> **Nota:** na versão 2021, os códigos usam o range
> alfanumérico estendido (0-9, A-Z), permitindo
> sub-tipos como `1A-1Z` para reservas ISO.

#### Condition Codes (Annex E, Tabela E.1)

Códigos usados nas tabelas de mandatory/conditional
data elements para cada message class:

| Código | Condição                          |
| :----- | :-------------------------------- |
| M      | Mandatory (obrigatório)           |
| ME     | Mandatory echo (ecoar inalterado) |
| 07     | Mandatory se PAN ISO 7812         |
| 08     | Mandatory em replacement/reversal |
| 15     | Mandatory if available            |
| 16     | Echo if present em resposta       |
| 26     | Mandatory exceto inquiry (3xxx)   |
| 30     | Mandatory em tempo real           |
| 33     | Mandatory em toda vida do ciclo   |

### 3.9 Response Codes 1987 — Tabela J.3

O Annex J (Tabela J.3) recomenda substituir
completamente a tabela de response codes da versão 1987. Os códigos são **alfanuméricos de 2 posições**
(`an 2`), diferente dos Action Codes 2021 (`n 4`).

#### Códigos de aprovação

| Código | Descrição                   | Ação    |
| :----- | :-------------------------- | :------ |
| 00     | Approved or completed       | Approve |
| 01     | Refer to card issuer        | Decline |
| 08     | Honour with identification  | Approve |
| 0A     | No reason to decline        | —       |
| 10     | Approved for partial amount | Approve |
| 11     | Approved (VIP)              | Approve |
| 16     | Approved, update track 3    | Approve |

#### Códigos de negação

| Código | Descrição                      | Ação    |
| :----- | :----------------------------- | :------ |
| 05     | Do not honour                  | Decline |
| 12     | Invalid transaction            | Decline |
| 13     | Invalid amount                 | Decline |
| 14     | Invalid card/cardholder number | Decline |
| 19     | Re-enter transaction           | Decline |
| 1A     | Consumer auth required         | Decline |
| 1B     | Cashback not allowed           | Decline |
| 33     | Expired card                   | Pick-up |
| 34     | Suspected fraud                | Pick-up |
| 41     | Lost card, pick-up             | Pick-up |
| 43     | Stolen card, pick-up           | Pick-up |
| 51     | Not sufficient funds           | Decline |
| 54     | Expired card                   | Decline |
| 55     | Incorrect PIN                  | Decline |
| 57     | Tx not permitted to cardholder | Decline |
| 5A     | Suspected counterfeit card     | —       |
| 5B     | AML requirements not met       | —       |

#### Códigos de segurança (6P-6Z)

| Código | Descrição                 |
| :----- | :------------------------ |
| 6P     | Verification data failed  |
| 6Q     | No comm keys available    |
| 6R     | MAC key sync error        |
| 6S     | MAC incorrect             |
| 6V     | Encryption key sync error |
| 6Z     | Invalid PIN block         |

#### Códigos de reconciliação (8A-8I)

| Código | Descrição                          |
| :----- | :--------------------------------- |
| 8A     | Reconciled, in balance             |
| 8B     | Amount not reconciled              |
| 8D     | Not reconciled, totals provided    |
| 8G     | Advice ack, no financial liability |
| 8H     | Advice ack, financial liability    |

> **Nota:** os códigos J.3 usam range alfanumérico
> (`0A-9F`) além dos numéricos tradicionais. A engine
> de validação do bit 39 deve aceitar `an 2` quando
> operando no dialeto 1987 atualizado.

### 3.10 Bit Re-assignments (Annex J)

O Annex J recomenda re-atribuir bits que eram
"Reserved for ISO use" nas versões anteriores.

#### Re-assignments na versão 1987 (Tabela J.2)

| Bit | Antes (1987) | Recomendado            | Ref.   |
| :-- | :----------- | :--------------------- | :----- |
| 55  | (addendum)   | ICC/EMV Data, LLLLVAR  | C.3.23 |
| 56  | Reserved     | Customer Related Data  | C.3.21 |
| 110 | Reserved     | Encryption Data        | C.3.20 |
| 111 | Reserved     | Addl. Tx Specific Data | C.3.31 |

- Bit 56 inclui 4 datasets:
  - DS 01/71: Account Data (C.3.21.1)
  - DS 02/72: Contact Information (C.3.21.2)
  - DS 03/73: Customer Identification (C.3.21.3)
  - DS 04/74: Wallet Data (C.3.21.4)

- Bit 110 substitui bits 52, 53 e 96 para suportar
  novas tecnologias de criptografia (ISO 13492).

#### Re-assignments na versão 1993 (Tabela J.1)

| Bit | Antes (1993)       | Recomendado            | Ref.   |
| :-- | :----------------- | :--------------------- | :----- |
| 55  | ICC Data           | expandir para LLLLVAR  | C.3.23 |
| 59  | (não alocado)      | Transport Data         | —      |
| 111 | Encryption Data    | expandir para LLLLVAR  | C.3.20 |
| 112 | Customer Rel. Data | expandir para LLLLVAR  | C.3.21 |
| 115 | Reserved           | Addl. Tx Specific Data | C.3.31 |

> **Recomendação:** ao construir dialetos 1987 ou 1993,
> a biblioteca deve oferecer um flag `applyAnnexJ` que
> aplica automaticamente essas re-atribuições e
> expansões LLLLVAR.

### 3.11 POS Code Updates (Annex J)

O Annex J recomenda atualizações nos code assignments
para POS entry mode e POS data code.

#### POS Entry Mode (bit 22, versão 1987)

| Código | Antes          | Recomendado           |
| :----- | :------------- | :-------------------- |
| 03     | Bar code       | Optical code (QR)     |
| 10     | (novo)         | Account data on file  |
| 06-09  | Reserved (ISO) | Reserved (novo range) |
| 11-60  | (inalterado)   | Reserved (novo range) |

#### POS Data Code (bit 22, versão 1993)

**Posição 1 — Card data input capability:**

| Código | Antes        | Recomendado          |
| :----- | :----------- | :------------------- |
| 3      | Bar code     | Optical code (QR)    |
| A      | (novo)       | Account data on file |
| B-I    | (inalterado) | Reserved for ISO     |

**Posição 7 — Card data input mode:**

| Código | Antes        | Recomendado          |
| :----- | :----------- | :------------------- |
| 3      | Bar code     | Optical code (QR)    |
| A      | (novo)       | Account data on file |
| B-I    | (inalterado) | Reserved for ISO     |

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Recuperação de metadados de campo fixo
  DADO o Bit 3
  QUANDO consultado no dicionário
  ENTÃO deve retornar Tipo "N", Tamanho 6 e Tipo FIXED
  E encoding deve ser ASCII

Cenario: Recuperação de campo variável LLVAR
  DADO o Bit 2
  QUANDO consultado no dicionário
  ENTÃO deve retornar Tipo "N", Tamanho Máximo 19
  E Tipo de Tamanho deve ser LLVAR
  E prefixDigits() deve retornar 2

Cenario: Recuperação de campo variável LLLVAR
  DADO o Bit 48
  QUANDO consultado no dicionário
  ENTÃO deve retornar Tipo "ANS", Tamanho Máximo 999
  E Tipo de Tamanho deve ser LLLVAR

Cenario: Recuperação de campo do bitmap secundário
  DADO o Bit 90
  QUANDO consultado no dicionário
  ENTÃO deve retornar nome "Original Data Elements"
  E Tipo "N", Tamanho 42, Tipo FIXED

Cenario: Recuperação de campo reservado (Private)
  DADO o Bit 120
  QUANDO consultado no dicionário
  ENTÃO deve retornar nome "Reserved (Private)"
  E Tipo "ANS", Tamanho 999, Tipo LLLVAR

Cenario: Campo 43 composto com sub-elementos posicionais
  DADO o Bit 43 configurado com sub-elementos
  QUANDO consultado no dicionário
  ENTÃO hasSubElements() deve retornar true
  E subParser() deve ser PositionalParser
  E deve conter 3 sub-campos (Name, City, State)

Cenario: Parsing posicional do DE-43
  DADO o valor "LOJA EXEMPLO            SAO PAULO    BR"
  QUANDO parsear com PositionalParser do DE-43
  ENTÃO sub-campo 43.1 deve ser "LOJA EXEMPLO"
  E sub-campo 43.2 deve ser "SAO PAULO"
  E sub-campo 43.3 deve ser "BR"

Cenario: Campo 54 com múltiplos blocos de 20 chars
  DADO o valor com 2 blocos de Additional Amounts
  QUANDO parsear com PositionalParser do DE-54
  ENTÃO deve retornar 2 blocos
  E cada bloco deve ter Account Type, Amount Type,
    Currency, Sign e Amount

Cenario: Campo 55 composto com BER-TLV (EMV)
  DADO o Bit 55 com dados EMV binários
  QUANDO parsear com BerTlvParser
  ENTÃO deve extrair tags 9F26, 9F27, 9F33
  E cada tag deve ter o comprimento correto

Cenario: Parsing BER-TLV com tag multi-byte
  DADO dados EMV contendo tag 9F26 (2 bytes)
  QUANDO o BerTlvParser processar
  ENTÃO deve identificar o tag como "9F26"
  E extrair 8 bytes de Application Cryptogram

Cenario: Parsing BER-TLV com length multi-byte
  DADO dados EMV com length byte 0x81 seguido de
    0x20 (32 bytes)
  QUANDO o BerTlvParser processar
  ENTÃO deve interpretar o comprimento como 32
  E ler 32 bytes de dados

Cenario: Campo 127 com sub-bitmap (BitmappedParser)
  DADO o Bit 127 com sub-bitmap de 25 bits
  QUANDO parsear com BitmappedParser
  ENTÃO deve ler o sub-bitmap primeiro
  E depois parsear os sub-campos ativos conforme
    o sub-registry

Cenario: Consulta de campo inexistente
  DADO o Bit 200
  QUANDO consultado no dicionário
  ENTÃO deve retornar null ou lançar
    FieldNotDefinedException

Cenario: Construção de dialeto via Builder
  DADO um RegistryBuilder com base ISO 8583
  QUANDO eu sobrescrever o campo 48 para LLLLVAR
  E construir o dialeto
  ENTÃO o dialeto deve ter o campo 48 como LLLLVAR
  E os demais campos devem permanecer inalterados

Cenario: Validação de conflito de definição
  DADO um RegistryBuilder
  QUANDO eu tentar definir o mesmo bit duas vezes
  ENTÃO deve lançar DuplicateFieldException
  E a mensagem deve informar o bit conflitante

Cenario: Herança de dialeto
  DADO um dialeto base com 128 campos
  E um dialeto Visa que sobrescreve o campo 60
  QUANDO consultar o campo 60 no dialeto Visa
  ENTÃO deve retornar a definição sobrescrita
  E consultar o campo 3 deve retornar a definição base
```

## 8. Sub-tarefas

- [ ] [Dev] Criar record/classe `DataElementDef` com todos os
      atributos (bit, name, format, maxLength, lengthType,
      encoding, description, subElementParser).
- [ ] [Dev] Criar enum `LengthType` com FIXED, LVAR, LLVAR,
      LLLVAR e LLLLVAR, incluindo `prefixDigits()` e
      `maxValue()`.
- [ ] [Dev] Criar enum `Encoding` com ASCII, BCD, EBCDIC e
      BINARY.
- [ ] [Dev] Criar interface `SubElementParser` com métodos
      `parse(byte[])` e `pack(Map)`.
- [ ] [Dev] Implementar `PositionalParser` para campos
      posicionais (DE-43, DE-54).
- [ ] [Dev] Implementar `TlvParser` para campos com formato
      TLV simples (DE-48).
- [ ] [Dev] Implementar `BerTlvParser` para campos EMV com
      formato BER-TLV (DE-55), com suporte a tags e lengths
      multi-byte.
- [ ] [Dev] Implementar `BitmappedParser` para campos com
      sub-bitmap próprio (DE-127).
- [ ] [Dev] Criar classe `DataElementRegistry` com mapa
      interno e métodos de consulta.
- [ ] [Dev] Criar `RegistryBuilder` com API fluente para
      construção de dialetos e herança.
- [ ] [Dev] Criar registry padrão ISO 8583 com os 128
      Data Elements base, incluindo configuração de
      sub-parsers para campos compostos.
- [ ] [Test] Validar consulta de todos os 128 campos do
      registry padrão (primário e secundário).
- [ ] [Test] Validar parsing posicional do DE-43
      (Merchant Name/Location).
- [ ] [Test] Validar parsing posicional do DE-54
      (Additional Amounts, múltiplos blocos).
- [ ] [Test] Validar parsing TLV do DE-48.
- [ ] [Test] Validar parsing BER-TLV do DE-55 com tags e
      lengths multi-byte.
- [ ] [Test] Validar parsing com sub-bitmap do DE-127.
- [ ] [Test] Validar construção de dialeto customizado
      via builder.
- [ ] [Test] Validar herança de dialeto (override de campo
      específico).
- [ ] [Test] Validar rejeição de campo inexistente e
      duplicado.
