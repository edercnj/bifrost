# História: Engine de Mensageria ISO8583 (Parser e Validação)

**ID:** SIM-FIN-000

## 1. Dependências

| Blocked By | Blocks                   |
| :--------- | :----------------------- |
| -          | SIM-FIN-001, SIM-FIN-002 |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **Desenvolvedor Core**, eu quero implementar o Driver ISO8583 capaz de
realizar o `Unpack` e `Pack` de mensagens, validando tipos de dados (n, an, ans)
e tamanhos conforme a norma 1993.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Dicionário de Dados ISO 8583:1993 (Annex C) disponível e revisado.
- [ ] Stack tecnológica (Linguagem/Framework) definida.

### DoD Local (Definition of Done)

- [ ] Unit Tests cobrindo 100% dos tipos de dados (Numeric, Alpha, Binary).
- [ ] Engine capaz de rejeitar mensagens malformadas sem crashar.
- [ ] Documentação da Especificação Base publicada na Wiki.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

N/A (Engine interna)

**Mapa de Bits (Escopo de Validação):**

| Bit          | Nome             | Formato          | Regra de Validação                                                                                                                                         |
| :----------- | :--------------- | :--------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Generico** | Todos do Annex C | n, an, ans, b... | **Format Validation**: Números não podem ter letras; Tamanhos fixos devem ser respeitados; Tamanhos variáveis (LL/LLL) devem bater com o length indicator. |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Client
    participant Parser
    participant Handler

    Client->>Parser: Send Raw Bytes
    Parser->>Parser: Read MTI
    alt MTI Invalid
        Parser--x Client: Close Connection
    else MTI Valid
        Parser->>Parser: Read Bitmap & Fields
        alt Field Format Error (e.g. Alpha in Numeric)
            Parser-->>Client: Generate Response with DE 39='30'
        else Format OK
            Parser->>Handler: Forward Message Object
        end
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Parse de Mensagem Válida
  DADO que recebo um stream de bytes de uma mensagem ISO 1993
  E o MTI é válido (ex: "1200")
  E todos os campos correspondem aos tipos definidos (n, an, ans)
  QUANDO o parser processa os dados
  ENTÃO deve gerar um objeto de mensagem estruturado
  E nenhum erro de formato deve ser levantado

Cenario: Rejeição por Erro de Formato (Numérico com Letras)
  DADO que recebo uma mensagem onde o campo Amount (n) contém "100A50"
  QUANDO o parser tenta descompactar o campo
  ENTÃO deve interromper o processamento
  E deve retornar uma mensagem de erro ou Response Code '30' (Format Error)

Cenario: MTI Desconhecido
  DADO que recebo um stream iniciando com MTI "9999"
  QUANDO o parser lê o cabeçalho
  ENTÃO deve rejeitar a conexão ou ignorar a mensagem imediatamente
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Core ISO Engine (Unpacker/Packer/Validator).
- [ ] [Dev] Implementar Router de MTI.
- [ ] [Test] Unitário: Validar Parse de Mensagem Válida (Cenário 1).
- [ ] [Test] Unitário: Validar Rejeição por Erro de Formato (Cenário 2).
- [ ] [Test] Unitário: Validar desconexão por MTI Desconhecido (Cenário 3).
- [ ] [Doc] Documentar Especificação Base.
