# História: Recuperação de Débito em Transporte (Debit Recovery)

**ID:** SIM-FIN-006

## 1. Dependências

| Blocked By  | Blocks |
| :---------- | :----- |
| SIM-FIN-005 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                                     |
| :------- | :----------------------------------------- |
| RULE-005 | Validação de MCC de Transporte (4111/4789) |

## 3. Descrição

Como **Operador de Transporte**, quero processar transações de **Recuperação de
Débito**.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Tabela de decisão por centavos para Recovery (.80, .81, .85) validada com
  Product Owner.

### DoD Local (Definition of Done)

- [ ] Lógica de "Force Approval" para centavos .80 implementada e testada.
- [ ] Tabela de Recovery documentada na Wiki.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Recovery):**

| Bit     | Nome              | Formato | Req (1200) | Resp (1210) | Origem / Regra                              |
| :------ | :---------------- | :------ | :--------- | :---------- | :------------------------------------------ |
| **MTI** | Message Type      | n 4     | M          | M           | **Generate** (`1210`)                       |
| **4**   | **Amount**        | n 12    | M          | M           | **Echo** (Centavos .8x)                     |
| **18**  | **MCC**           | n 4     | M          | M           | **Echo** (Validar 4111/4789)                |
| **39**  | **Response Code** | an 2    | -          | M           | **Generate** (Regra Específica Recovery)    |
| **48**  | **Add. Data**     | ans...  | O          | O           | **Echo** (Tag de "Debt Recovery" se houver) |

## 6. Diagramas

N/A

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Recuperação de Débito com Sucesso
  DADO que recebo Recovery com valor final ".80"
  E o Estabelecimento possui MCC de Transporte (4111 ou 4789)
  ENTÃO Response Code deve ser "00" (Liquidada)

Cenario: Falha na Recuperação de Débito
  DADO que recebo Recovery com valor final ".85"
  E o Estabelecimento possui MCC de Transporte (4111 ou 4789)
  ENTÃO Response Code deve ser "51" (Insuficiente)

Cenario: Recuperação Parcial
  DADO que recebo Recovery com valor final ".81"
  E o Estabelecimento possui MCC de Transporte (4111 ou 4789)
  ENTÃO Response Code deve ser "00" com log de Parcial

Cenario: Rejeição por MCC Inválido (Non-Transport)
  DADO que o EC da transação possui MCC "5411" (Varejo)
  QUANDO processo o Recovery
  ENTÃO devo negar com Response Code "57" (Transaction not permitted to cardholder)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Estratégia de Recovery (Centavos .8x).
- [ ] [Test] Automatizado: Validar Recovery Sucesso Total - Final .80.
- [ ] [Test] Automatizado: Validar Recovery Falha - Final .85.
- [ ] [Test] Automatizado: Validar Recovery Parcial - Final .81.
- [ ] [Doc] Documentar Tabela de Recovery.
