# História: Engine de Gestão de Bitmaps Primary/Secondary

**ID:** STORY-002

## 1. Dependências

| Blocked By | Blocks               |
| :--------- | :------------------- |
| -          | STORY-005, STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                   |
| :------ | :----------------------- |
| RULE-03 | Gerenciamento de Bitmaps |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero uma
engine que gerencie quais campos estão presentes na mensagem
através de um array de 128 bits, ativando automaticamente o
Bit 1 (Continuation Bit) quando qualquer bit entre 65 e 128
for setado, para garantir a correta representação dos bitmaps
primário e secundário.

O bitmap é o **mecanismo central** da ISO 8583 para indicar
quais Data Elements estão presentes na mensagem. Sem ele, o
parser não saberia quais campos ler após o MTI.

### 3.1 Estrutura do Bitmap

O bitmap ISO 8583 é composto por **64 bits** (8 bytes) no
formato primário e pode ser estendido para **128 bits**
(16 bytes) quando um bitmap secundário está presente.

- **Bitmap Primário (Primary):** cobre os campos 1 a 64.
- **Bitmap Secundário (Secondary):** cobre os campos 65 a 128.
- **Bit 1 (Continuation Bit):** quando ativo (`1`), indica
  que o bitmap secundário está presente imediatamente após
  o bitmap primário.

### 3.2 Representação Binária e Hexadecimal

Cada bitmap de 64 bits é representado como **16 caracteres
hexadecimais** (cada caractere hex = 4 bits = 1 nibble).

| Representação | Tamanho (Primary) | Tamanho (P+S) |
| :------------ | :---------------- | :------------ |
| Binário       | 64 bits (8 bytes) | 128 bits      |
| Hexadecimal   | 16 caracteres     | 32 caracteres |
| ASCII Hex     | 16 bytes          | 32 bytes      |

**Exemplo de conversão:**

```text
Bits ativos: 2, 3, 4, 7, 11, 41

Posição:  1  2  3  4  5  6  7  8 | 9 10 11 ...
Valor:    0  1  1  1  0  0  1  0 | 0  0  1 ...
          ↓
Byte 1:   0111 0010 = 0x72
Byte 2:   0010 0000 = 0x20
...
Resultado: "7220000000800000" (16 hex chars)
```

### 3.3 Bit Numbering (MSB First)

Os bits são numerados de **1 a 64** (primário) e **65 a 128**
(secundário), seguindo a convenção **Most Significant Bit
first (MSB)**:

- **Bit 1** corresponde ao bit mais significativo do primeiro
  byte (posição `0x80` no byte 0).
- **Bit 8** corresponde ao bit menos significativo do primeiro
  byte (posição `0x01` no byte 0).
- **Bit 9** corresponde ao bit mais significativo do segundo
  byte, e assim por diante.

Fórmula para mapear bit `N` (1-based) para posição no array:

```text
byteIndex  = (N - 1) / 8
bitMask    = 0x80 >> ((N - 1) % 8)
```

### 3.4 Regra do Continuation Bit (Bit 1)

O Bit 1 é **reservado** e nunca representa um Data Element
de negócio. Sua única função é sinalizar a presença do bitmap
secundário:

- **Se qualquer bit entre 65 e 128 for setado:**
  - O Bit 1 deve ser automaticamente ativado.
  - O bitmap secundário (16 hex chars) deve ser anexado
    após o primário.
- **Se nenhum bit entre 65 e 128 estiver ativo:**
  - O Bit 1 deve estar desligado.
  - Apenas o bitmap primário é emitido.

### 3.5 Bitmap Terciário (Extensibilidade)

A norma ISO 8583:2003 prevê um **bitmap terciário** (Bit 65)
para campos 129 a 192. Embora raramente utilizado na prática,
a engine deve ser projetada para suportar essa extensão
futuramente sem redesign.

### 3.6 Formatos de Transmissão

O bitmap pode ser transmitido em dois formatos:

| Formato    | Descrição                       | Tamanho (P) |
| :--------- | :------------------------------ | :---------- |
| ASCII Hex  | Cada nibble como char hex (0-F) | 16 bytes    |
| Binary Raw | Bytes brutos (8 octetos)        | 8 bytes     |

- **ASCII Hex:** `"F220000000800000"` — 16 caracteres ASCII.
- **Binary Raw:** `0xF2 0x20 0x00 0x00 0x00 0x80 0x00 0x00`
  — 8 bytes puros.

A engine deve suportar ambos os formatos de entrada/saída.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Regra de ativação do Continuation Bit documentada.
- [ ] Formato de saída hexadecimal (16 ou 32 chars) definido.
- [ ] Convenção de bit numbering (MSB first) definida.
- [ ] Requisitos de thread-safety para a engine documentados.
- [ ] Formato de transmissão (ASCII Hex vs Binary) definido.

### DoD Local (Definition of Done)

- [ ] Engine gera bitmap primário e secundário corretamente.
- [ ] Bit 1 é setado automaticamente quando há campos > 64.
- [ ] Bit 1 é removido automaticamente quando todos os campos > 64 são desativados.
- [ ] Conversão BitSet para Hex (ASCII e Binary) validada.
- [ ] Conversão Hex para BitSet (parse) validada.
- [ ] Métodos `set`, `get`, `clear` e `isSet` implementados.
- [ ] Classe `IsoBitmap` documentada com Javadoc.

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

### I/O da Engine de Bitmaps

| Direção | Tipo             | Exemplo                            |
| :------ | :--------------- | :--------------------------------- |
| Input   | Lista de índices | `[2, 3, 4, 7, 11, 41]`             |
| Output  | Hex (16 chars)   | `7220000000800000`                 |
| Output  | Hex (32 chars)   | `F220000000800000` + 16 chars ext. |
| Input   | Hex String       | `7220000000800000`                 |
| Output  | Lista de índices | `[2, 3, 4, 7, 11, 41]`             |

### Tabela de Conversão de Referência

| Nibble Hex | Bits (MSB→LSB) | Campos ativos (base 1) |
| :--------- | :------------- | :--------------------- |
| `0`        | `0000`         | nenhum                 |
| `1`        | `0001`         | 4º bit do grupo        |
| `2`        | `0010`         | 3º bit do grupo        |
| `3`        | `0011`         | 3º e 4º                |
| `4`        | `0100`         | 2º bit do grupo        |
| `8`        | `1000`         | 1º bit do grupo        |
| `C`        | `1100`         | 1º e 2º                |
| `F`        | `1111`         | todos os 4 bits        |

### Exemplos de Bitmaps Reais

| Cenário                  | Campos Ativos | Bitmap Hex                     |
| :----------------------- | :------------ | :----------------------------- |
| Transação simples        | 2,3,4,11,41   | `7200000008800000`             |
| Transação com campo > 64 | 2,3,4,70      | `F200000000000000` + secondary |
| Somente campo 3          | 3             | `2000000000000000`             |
| Echo test (1804)         | 7,11,70       | `8200000008000000` + secondary |

## 6. Diagramas

```mermaid
flowchart TD
    Input["Lista de Índices"] --> Check{"Algum idx > 64?"}
    Check -- Não --> Primary["Buffer 64 bits"]
    Check -- Sim --> SetBit1["Setar Bit 1"]
    SetBit1 --> Primary
    SetBit1 --> Secondary["Buffer 64 bits (ext)"]
    Primary --> ToHex["Converter para Hex"]
    Secondary --> ToHex
    ToHex --> Output["String Hex 16 ou 32 chars"]
```

```mermaid
classDiagram
    class IsoBitmap {
        -byte[] primaryBitmap
        -byte[] secondaryBitmap
        +set(int bitNumber) void
        +clear(int bitNumber) void
        +isSet(int bitNumber) boolean
        +getActiveFields() List~Integer~
        +toHex() String
        +toBytes() byte[]
        +hasSecondary() boolean
    }
    class IsoBitmapParser {
        +fromHex(String hex) IsoBitmap
        +fromBytes(byte[] raw) IsoBitmap
    }
    IsoBitmapParser --> IsoBitmap
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Geração de Bitmap Primário Simples
  DADO que os campos 3 e 4 estão presentes
  QUANDO gerar o bitmap
  ENTÃO o resultado hex deve ser "3000000000000000"
  E os Bits 3 e 4 devem estar ativos

Cenario: Ativação Automática de Bitmap Secundário
  DADO que o campo 70 está presente
  QUANDO gerar o bitmap
  ENTÃO o Bit 1 deve estar ativo automaticamente
  E o tamanho total do hex deve ser 32 caracteres
  E o bitmap secundário deve ter o Bit 70 ativo

Cenario: Bitmap com nenhum campo ativo
  DADO que nenhum campo foi setado
  QUANDO gerar o bitmap
  ENTÃO o resultado hex deve ser "0000000000000000"
  E o Bit 1 deve estar inativo

Cenario: Bitmap com todos os campos 1-64
  DADO que os campos 2 a 64 estão presentes
  QUANDO gerar o bitmap
  ENTÃO todos os bits de 2 a 64 devem estar ativos
  E o Bit 1 deve estar inativo
  E o tamanho hex deve ser 16 caracteres

Cenario: Desativar campo e reverificar bitmap
  DADO que os campos 3, 4 e 70 estão presentes
  E o Bit 1 está ativo
  QUANDO eu desativar o campo 70
  ENTÃO o Bit 1 deve ser automaticamente desativado
  E o tamanho hex deve ser 16 caracteres

Cenario: Conversão Hex para lista de campos
  DADO a string hex "7220000000800000"
  QUANDO converter para lista de campos ativos
  ENTÃO deve retornar os campos [2, 3, 4, 7, 11, 41]

Cenario: Conversão de bytes brutos para bitmap
  DADO os bytes [0xF2, 0x20, 0x00, 0x00, 0x00, 0x80,
    0x00, 0x00] seguidos de 8 bytes secundários
  QUANDO converter para IsoBitmap
  ENTÃO o Bit 1 deve estar ativo
  E hasSecondary() deve retornar true

Cenario: Rejeição de índice inválido
  DADO um bitmap vazio
  QUANDO eu tentar setar o bit 0
  ENTÃO deve lançar IllegalArgumentException
  E a mensagem deve informar que bits válidos são 2-128

Cenario: Rejeição de tentativa de setar Bit 1 manualmente
  DADO um bitmap vazio
  QUANDO eu tentar setar o bit 1 manualmente
  ENTÃO deve lançar IllegalArgumentException
  E a mensagem deve informar que Bit 1 é gerenciado
    automaticamente
```

## 8. Sub-tarefas

- [ ] [Dev] Criar classe `IsoBitmap` com array interno de
      bytes (8 ou 16 bytes).
- [ ] [Dev] Implementar métodos `set(int)`, `clear(int)`,
      `isSet(int)` e `getActiveFields()`.
- [ ] [Dev] Implementar lógica automática do Continuation Bit
      (auto-set/auto-clear do Bit 1).
- [ ] [Dev] Implementar conversão `toHex()` (BitSet → Hex
      String, 16 ou 32 chars).
- [ ] [Dev] Implementar conversão `toBytes()` (BitSet → byte
      array, 8 ou 16 bytes).
- [ ] [Dev] Criar classe `IsoBitmapParser` com métodos
      `fromHex(String)` e `fromBytes(byte[])`.
- [ ] [Dev] Implementar validação de range (2-128) e proteção
      do Bit 1.
- [ ] [Test] Validar regra do Continuation Bit (auto-set e
      auto-clear).
- [ ] [Test] Validar conversão bidirecional (Hex ↔ BitSet).
- [ ] [Test] Validar rejeição de índices inválidos (0, 1, >128, negativos).
- [ ] [Test] Validar bitmap com campos em todos os limites
      (2, 64, 65, 128).
