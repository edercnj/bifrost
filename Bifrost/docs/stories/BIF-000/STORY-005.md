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

### Exemplo Completo de Serialização

**Entrada:**

```text
MTI:  "1200"
DE-3: "000000"          (ProcCode, n 6, FIXED)
DE-4: "000000001000"    (Amount, n 12, FIXED)
DE-11: "123456"         (STAN, n 6, FIXED)
DE-41: "TERM0001"       (TerminalID, ans 8, FIXED)
```

**Saída serializada (ASCII):**

```text
┌──────┬──────────────────┬──────┬──────────────┬──────┬────────┐
│ MTI  │ Bitmap (16 hex)  │ DE-3 │ DE-4         │DE-11 │ DE-41  │
│ 1200 │ 3020000008800000 │000000│000000001000  │123456│TERM0001│
└──────┴──────────────────┴──────┴──────────────┴──────┴────────┘
Total: 4 + 16 + 6 + 12 + 6 + 8 = 52 bytes
```

### Exemplo com Campo Variável

**Entrada:**

```text
MTI:  "1200"
DE-2: "4111111111111111" (PAN, n LLVAR, max 19)
DE-3: "000000"
```

**Saída serializada:**

```text
┌──────┬──────────────────┬──┬──────────────────┬──────┐
│ MTI  │ Bitmap           │LL│ DE-2 (PAN)       │ DE-3 │
│ 1200 │ 6000000000000000 │16│4111111111111111  │000000│
└──────┴──────────────────┴──┴──────────────────┴──────┘
LL = "16" (comprimento do PAN em 2 dígitos ASCII)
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
