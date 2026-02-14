# História: Implementação do Packer (Serializador ISO)

**ID:** STORY-005

## 1. Dependências

| Blocked By                      | Blocks    |
| :------------------------------ | :-------- |
| STORY-001, STORY-003, STORY-004 | STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                        |
| :------ | :---------------------------- |
| RULE-01 | Suporte a Múltiplos Formatos  |
| RULE-04 | Tipagem Forte e Validação     |
| RULE-05 | Imutabilidade e Thread-Safety |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero um
componente Packer que receba um mapa de campos e valores e
construa a string/buffer final a ser enviada pelo socket,
para serializar mensagens ISO 8583 de forma correta e
padronizada.

O Packer é o componente que **une todas as camadas anteriores**
(IsoFormatter, DataElementRegistry, IsoBitmap e MTI) em um
fluxo coeso de serialização. Ele recebe dados de negócio em
formato legível e produz bytes prontos para transmissão.

### 3.1 Fluxo de Serialização Passo-a-Passo

O processo de serialização (packing) segue uma sequência
estrita de operações:

```text
1. Validar MTI (via MessageTypeIndicator)
2. Coletar todos os campos fornecidos
3. Gerar bitmap (via IsoBitmap)
4. Serializar MTI (4 bytes ASCII ou 2 bytes BCD)
5. Serializar bitmap (16/32 hex chars ou 8/16 bytes)
6. Para cada bit ativo (em ordem crescente 2..128):
   a. Consultar definição no Registry
   b. Validar valor contra tipo/charset/tamanho
   c. Formatar valor (via IsoFormatter)
   d. Se variável: escrever prefixo de comprimento
   e. Escrever dados do campo
7. Retornar buffer completo
```

### 3.2 Tratamento de Prefixo de Comprimento

Para campos de comprimento variável, o prefixo pode ser
codificado de duas formas:

| Encoding | LLVAR "16"  | LLLVAR "016"     |
| :------- | :---------- | :--------------- |
| ASCII    | `0x31 0x36` | `0x30 0x31 0x36` |
| BCD      | `0x16`      | `0x00 0x16`      |

**Regra:** o prefixo indica o tamanho dos **dados** que
se seguem (não incluindo o próprio prefixo).

### 3.3 Buffer Management

O Packer deve utilizar uma estratégia eficiente de buffer:

| Estratégia              | Uso                               |
| :---------------------- | :-------------------------------- |
| `ByteArrayOutputStream` | Mensagens ASCII simples           |
| `ByteBuffer`            | Mensagens com dados binários      |
| Pre-allocated           | Quando tamanho máximo é conhecido |

**Estimativa de tamanho:** o Packer pode pré-calcular o
tamanho máximo do buffer somando:
`4 (MTI) + 16/32 (bitmap) + Σ maxLength(campo_i)`.

### 3.4 Ordem dos Campos

Os campos são escritos na **ordem crescente do número do
bit** (2, 3, 4, 7, 11, ...). Esta ordem é determinada pelo
bitmap e é obrigatória para que o Unpacker consiga ler a
mensagem corretamente.

### 3.5 Encoding Strategy

O Packer deve suportar diferentes encodings conforme a
configuração do packager/dialeto:

| Componente       | ASCII             | BCD / Binary       |
| :--------------- | :---------------- | :----------------- |
| MTI              | 4 bytes (chars)   | 2 bytes (packed)   |
| Bitmap           | 16/32 hex chars   | 8/16 bytes raw     |
| Campos `n`       | 1 byte por dígito | 2 dígitos por byte |
| Campos `an/ans`  | 1 byte por char   | 1 byte por char    |
| Campos `b`       | N bytes raw       | N bytes raw        |
| Prefixo variável | 1 byte por dígito | Packed BCD         |

### 3.6 Integração com Componentes

```text
Caller
  │
  ├──→ IsoPacker.pack(mti, fields)
  │       │
  │       ├──→ MessageTypeIndicator.validate(mti)
  │       ├──→ IsoBitmap.fromFields(fields.keys())
  │       ├──→ DataElementRegistry.getDefinition(bit)
  │       ├──→ IsoFormatter.format(value, def)
  │       └──→ Buffer.write(...)
  │
  └── byte[] / String resultado
```

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Dicionário de Data Elements (STORY-003) disponível.
- [ ] Camada de tipos/formatação (STORY-001) funcional.
- [ ] Processador de MTI (STORY-004) funcional.
- [ ] Engine de bitmap (STORY-002) funcional.
- [ ] Formato de encoding do packager definido (ASCII/BCD).

### DoD Local (Definition of Done)

- [ ] Packer serializa mensagens com campos FIXED, LLVAR,
      LLLVAR e LLLLVAR corretamente.
- [ ] Ordem dos bits na saída segue a sequência numérica.
- [ ] Testes com mensagens reais 1200 e 1804 aprovados.
- [ ] Suporte a encoding ASCII e BCD para MTI e bitmap.
- [ ] Validação de campos antes do packing implementada.
- [ ] Tratamento de erro com exceções tipadas.
- [ ] Classe `IsoPacker` documentada com Javadoc.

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

### Algoritmo de Montagem

| Passo | Ação                           | Bytes          |
| :---- | :----------------------------- | :------------- |
| 1     | Escrever MTI                   | 4 (ASCII)      |
| 2     | Gerar e escrever Bitmap        | 16 ou 32 (hex) |
| 3     | Para cada bit FIXED: padding   | N (fixo)       |
| 4     | Para cada LLVAR: len + dados   | 2 + L          |
| 5     | Para cada LLLVAR: len + dados  | 3 + L          |
| 6     | Para cada LLLLVAR: len + dados | 4 + L          |

### Exemplo 1 — Transação Financeira (Bitmap Primário)

**Dados de entrada:**

```text
MTI:   "1200"  (Financial Request, ISO 1993)
DE-2:  "4111111111111111"    (PAN, n ..19, LLVAR)
DE-3:  "003000"              (ProcCode, n 6, FIXED)
DE-4:  "000000015050"        (Amount, n 12, FIXED)
DE-7:  "0212073000"          (Transmission DT, n 10, FIXED)
DE-11: "123456"              (STAN, n 6, FIXED)
DE-14: "2612"                (Expiration Date, n 4, FIXED)
DE-22: "051"                 (POS Entry Mode, n 3, FIXED)
DE-25: "00"                  (POS Condition, n 2, FIXED)
DE-37: "000000123456"        (RRN, an 12, FIXED)
DE-41: "TERM0001"            (Terminal ID, ans 8, FIXED)
DE-42: "000000000012345"     (Merchant ID, ans 15, FIXED)
DE-49: "986"                 (Currency Code, n 3, FIXED)
```

**Passo 1 — Derivação do Bitmap:**

```text
Campos presentes: 2, 3, 4, 7, 11, 14, 22, 25, 37, 41, 42, 49
Todos ≤ 64 → somente bitmap primário (Bit 1 = 0)

Bit:  1  2  3  4  5  6  7  8
      0  1  1  1  0  0  1  0  = 0x72
Bit:  9 10 11 12 13 14 15 16
      0  0  1  0  0  1  0  0  = 0x24
Bit: 17 18 19 20 21 22 23 24
      0  0  0  0  0  1  0  0  = 0x04
Bit: 25 26 27 28 29 30 31 32
      1  0  0  0  0  0  0  0  = 0x80
Bit: 33 34 35 36 37 38 39 40
      0  0  0  0  1  0  0  0  = 0x08
Bit: 41 42 43 44 45 46 47 48
      1  1  0  0  0  0  0  0  = 0xC0
Bit: 49 50 51 52 53 54 55 56
      1  0  0  0  0  0  0  0  = 0x80
Bit: 57 58 59 60 61 62 63 64
      0  0  0  0  0  0  0  0  = 0x00

Bitmap Primário: "72240480 08C08000"
                  (sem espaços: "7224048008C08000")
```

**Passo 2 — Serialização campo a campo:**

```text
Offset  Tam  Componente        Valor
------  ---  ----------------  ---------------------------
0       4    MTI               "1200"
4       16   Bitmap Primário   "7224048008C08000"
20      2    DE-2  LL (LLVAR)  "16"
22      16   DE-2  dados       "4111111111111111"
38      6    DE-3  (FIXED)     "003000"
44      12   DE-4  (FIXED)     "000000015050"
56      10   DE-7  (FIXED)     "0212073000"
66      6    DE-11 (FIXED)     "123456"
72      4    DE-14 (FIXED)     "2612"
76      3    DE-22 (FIXED)     "051"
79      2    DE-25 (FIXED)     "00"
81      12   DE-37 (FIXED)     "000000123456"
93      8    DE-41 (FIXED)     "TERM0001"
101     15   DE-42 (FIXED)     "000000000012345"
116     3    DE-49 (FIXED)     "986"
------  ---
Total:  119 bytes
```

**Mensagem final (string contínua):**

```text
12007224048008C0800016411111111111111100300
0000000015050021207300012345626120510000000
0123456TERM0001000000000012345986
```

### Exemplo 2 — Network Mgmt (Dois Bitmaps)

**Dados de entrada:**

```text
MTI:   "1804"  (Network Mgmt Request, ISO 1993, Other)
DE-7:  "0212080000"          (Transmission DT, n 10, FIXED)
DE-11: "000001"              (STAN, n 6, FIXED)
DE-48: "NETWORK TEST DATA"   (AddData, ans ..999, LLLVAR)
DE-70: "301"                 (Network Mgmt Code, n 3, FIXED)
```

**Passo 1 — Derivação do Bitmap:**

```text
Campos presentes: 7, 11, 48, 70
DE-70 é bit 70 → campo > 64 → Bit 1 ATIVO automaticamente

═══ BITMAP PRIMÁRIO (bits 1-64) ═══
Bit:  1  2  3  4  5  6  7  8
      1  0  0  0  0  0  1  0  = 0x82
Bit:  9 10 11 12 13 14 15 16
      0  0  1  0  0  0  0  0  = 0x20
Bit: 17-40: todos 0           = 0x00 0x00 0x00
Bit: 41 42 43 44 45 46 47 48
      0  0  0  0  0  0  0  1  = 0x01
Bit: 49-64: todos 0           = 0x00 0x00

Bitmap Primário: "8220000001000000"

═══ BITMAP SECUNDÁRIO (bits 65-128) ═══
Bit: 65 66 67 68 69 70 71 72
      0  0  0  0  0  1  0  0  = 0x04
Bit: 73-128: todos 0
      = 0x00 0x00 0x00 0x00 0x00 0x00 0x00

Bitmap Secundário: "0400000000000000"
```

**Passo 2 — Serialização campo a campo:**

```text
Offset  Tam  Componente          Valor
------  ---  ------------------  -------------------------
0       4    MTI                 "1804"
4       16   Bitmap Primário     "8220000001000000"
20      16   Bitmap Secundário   "0400000000000000"
36      10   DE-7   (FIXED)     "0212080000"
46      6    DE-11  (FIXED)     "000001"
52      3    DE-48  LLL (LLLVAR) "017"
55      17   DE-48  dados        "NETWORK TEST DATA"
72      3    DE-70  (FIXED)     "301"
------  ---
Total:  75 bytes
```

**Mensagem final (string contínua):**

```text
180482200000010000000400000000000000021208
0000000001017NETWORK TEST DATA301
```

**Visualização estrutural:**

```text
┌────┬────────────────┬────────────────┬──────────┬──────┐
│MTI │Bitmap Primário │Bitmap Secund.  │ DE-7     │DE-11 │
│1804│8220000001000000│0400000000000000│0212080000│000001│
└────┴────────────────┴────────────────┴──────────┴──────┘
┌───┬─────────────────┬───┐
│LLL│ DE-48           │D70│
│017│NETWORK TEST DATA│301│
└───┴─────────────────┴───┘
```

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Caller
    participant Packer as IsoPacker
    participant MTI as MessageTypeIndicator
    participant Bitmap as IsoBitmap
    participant Registry as DataElementRegistry
    participant Formatter as IsoFormatter

    Caller->>Packer: pack(mti, fields)
    Packer->>MTI: validate(mtiString)
    MTI-->>Packer: MessageTypeIndicator
    Packer->>Packer: Escrever MTI (4 bytes)

    Packer->>Bitmap: fromFields(fields.keySet())
    Bitmap-->>Packer: IsoBitmap
    Packer->>Packer: Escrever Bitmap (hex)

    loop Para cada bit ativo (ordem crescente)
        Packer->>Registry: getDefinition(bit)
        Registry-->>Packer: DataElementDef
        Packer->>Packer: Validar valor vs definição
        Packer->>Formatter: format(value, def)
        Formatter-->>Packer: Campo formatado
        alt Campo variável (LLVAR/LLLVAR)
            Packer->>Packer: Escrever prefixo
        end
        Packer->>Packer: Escrever dados do campo
    end

    Packer-->>Caller: byte[] mensagem completa
```

```mermaid
classDiagram
    class IsoPacker {
        -DataElementRegistry registry
        -Encoding packEncoding
        +pack(String mti, Map fields) byte[]
        +pack(MessageTypeIndicator mti, Map fields) byte[]
        -writeMti(Buffer buf, MTI mti) void
        -writeBitmap(Buffer buf, IsoBitmap bmp) void
        -writeField(Buffer buf, int bit, val, def) void
        -writeLengthPrefix(Buffer buf, int len, LT) void
    }
    IsoPacker --> DataElementRegistry
    IsoPacker --> IsoBitmap
    IsoPacker --> IsoFormatter
    IsoPacker --> MessageTypeIndicator
```

### 3.8 Notas para Packing ISO 8583:2021

#### MTI de 3 posições

O Packer deve detectar o dialeto configurado e
serializar o MTI no formato correto:

```text
Versão 1987/1993: 4 bytes (ex: "1200")
Versão 2021:      3 bytes (ex: "200")
```

#### LLLLVAR (prefixo de 4 dígitos)

Na versão 2021, vários campos passaram a LLLLVAR
(comprimento máximo 9999):

| Bit | Nome                     | Formato 2021       |
| :-- | :----------------------- | :----------------- |
| 34  | Electronic Commerce Data | b..9999 LLLLVAR    |
| 43  | Card Acceptor Name/Loc   | ansb..9999 LLLLVAR |
| 44  | Additional Response Data | ansb..9999 LLLLVAR |
| 49  | Verification Data        | ans..9999 LLLLVAR  |
| 50  | Reserved for ISO         | ansb..9999 LLLLVAR |
| 51  | Customer Related Data    | ansb..9999 LLLLVAR |
| 55  | ICC System Related Data  | b..9999 LLLLVAR    |

O prefixo LLLLVAR ocupa 4 bytes ASCII (ex: `"0127"`)
ou 2 bytes BCD (ex: `0x01 0x27`).

#### LLLLVAR em versões anteriores (Annex J)

O Annex J recomenda expandir campos de LLLVAR para
LLLLVAR também nas versões 1987 e 1993:

| Bit | Nome               | Versão | Nota Annex J |
| :-- | :----------------- | :----- | :----------- |
| 55  | ICC/EMV Data       | 1987   | NOTE 1/2     |
| 56  | Customer Rel. Data | 1987   | NOTE 3       |
| 110 | Encryption Data    | 1987   | NOTE 4/5     |
| 111 | Addl. Tx Specific  | 1987   | NOTE 6       |
| 55  | ICC/EMV Data       | 1993   | NOTE 1       |
| 111 | Encryption Data    | 1993   | NOTE 2/3     |
| 112 | Customer Rel. Data | 1993   | NOTE 4       |
| 115 | Addl. Tx Specific  | 1993   | NOTE 5       |

> **Implementação:** ao construir um dialeto 1987 ou
> 1993 com flag `applyAnnexJ`, o Packer deve tratar
> estes campos como LLLLVAR em vez de LLLVAR.

#### Mandatory/Conditional Data Elements (E.4)

Ao empacotar mensagens na versão 2021, o Packer deve
ser capaz de validar a presença de campos obrigatórios
e condicionais conforme o MTI e as tabelas do Annex E.
Códigos relevantes: M (mandatory), ME (mandatory echo),
07, 15, 26, 30, 33 (ver STORY-003, seção 3.8).

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Montagem de Mensagem 1200 Simples
  DADO que eu preenchi MTI="1200", DE-3="000000"
  E DE-4="000000001000"
  QUANDO eu chamar o método pack
  ENTÃO a string resultante deve começar com "1200"
  E seguida do bitmap correspondente
  E os campos devem estar na ordem numérica dos bits

Cenario: Mensagem 1804 Network Management
  DADO que eu preenchi MTI="1804" e DE-70="301"
  QUANDO eu chamar o método pack
  ENTÃO o MTI deve ser "1804"
  E o bitmap deve indicar presença do bit 70
  E o bitmap secundário deve estar presente

Cenario: Mensagem com campo LLVAR
  DADO MTI="1200" e DE-2="4111111111111111"
  QUANDO eu chamar o método pack
  ENTÃO o prefixo do DE-2 deve ser "16"
  E os dados devem ser "4111111111111111"

Cenario: Mensagem com campos LLVAR e LLLVAR juntos
  DADO MTI="1200", DE-2="4111111111111111"
  E DE-48="DADOS ADICIONAIS"
  QUANDO eu chamar o método pack
  ENTÃO o prefixo LLVAR do DE-2 deve ser correto
  E o prefixo LLLVAR do DE-48 deve ser correto
  E ambos devem estar na ordem numérica

Cenario: Mensagem com bitmap secundário
  DADO MTI="1804", DE-7="0212123456" e DE-70="301"
  QUANDO eu chamar o método pack
  ENTÃO o bitmap deve ter 32 caracteres hex
  E o Bit 1 deve estar ativo

Cenario: Packing de campo binário (tipo b)
  DADO MTI="1200" e DE-52 com 8 bytes de PIN
  QUANDO eu chamar o método pack
  ENTÃO o DE-52 deve ser escrito como bytes puros
  E o tamanho deve ser exatamente 8 bytes

Cenario: Encoding BCD para campo numérico
  DADO um Packer com encoding BCD
  E MTI="1200", DE-3="000000"
  QUANDO eu chamar o método pack
  ENTÃO o MTI deve ocupar 2 bytes (BCD packed)
  E o DE-3 deve ocupar 3 bytes (BCD packed)

Cenario: Erro ao tentar pack sem MTI
  DADO campos preenchidos mas sem MTI
  QUANDO eu chamar o método pack
  ENTÃO deve lançar MissingMtiException

Cenario: Erro ao pack com valor inválido
  DADO MTI="1200" e DE-3="ABCDEF" (não numérico)
  QUANDO eu chamar o método pack
  ENTÃO deve lançar InvalidFieldValueException
  E a mensagem deve indicar "Field 3: Expected numeric"

Cenario: Erro ao pack com campo excedendo tamanho
  DADO MTI="1200" e DE-41="123456789" (9 chars, max 8)
  QUANDO eu chamar o método pack
  ENTÃO deve lançar FieldOverflowException
  E a mensagem deve indicar o campo e o limite
```

## 8. Sub-tarefas

- [ ] [Dev] Criar classe `IsoPacker` com construtor recebendo
      `DataElementRegistry` e `Encoding`.
- [ ] [Dev] Implementar método `pack(String mti, Map fields)`
      como entry point principal.
- [ ] [Dev] Implementar escrita de MTI (ASCII e BCD).
- [ ] [Dev] Integrar com `IsoBitmap` para geração automática
      de bitmap a partir dos campos fornecidos.
- [ ] [Dev] Implementar loop de serialização de campos em
      ordem crescente de bit.
- [ ] [Dev] Implementar escrita de prefixo de comprimento
      para LLVAR, LLLVAR e LLLLVAR (ASCII e BCD).
- [ ] [Dev] Implementar validação de valor contra definição
      do campo antes do packing.
- [ ] [Dev] Implementar tratamento de exceções tipadas
      (MissingMtiException, InvalidFieldValueException,
      FieldOverflowException).
- [ ] [Test] Validar serialização de mensagem 1200 completa
      com campos reais.
- [ ] [Test] Validar serialização de mensagem 1804 (Network).
- [ ] [Test] Validar montagem com campos LLVAR e LLLVAR
      simultâneos.
- [ ] [Test] Validar encoding BCD (MTI, bitmap, campos n).
- [ ] [Test] Validar roundtrip pack → unpack com mensagem
      idêntica.
- [ ] [Test] Validar rejeição de campos inválidos (tipo
      errado, tamanho excedido, MTI ausente).
