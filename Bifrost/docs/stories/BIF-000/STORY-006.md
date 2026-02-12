# História: Implementação do Unpacker (Deserializador/Parser ISO)

**ID:** STORY-006

## 1. Dependências

| Blocked By                      | Blocks |
| :------------------------------ | :----- |
| STORY-001, STORY-003, STORY-005 | -      |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero um
componente Unpacker que leia uma string bruta e, utilizando um
"cursor" (índice de leitura), fatie a mensagem baseando-se no
dicionário de campos, para deserializar mensagens ISO 8583
recebidas pelo socket.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Dicionário de Data Elements (STORY-003) disponível.
- [ ] Camada de tipos/formatação (STORY-001) funcional.
- [ ] Packer (STORY-005) implementado como referência.

### DoD Local (Definition of Done)

- [ ] Unpacker deserializa mensagens com campos FIXED, LLVAR e
      LLLVAR corretamente.
- [ ] Tratamento de erro para "Unexpected End of Message"
      implementado.
- [ ] IsoCursor gerencia ponteiro de leitura sem falhas.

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

**Algoritmo de Parsing:**

| Passo | Ação                        | Cursor        |
| :---- | :-------------------------- | :------------ |
| 1     | Ler MTI                     | 0 → 4         |
| 2     | Ler Bitmap Primário         | 4 → 20        |
| 3     | Se Bit 1 = '1': Bitmap Sec. | 20 → 36       |
| 4     | Para cada FIXED(N): Ler N   | pos → pos+N   |
| 5     | Para cada LLVAR: Ler 2 + L  | pos → pos+2+L |
| 6     | Para cada LLLVAR: Ler 3 + L | pos → pos+3+L |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Caller
    participant Unpacker
    participant Cursor as IsoCursor
    participant Registry as DataElementRegistry

    Caller->>Unpacker: unpack(rawMessage)
    Unpacker->>Cursor: read(4) → MTI
    Unpacker->>Cursor: read(16) → Bitmap Primário
    Unpacker->>Unpacker: Decodificar bits ativos
    alt Bit 1 ativo
        Unpacker->>Cursor: read(16) → Bitmap Secundário
    end
    loop Para cada bit ativo
        Unpacker->>Registry: getDefinition(bit)
        Registry-->>Unpacker: DataElementDef
        alt FIXED
            Unpacker->>Cursor: read(N)
        else LLVAR
            Unpacker->>Cursor: read(2) → len
            Unpacker->>Cursor: read(len) → valor
        else LLLVAR
            Unpacker->>Cursor: read(3) → len
            Unpacker->>Cursor: read(len) → valor
        end
    end
    Unpacker-->>Caller: Map de campos
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Parse de Mensagem com Campo Variável
  DADO a string bruta "1200C000...161234567812345678..."
  QUANDO o Unpacker processar o Bit 2 como LLVAR
  ENTÃO ele deve identificar que o tamanho é 16
  E extrair o valor "1234567812345678" corretamente

Cenario: Erro de Buffer Insuficiente
  DADO uma string bruta truncada
  QUANDO o Unpacker tentar processar todos os bits ativos
  ENTÃO deve disparar "UnexpectedEndOfMessageException"
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar IsoCursor para gerenciar ponteiro de
      leitura.
- [ ] [Test] Validar erro de "Unexpected End of Message" caso
      o buffer acabe antes do processamento de todos os bits
      ativos.
