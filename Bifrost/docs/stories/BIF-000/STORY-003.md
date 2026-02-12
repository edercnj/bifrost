# História: Dicionário de Data Elements (Registro dos Bits)

**ID:** STORY-003

## 1. Dependências

| Blocked By | Blocks               |
| :--------- | :------------------- |
| STORY-001  | STORY-005, STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero um
registro exaustivo de como cada Bit (2 a 128) deve ser tratado,
servindo como o "mapa" para o Packer e o Unpacker, para que o
sistema saiba automaticamente o formato, comprimento e tipo de
tamanho de cada Data Element.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Lista completa de Data Elements conforme norma ISO 2023
      disponível.
- [ ] Regras de LLVAR/LLLVAR documentadas.

### DoD Local (Definition of Done)

- [ ] Registry contendo as 128 definições implementado.
- [ ] Suporte a campos compostos (sub-elementos) funcional.
- [ ] Consulta por número do bit retorna metadados corretos.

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

**Tabela de Configuração (Exemplo de Implementação):**

| Bit | Nome          | Formato | Comprimento | Tipo de Tamanho           |
| :-- | :------------ | :------ | :---------- | :------------------------ |
| 2   | PAN           | n       | 19          | LLVAR (2 dígitos de len)  |
| 3   | ProcCode      | n       | 6           | FIXED                     |
| 4   | Amount        | n       | 12          | FIXED                     |
| 7   | TransDateTime | n       | 10          | FIXED (MMDDhhmmss)        |
| 11  | STAN          | n       | 6           | FIXED                     |
| 12  | LocalTime     | n       | 6           | FIXED (hhmmss)            |
| 37  | RRN           | an      | 12          | FIXED                     |
| 41  | TerminalID    | ans     | 8           | FIXED                     |
| 48  | AddData       | ans     | 999         | LLLVAR (3 dígitos de len) |

## 6. Diagramas

```mermaid
classDiagram
    class DataElementRegistry {
        +getDefinition(int bitNumber) DataElementDef
        +getAllDefinitions() List~DataElementDef~
    }
    class DataElementDef {
        +int bitNumber
        +String name
        +String format
        +int maxLength
        +LengthType lengthType
    }
    class LengthType {
        <<enumeration>>
        FIXED
        LLVAR
        LLLVAR
    }
    DataElementRegistry --> DataElementDef
    DataElementDef --> LengthType
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Recuperação de metadados de campo fixo
  DADO o Bit 3
  QUANDO consultado no dicionário
  ENTÃO deve retornar Tipo "N", Tamanho 6 e Variável "Não"

Cenario: Recuperação de campo variável
  DADO o Bit 2
  QUANDO consultado no dicionário
  ENTÃO deve retornar Tipo "N", Tamanho Máximo 19
  E Variável "Sim" com tipo LLVAR
```

## 8. Sub-tarefas

- [ ] [Dev] Criar o `Registry` contendo as definições dos 128
      bits conforme norma ISO 2023.
- [ ] [Dev] Implementar suporte a campos compostos
      (Sub-elementos).
