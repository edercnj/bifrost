# História: Implementação do Packer (Serializador ISO)

**ID:** STORY-005

## 1. Dependências

| Blocked By                      | Blocks    |
| :------------------------------ | :-------- |
| STORY-001, STORY-003, STORY-004 | STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero um
componente Packer que receba um mapa de campos e valores e
construa a string/buffer final a ser enviada pelo socket,
para serializar mensagens ISO 8583 de forma correta e
padronizada.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Dicionário de Data Elements (STORY-003) disponível.
- [ ] Camada de tipos/formatação (STORY-001) funcional.
- [ ] Processador de MTI (STORY-004) funcional.

### DoD Local (Definition of Done)

- [ ] Packer serializa mensagens com campos FIXED, LLVAR e
      LLLVAR corretamente.
- [ ] Ordem dos bits na saída segue a sequência numérica.
- [ ] Testes com mensagens reais 1200 e 1804 aprovados.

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

**Algoritmo de Montagem:**

| Passo | Ação                          | Bytes    |
| :---- | :---------------------------- | :------- |
| 1     | Escrever MTI                  | 4        |
| 2     | Gerar e escrever Bitmap       | 16 ou 32 |
| 3     | Para cada bit FIXED: padding  | N (fixo) |
| 4     | Para cada LLVAR: len + dados  | 2 + L    |
| 5     | Para cada LLLVAR: len + dados | 3 + L    |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Caller
    participant Packer
    participant Registry as DataElementRegistry
    participant Formatter as IsoFormatter

    Caller->>Packer: pack(mti, fields)
    Packer->>Packer: Escrever MTI (4 bytes)
    Packer->>Packer: Gerar Bitmap
    loop Para cada bit ativo
        Packer->>Registry: getDefinition(bit)
        Registry-->>Packer: DataElementDef
        Packer->>Formatter: format(value, def)
        Formatter-->>Packer: Campo formatado
        Packer->>Packer: Concatenar ao buffer
    end
    Packer-->>Caller: String/Buffer final
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Montagem de Mensagem 1200 Simples
  DADO que eu preenchi MTI="1200", DE-3="000000"
  E DE-4="000000001000"
  QUANDO eu chamar o método Pack
  ENTÃO a string resultante deve começar com
  "12003000000000000000"
  E o final da string deve conter "000000000000001000"
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar fluxo principal do Packer.
- [ ] [Test] Testar montagem com campos LLVAR e LLLVAR
      simultâneos.
