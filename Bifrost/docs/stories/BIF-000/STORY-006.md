# História: Implementação do Unpacker (Deserializador/Parser ISO)

**ID:** STORY-006

## 1. Dependências

| Blocked By                      | Blocks |
| :------------------------------ | :----- |
| STORY-001, STORY-003, STORY-005 | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                       |
| :------ | :--------------------------- |
| RULE-01 | Suporte a Múltiplos Formatos |
| RULE-04 | Tipagem Forte e Validação    |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero um
componente Unpacker que leia uma string bruta e, utilizando um
"cursor" (índice de leitura), fatie a mensagem baseando-se no
dicionário de campos, para deserializar mensagens ISO 8583
recebidas pelo socket.

O Unpacker é o **inverso do Packer**: recebe bytes brutos e
produz uma estrutura de dados legível. É o componente mais
crítico em termos de **robustez**, pois lida diretamente com
dados externos potencialmente corrompidos ou malformados.

### 3.1 Fluxo de Deserialização Passo-a-Passo

O processo de deserialização (unpacking) segue uma sequência
estrita de operações, guiada pelo `IsoCursor`:

```text
1. Inicializar IsoCursor na posição 0
2. Ler MTI (4 bytes ASCII ou 2 bytes BCD)
3. Validar MTI (via MessageTypeIndicator)
4. Ler Bitmap Primário (16 hex chars ou 8 bytes)
5. Decodificar bits ativos do bitmap primário
6. Se Bit 1 ativo:
   a. Ler Bitmap Secundário (16 hex chars ou 8 bytes)
   b. Decodificar bits ativos 65-128
7. Para cada bit ativo (em ordem crescente 2..128):
   a. Consultar definição no Registry
   b. Se FIXED: ler N bytes
   c. Se LLVAR: ler 2 bytes (prefixo) → ler L bytes
   d. Se LLLVAR: ler 3 bytes (prefixo) → ler L bytes
   e. Se LLLLVAR: ler 4 bytes (prefixo) → ler L bytes
   f. Deformatar valor (remover padding)
   g. Armazenar no Map de resultado
8. Verificar se cursor consumiu toda a mensagem
9. Retornar Map<Integer, String> com campos
```

### 3.2 Conceito e Implementação do IsoCursor

O `IsoCursor` é uma abstração de **ponteiro de leitura**
que encapsula a posição atual no buffer da mensagem e
oferece operações seguras de leitura:

| Método                   | Descrição                         |
| :----------------------- | :-------------------------------- |
| `read(int n)`            | Lê N bytes e avança o cursor      |
| `peek(int n)`            | Lê N bytes sem avançar o cursor   |
| `position()`             | Retorna posição atual             |
| `remaining()`            | Bytes restantes no buffer         |
| `hasRemaining(int n)`    | Verifica se há pelo menos N bytes |
| `ensureRemaining(int n)` | Lança exceção se faltar bytes     |

**Invariante:** a cada operação de `read()`, o cursor
avança exatamente N posições. Qualquer tentativa de ler
além do buffer resulta em exceção imediata.

### 3.3 Tratamento de Erros

O Unpacker deve tratar múltiplos cenários de erro com
exceções tipadas e mensagens descritivas:

| Exceção                           | Causa                        |
| :-------------------------------- | :--------------------------- |
| `UnexpectedEndOfMessageException` | Buffer truncado durante read |
| `InvalidMTIException`             | MTI não numérico ou inválido |
| `InvalidBitmapException`          | Hex inválido no bitmap       |
| `InvalidFieldValueException`      | Charset inválido para o tipo |
| `InvalidLengthPrefixException`    | Prefixo > maxLength definido |
| `UnknownFieldException`           | Bit ativo sem definição no   |
|                                   | registry                     |

Cada exceção deve conter:

- **Posição do cursor** no momento do erro.
- **Bit/campo** que estava sendo processado.
- **Dados brutos** lidos até o momento do erro.
- **Contexto legível** para diagnóstico.

### 3.4 Validação de Charset Durante Parsing

Após ler os bytes de um campo, o Unpacker deve **validar**
se o conteúdo respeita o charset definido no Registry:

| Tipo  | Validação                       |
| :---- | :------------------------------ |
| `n`   | Apenas dígitos 0-9              |
| `a`   | Apenas letras A-Z, a-z e espaço |
| `an`  | Letras e dígitos apenas         |
| `ans` | Letras, dígitos e especiais     |
| `b`   | Sem validação (bytes brutos)    |
| `z`   | Dígitos 0-9, separadores =, D   |

A validação pode ser configurada como **strict** (lança
exceção) ou **lenient** (registra warning e continua).

### 3.5 Tratamento de Mensagens com Encoding Misto

Em cenários reais, é possível que diferentes partes da
mensagem usem encodings distintos:

- **MTI:** ASCII ou BCD.
- **Bitmap:** ASCII Hex ou Binary Raw.
- **Campos numéricos:** ASCII ou BCD (packed).
- **Campos textuais:** ASCII ou EBCDIC.
- **Campos binários:** sempre bytes puros.

O Unpacker deve respeitar a configuração de encoding
definida no packager/dialeto associado ao Registry.

### 3.6 Remoção de Padding (Deformatação)

Após extrair os bytes brutos de um campo, o Unpacker deve
**remover o padding** para retornar o valor "limpo":

| Tipo  | Padding a remover     | Direção  |
| :---- | :-------------------- | :------- |
| `a`   | Espaços `' '`         | Direita  |
| `n`   | Zeros `'0'`           | Esquerda |
| `an`  | Espaços `' '`         | Direita  |
| `ans` | Espaços `' '`         | Direita  |
| `b`   | Sem remoção           | -        |
| `z`   | Nibbles `'F'`         | Direita  |
| `x+n` | Zeros `'0'` (dígitos) | Esquerda |

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Dicionário de Data Elements (STORY-003) disponível.
- [ ] Camada de tipos/formatação (STORY-001) funcional.
- [ ] Packer (STORY-005) implementado como referência.
- [ ] Engine de bitmap (STORY-002) funcional.
- [ ] Formato de encoding do packager definido (ASCII/BCD).

### DoD Local (Definition of Done)

- [ ] Unpacker deserializa mensagens com campos FIXED, LLVAR,
      LLLVAR e LLLLVAR corretamente.
- [ ] Tratamento de erro para "Unexpected End of Message"
      implementado.
- [ ] IsoCursor gerencia ponteiro de leitura sem falhas.
- [ ] Validação de charset durante parsing implementada
      (modo strict e lenient).
- [ ] Remoção de padding (deformatação) implementada.
- [ ] Suporte a encoding ASCII e BCD.
- [ ] Classe `IsoUnpacker` e `IsoCursor` documentadas com
      Javadoc.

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

### Algoritmo de Parsing

| Passo | Ação                         | Cursor        |
| :---- | :--------------------------- | :------------ |
| 1     | Ler MTI                      | 0 → 4         |
| 2     | Ler Bitmap Primário          | 4 → 20        |
| 3     | Se Bit 1 = '1': Bitmap Sec.  | 20 → 36       |
| 4     | Para cada FIXED(N): Ler N    | pos → pos+N   |
| 5     | Para cada LLVAR: Ler 2 + L   | pos → pos+2+L |
| 6     | Para cada LLLVAR: Ler 3 + L  | pos → pos+3+L |
| 7     | Para cada LLLLVAR: Ler 4 + L | pos → pos+4+L |

### Exemplo 1 — Parse de Transação Financeira (1200)

**Mensagem bruta recebida (119 bytes):**

```text
12007224048008C08000164111111111111111003000
000000015050021207300012345626120510000000012
3456TERM0001000000000012345986
```

**Processamento passo-a-passo com IsoCursor:**

```text
═══ ETAPA 1: Ler MTI ═══
Cursor [0..3]:  "1200"
  → MTI = 1200 (Financial Request, ISO 1993)

═══ ETAPA 2: Ler Bitmap Primário ═══
Cursor [4..19]: "7224048008C08000"

  Conversão Hex → Binário:
    7    2    2    4    0    4    8    0
   0111 0010 0010 0100 0000 0100 1000 0000

    0    8    C    0    8    0    0    0
   0000 1000 1100 0000 1000 0000 0000 0000

  Bit 1 = 0 → SEM bitmap secundário
  Bits ativos: 2, 3, 4, 7, 11, 14, 22, 25,
               37, 41, 42, 49

═══ ETAPA 3: Ler campos (ordem crescente) ═══

Bit 2 — PAN (n ..19, LLVAR)
  Cursor [20..21]: "16"     → prefixo: len = 16
  Cursor [22..37]: "4111111111111111"
  → DE-2 = "4111111111111111"

Bit 3 — Processing Code (n 6, FIXED)
  Cursor [38..43]: "003000"
  → DE-3 = "003000"

Bit 4 — Amount, Transaction (n 12, FIXED)
  Cursor [44..55]: "000000015050"
  → DE-4 = "000000015050"

Bit 7 — Transmission Date and Time (n 10, FIXED)
  Cursor [56..65]: "0212073000"
  → DE-7 = "0212073000"

Bit 11 — STAN (n 6, FIXED)
  Cursor [66..71]: "123456"
  → DE-11 = "123456"

Bit 14 — Expiration Date (n 4, FIXED)
  Cursor [72..75]: "2612"
  → DE-14 = "2612"

Bit 22 — POS Entry Mode (n 3, FIXED)
  Cursor [76..78]: "051"
  → DE-22 = "051"

Bit 25 — POS Condition Code (n 2, FIXED)
  Cursor [79..80]: "00"
  → DE-25 = "00"

Bit 37 — RRN (an 12, FIXED)
  Cursor [81..92]: "000000123456"
  → DE-37 = "000000123456"

Bit 41 — Terminal ID (ans 8, FIXED)
  Cursor [93..100]: "TERM0001"
  → DE-41 = "TERM0001"

Bit 42 — Merchant ID (ans 15, FIXED)
  Cursor [101..115]: "000000000012345"
  → DE-42 = "000000000012345"

Bit 49 — Currency Code (n 3, FIXED)
  Cursor [116..118]: "986"
  → DE-49 = "986"

═══ ETAPA 4: Verificação ═══
  Cursor final: 119 = buffer length ✓
  remaining() = 0 → mensagem completa ✓
```

**Resultado (Map):**

```text
{
  MTI:  "1200",
  2:    "4111111111111111",
  3:    "003000",
  4:    "000000015050",
  7:    "0212073000",
  11:   "123456",
  14:   "2612",
  22:   "051",
  25:   "00",
  37:   "000000123456",
  41:   "TERM0001",
  42:   "000000000012345",
  49:   "986"
}
```

### Exemplo 2 — Parse de Network Mgmt (Dois Bitmaps)

**Mensagem bruta recebida (75 bytes):**

```text
1804822000000100000004000000000000000212080
000000001017NETWORK TEST DATA301
```

**Processamento passo-a-passo com IsoCursor:**

```text
═══ ETAPA 1: Ler MTI ═══
Cursor [0..3]:  "1804"
  → MTI = 1804 (Network Mgmt, ISO 1993, Other)

═══ ETAPA 2: Ler Bitmap Primário ═══
Cursor [4..19]: "8220000001000000"

  Conversão Hex → Binário:
    8    2    2    0    0    0    0    0
   1000 0010 0010 0000 0000 0000 0000 0000

    0    1    0    0    0    0    0    0
   0000 0001 0000 0000 0000 0000 0000 0000

  Bit 1 = 1 → BITMAP SECUNDÁRIO PRESENTE!
  Bits ativos primário: 1, 7, 11, 48

═══ ETAPA 3: Ler Bitmap Secundário ═══
Cursor [20..35]: "0400000000000000"

  Conversão Hex → Binário:
    0    4    0    0    ...
   0000 0100 0000 0000 ...

  Bits ativos secundário: 70

  Lista completa de bits: 7, 11, 48, 70
  (Bit 1 é controle, não é campo de negócio)

═══ ETAPA 4: Ler campos (ordem crescente) ═══

Bit 7 — Transmission Date and Time (n 10, FIXED)
  Cursor [36..45]: "0212080000"
  → DE-7 = "0212080000"

Bit 11 — STAN (n 6, FIXED)
  Cursor [46..51]: "000001"
  → DE-11 = "000001"

Bit 48 — Additional Data (ans ..999, LLLVAR)
  Cursor [52..54]: "017"   → prefixo: len = 17
  Cursor [55..71]: "NETWORK TEST DATA"
  → DE-48 = "NETWORK TEST DATA"

Bit 70 — Network Management Info Code (n 3, FIXED)
  Cursor [72..74]: "301"
  → DE-70 = "301"

═══ ETAPA 5: Verificação ═══
  Cursor final: 75 = buffer length ✓
  remaining() = 0 → mensagem completa ✓
```

**Resultado (Map):**

```text
{
  MTI:  "1804",
  7:    "0212080000",
  11:   "000001",
  48:   "NETWORK TEST DATA",
  70:   "301"
}
```

**Visualização do parsing (cursor x buffer):**

```text
Pos: 0    4                   20
     ├────┼───────────────────┼──────────────────┤
     │MTI │ Bitmap Primário   │ Bitmap Secund.   │
     │1804│8220000001000000   │0400000000000000   │
     ├────┼───────────────────┼──────────────────┤

Pos: 36         46      52  55                72 75
     ├──────────┼───────┼───┼─────────────────┼──┤
     │ DE-7     │ DE-11 │LLL│ DE-48           │70│
     │0212080000│000001 │017│NETWORK TEST DATA│301
     ├──────────┼───────┼───┼─────────────────┼──┤
```

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Caller
    participant Unpacker as IsoUnpacker
    participant Cursor as IsoCursor
    participant Registry as DataElementRegistry
    participant Formatter as IsoFormatter

    Caller->>Unpacker: unpack(rawMessage)
    Unpacker->>Cursor: new IsoCursor(rawMessage)

    Unpacker->>Cursor: read(4) → MTI
    Unpacker->>Unpacker: Validar MTI

    Unpacker->>Cursor: read(16) → Bitmap Primário
    Unpacker->>Unpacker: Decodificar bits ativos

    alt Bit 1 ativo
        Unpacker->>Cursor: read(16) → Bitmap Secundário
        Unpacker->>Unpacker: Decodificar bits 65-128
    end

    loop Para cada bit ativo (ordem crescente)
        Unpacker->>Registry: getDefinition(bit)
        Registry-->>Unpacker: DataElementDef

        alt FIXED
            Unpacker->>Cursor: ensureRemaining(N)
            Unpacker->>Cursor: read(N)
        else LLVAR
            Unpacker->>Cursor: read(2) → len
            Unpacker->>Cursor: ensureRemaining(len)
            Unpacker->>Cursor: read(len) → valor
        else LLLVAR
            Unpacker->>Cursor: read(3) → len
            Unpacker->>Cursor: ensureRemaining(len)
            Unpacker->>Cursor: read(len) → valor
        else LLLLVAR
            Unpacker->>Cursor: read(4) → len
            Unpacker->>Cursor: ensureRemaining(len)
            Unpacker->>Cursor: read(len) → valor
        end

        Unpacker->>Formatter: deformat(rawValue, def)
        Formatter-->>Unpacker: Valor limpo (sem padding)
        Unpacker->>Unpacker: Armazenar no Map
    end

    Unpacker->>Cursor: verificar remaining() == 0
    Unpacker-->>Caller: Map de campos
```

```mermaid
classDiagram
    class IsoUnpacker {
        -DataElementRegistry registry
        -Encoding unpackEncoding
        -ValidationMode validationMode
        +unpack(byte[] raw) IsoMessage
        +unpack(String raw) IsoMessage
        -readMti(IsoCursor cursor) MTI
        -readBitmap(IsoCursor cursor) IsoBitmap
        -readField(IsoCursor cursor, DEDef) String
        -readLengthPrefix(IsoCursor c, LT) int
    }
    class IsoCursor {
        -byte[] buffer
        -int position
        +read(int n) byte[]
        +peek(int n) byte[]
        +position() int
        +remaining() int
        +hasRemaining(int n) boolean
        +ensureRemaining(int n) void
    }
    class IsoMessage {
        +MessageTypeIndicator mti
        +Map~Integer, String~ fields
        +getField(int bit) String
        +hasField(int bit) boolean
    }
    class ValidationMode {
        <<enumeration>>
        STRICT
        LENIENT
    }
    IsoUnpacker --> IsoCursor
    IsoUnpacker --> DataElementRegistry
    IsoUnpacker --> IsoFormatter
    IsoUnpacker --> IsoMessage
    IsoUnpacker --> ValidationMode
```

### 3.8 Notas para Unpacking ISO 8583:2021

#### Detecção de versão pelo MTI

O Unpacker deve determinar a versão da mensagem com
base no tamanho do MTI ou na configuração do dialeto:

```text
Estratégia 1 (por dialeto):
  O registry informa se o dialeto é 2021 (MTI 3 pos.)
  ou 1987/1993 (MTI 4 pos.).

Estratégia 2 (auto-detect):
  Se o primeiro byte do MTI for 0-2 → assume 4 pos.
  (versão 0/1/2 nas versões 1987/1993/2003).
  Senão → assume 3 pos. (classe 1-8 na versão 2021).
```

A estratégia recomendada é **por dialeto**, pois a
auto-detecção pode ser ambígua em alguns casos.

#### Exceção: VersionMismatchException

Quando o formato da mensagem não corresponde à versão
esperada pelo dialeto configurado:

```java
throw new VersionMismatchException(
    "Expected 2021 (3-pos MTI) but received "
    + "4-position MTI: " + mtiString
);
```

#### Campos LLLLVAR no unpacking

Ao encontrar um campo LLLLVAR, o cursor deve ler
4 bytes de prefixo (ASCII) ou 2 bytes (BCD) para
obter o comprimento real. Os campos LLLLVAR na
versão 2021 podem conter até 9999 bytes de dados.

#### Response Code vs Action Code (bit 39)

O bit 39 muda de formato entre versões:

- **1987:** `an 2` (alfanumérico, ex: `"05"`, `"1A"`)
- **2021:** `n 4` (numérico, ex: `"1000"`)

O Unpacker deve consultar o dialeto para determinar
o tamanho correto ao ler o bit 39. A tabela J.3
(ver STORY-003, seção 3.9) define os códigos
alfanuméricos recomendados para a versão 1987.

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Parse de Mensagem Simples com Campos FIXED
  DADO a mensagem "12003020000008800000"
    seguida dos campos DE-3, DE-4, DE-11, DE-41
  QUANDO o Unpacker processar a mensagem
  ENTÃO o MTI deve ser "1200"
  E DE-3 deve ser "000000"
  E DE-4 deve ser "000000001000"
  E DE-11 deve ser "123456"
  E DE-41 deve ser "TERM0001"

Cenario: Parse de Mensagem com Campo LLVAR
  DADO uma mensagem com DE-2 (PAN) como LLVAR
  E o prefixo indica tamanho 16
  QUANDO o Unpacker processar o Bit 2
  ENTÃO deve ler 2 bytes de prefixo
  E extrair exatamente 16 bytes de dados
  E o valor deve ser "4111111111111111"

Cenario: Parse de Mensagem com Campo LLLVAR
  DADO uma mensagem com DE-48 (AddData) como LLLVAR
  E o prefixo indica tamanho 25
  QUANDO o Unpacker processar o Bit 48
  ENTÃO deve ler 3 bytes de prefixo
  E extrair exatamente 25 bytes de dados

Cenario: Parse de Mensagem com Bitmap Secundário
  DADO uma mensagem com DE-70 (Network Mgmt Code)
  QUANDO o Unpacker ler o bitmap primário
  ENTÃO o Bit 1 deve estar ativo
  E deve ler 16 caracteres adicionais de bitmap
  E deve processar o DE-70 corretamente

Cenario: Erro de Buffer Insuficiente (truncado)
  DADO uma mensagem truncada com apenas 10 bytes
  QUANDO o Unpacker tentar processar
  ENTÃO deve disparar UnexpectedEndOfMessageException
  E a mensagem deve indicar a posição do cursor
  E o campo que estava sendo processado

Cenario: Parse com Encoding BCD
  DADO uma mensagem com campos numéricos em BCD
  E o Unpacker configurado para encoding BCD
  QUANDO processar o DE-3 (n 6)
  ENTÃO deve ler 3 bytes (2 dígitos por byte)
  E decodificar para "000000"

Cenario: Validação de Charset durante Parse (Strict)
  DADO uma mensagem onde DE-3 contém "00AB00"
  E o Unpacker em modo STRICT
  QUANDO processar o campo numérico DE-3
  ENTÃO deve disparar InvalidFieldValueException
  E informar "Field 3: Expected numeric, got 'AB'"

Cenario: Validação de Charset durante Parse (Lenient)
  DADO uma mensagem onde DE-3 contém "00AB00"
  E o Unpacker em modo LENIENT
  QUANDO processar o campo numérico DE-3
  ENTÃO deve registrar warning
  E continuar o processamento normalmente

Cenario: Prefixo de comprimento excede máximo
  DADO uma mensagem onde o prefixo LLVAR indica 99
  MAS a definição do campo permite máximo 19
  QUANDO o Unpacker processar o campo
  ENTÃO deve disparar InvalidLengthPrefixException
  E informar o comprimento lido vs o máximo permitido

Cenario: Roundtrip unpack → pack → unpack
  DADO uma mensagem ISO 8583 válida e completa
  QUANDO deserializar com Unpacker
  E serializar novamente com Packer
  E deserializar uma segunda vez
  ENTÃO o resultado final deve ser idêntico ao primeiro

Cenario: Mensagem com padding incorreto
  DADO uma mensagem onde DE-41 (ans 8) tem valor
    "TERM" sem padding (apenas 4 bytes em vez de 8)
  QUANDO o Unpacker processar em modo STRICT
  ENTÃO deve ler exatamente 8 bytes (incluindo padding)
  E o valor limpo deve ser "TERM"

Cenario: Bit ativo sem definição no Registry
  DADO uma mensagem com bit 99 ativo
  MAS o Registry não tem definição para bit 99
  QUANDO o Unpacker processar
  ENTÃO deve disparar UnknownFieldException
  E informar o número do bit não definido
```

## 8. Sub-tarefas

- [ ] [Dev] Criar classe `IsoCursor` com buffer interno,
      ponteiro de posição e métodos `read()`, `peek()`,
      `remaining()`, `ensureRemaining()`.
- [ ] [Dev] Criar classe `IsoUnpacker` com construtor
      recebendo `DataElementRegistry`, `Encoding` e
      `ValidationMode`.
- [ ] [Dev] Implementar leitura de MTI (4 bytes ASCII ou
      2 bytes BCD) com validação.
- [ ] [Dev] Implementar leitura e decodificação de bitmap
      primário e secundário (ASCII Hex e Binary).
- [ ] [Dev] Implementar loop de parsing por bit ativo em
      ordem crescente.
- [ ] [Dev] Implementar leitura de prefixo de comprimento
      para LLVAR, LLLVAR e LLLLVAR (ASCII e BCD).
- [ ] [Dev] Implementar validação de charset por tipo de
      campo (modo STRICT e LENIENT).
- [ ] [Dev] Implementar remoção de padding (deformatação)
      usando IsoFormatter.
- [ ] [Dev] Criar classe `IsoMessage` como resultado do
      unpacking (MTI + Map de campos).
- [ ] [Dev] Implementar exceções tipadas com contexto
      detalhado (posição, campo, dados brutos).
- [ ] [Test] Validar parsing de mensagem 1200 completa
      com campos FIXED.
- [ ] [Test] Validar parsing de mensagem com LLVAR e
      LLLVAR simultâneos.
- [ ] [Test] Validar tratamento de buffer truncado
      (UnexpectedEndOfMessageException).
- [ ] [Test] Validar validação de charset em modo STRICT
      e LENIENT.
- [ ] [Test] Validar roundtrip unpack ↔ pack com mensagens
      reais.
- [ ] [Test] Validar rejeição de prefixo excedendo máximo
      e bit sem definição.
