# História: Processador de MTI e Lógica de Mensagens

**ID:** STORY-004

## 1. Dependências

| Blocked By | Blocks    |
| :--------- | :-------- |
| -          | STORY-005 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                    |
| :------ | :------------------------ |
| RULE-01 | Padrão de MTI (1200/1210) |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero
implementar a validação e a lógica de "casamento" (matching)
do MTI (Message Type Indicator), o primeiro campo de 4 dígitos
da mensagem, para garantir que requisições e respostas sejam
corretamente identificadas e pareadas.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Tabela de classes de MTI (Financial, Administrative)
      definida.
- [ ] Regras de matching request/response documentadas.

### DoD Local (Definition of Done)

- [ ] Validação de MTI rejeita valores fora do padrão.
- [ ] Lógica de matching (1200→1210, 1804→1810) funcional.
- [ ] Identificação de tipo (request/response/reversal) testada.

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

**Mapa de Classes de MTI:**

| Classe | Tipo                   | Requisição | Resposta | Reversão |
| :----- | :--------------------- | :--------- | :------- | :------- |
| 1      | Autorização/Financeira | `1200`     | `1210`   | `1420`   |
| 8      | Rede/Administrativa    | `1804`     | `1810`   | -        |

## 6. Diagramas

```mermaid
flowchart TD
    Input["MTI (4 dígitos)"] --> Validate{"MTI válido?"}
    Validate -- Não --> Error["InvalidMTIException"]
    Validate -- Sim --> Classify{"Qual Classe?"}
    Classify --> Class1["Classe 1: Financial"]
    Classify --> Class8["Classe 8: Network"]
    Class1 --> Identify["isRequest / isResponse / isReversal"]
    Class8 --> Identify
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Validação de MTI Inválido
  DADO o MTI "1100"
  QUANDO a engine tentar processar
  ENTÃO deve disparar "InvalidMTIException"
  E informar que o padrão para Financial é 1200

Cenario: Identificação de Mensagem de Resposta
  DADO o MTI "1210"
  QUANDO questionado pelo método isResponse
  ENTÃO deve retornar true
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Enum/Parser de MTI.
- [ ] [Dev] Criar lógica de identificação de classes de
      mensagem (Financial vs Administrative).
