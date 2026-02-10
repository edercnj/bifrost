# História: Transações de Transporte (MTT/KFT)

**ID:** SIM-FIN-005

## 1. Dependências

| Blocked By  | Blocks      |
| :---------- | :---------- |
| SIM-FIN-002 | SIM-FIN-006 |

## 2. Regras Transversais Aplicáveis

| ID       | Título                                     |
| :------- | :----------------------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação)             |
| RULE-005 | Validação de MCC de Transporte (4111/4789) |

## 3. Descrição

Como **Especialista em Mobilidade**, quero validar transações de transporte
(Crédito/Débito) por MCC.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Lista de MCCs permitidos (4111, 4789) validada.
- [ ] Regra de distinção (Bit 3 vs Bit 35) esclarecida.

### DoD Local (Definition of Done)

- [ ] Simulador processa corretamente fluxos MTT/KFT.
- [ ] MCCs inválidos são rejeitados com código específico.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Transporte):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                       |
| :------ | :------------ | :------ | :--------- | :---------- | :----------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)                |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Validar Tipo Conta)        |
| **18**  | **MCC**       | n 4     | M          | M           | **Echo** (Validar 4111/4789)         |
| **22**  | **POS Entry** | n 3     | M          | M           | **Echo** (Validar Contactless `07x`) |
| **35**  | **Track 2**   | z..37   | M          | -           | **Consume** (Validar Service Code)   |
| **39**  | Response Code | an 2    | -          | M           | **Generate**                         |
| **41**  | TID           | ans 8   | M          | M           | **Echo** (Timeout Rígido)            |
| **55**  | ICC Data      | b...    | C          | C           | **Echo**                             |

| Campo       | Descrição              |
| :---------- | :--------------------- |
| MCC (DE 18) | Merchant Category Code |

## 6. Diagramas

N/A

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Transação de Transporte Crédito Aprovada
  DADO que recebo 1200 com ProcCode Crédito
  E o Estabelecimento possui MCC de Transporte (4111 ou 4789)
  QUANDO processo a transação
  ENTÃO devo retornar "00"

Cenario: Transação de Transporte Débito com Saldo Insuficiente
  DADO que recebo 1200 com ProcCode Débito e valor ".51"
  E o Estabelecimento possui MCC de Transporte (4111 ou 4789)
  QUANDO processo a transação
  ENTÃO devo retornar "51"

Cenario: Rejeição por MCC Inválido
  DADO que o EC da transação possui MCC "5411" (Varejo)
  QUANDO processo a transação
  ENTÃO devo retornar erro de permissão com Response Code "57" (Transaction not permitted to cardholder)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Validação de Transporte (Lista Branca de MCCs: 4111,
  4789).
- [ ] [Test] Unitário: Validar Transação de Transporte com MCC 4111 (Sucesso).
- [ ] [Test] Unitário: Validar Transação de Transporte com MCC 4789 (Sucesso).
- [ ] [Test] Unitário: Validar Rejeição de MCC Varejo (5411) com Response 57.
- [ ] [Doc] Documentar Tabela de MCCs permitidos.
