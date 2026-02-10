# História: Venda Crédito e Parcelado (1200)

**ID:** SIM-FIN-003

## 1. Dependências

| Blocked By  | Blocks |
| :---------- | :----- |
| SIM-FIN-002 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |

## 3. Descrição

Como **Analista**, quero processar vendas de Crédito, garantindo o eco dos dados
de parcelamento (DE 48).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Estrutura interna do DE 48 (TLV ou String fixa) especificada.

### DoD Local (Definition of Done)

- [ ] Campo DE 48 sendo retornado integralmente na resposta 1210.
- [ ] Estrutura DE 48 documentada.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Crédito):**

| Bit     | Nome            | Formato | Req (1200) | Resp (1210) | Origem / Regra                |
| :------ | :-------------- | :------ | :--------- | :---------- | :---------------------------- |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1210`)         |
| **3**   | Processing Code | n 6     | M          | M           | **Echo** (Validar Crédito)    |
| **4**   | Amount          | n 12    | M          | M           | **Echo** (Regra Centavos)     |
| **38**  | Auth Code       | an 6    | -          | C           | **Generate** (Se Aprovado)    |
| **39**  | Response Code   | an 2    | -          | M           | **Generate**                  |
| **48**  | **Add. Data**   | ans...  | C          | C           | **Echo** (Dados Parcelamento) |

| Campo | Descrição                |
| :---- | :----------------------- |
| DE 48 | Adicional Data - Private |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Client
    participant Simulator

    Client->>Simulator: 1200 (Credit - Installments)
    Simulator->>Simulator: Check Timeout Rule
    Simulator->>Simulator: Apply Cents Logic
    Simulator->>Simulator: Parse DE 48 (Installment Data)
    alt Approved
        Simulator-->>Client: 1210 (Response '00' + DE 48 Echo)
    else Denied
        Simulator-->>Client: 1210 (Response '51')
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Venda Crédito Parcelado Aprovada
  DADO que recebo uma transação 1200 de Crédito
  E o campo DE 48 contém a estrutura de parcelamento
  E o valor termina em ".00"
  QUANDO processo a aprovação
  ENTÃO devo retornar "00" e ecoar o campo DE 48 idêntico na resposta

Cenario: Venda Crédito Recusada
  DADO que recebo uma transação 1200 de Crédito
  E o valor termina em ".51"
  QUANDO processo a transação
  ENTÃO devo retornar o código "51"
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Suporte a Crédito e Campo DE 48.
- [ ] [Test] Unitário: Validar Venda Crédito Parcelado Aprovada com Echo de DE
  48.
- [ ] [Test] Unitário: Validar Venda Crédito Recusada.
- [ ] [Doc] Documentar Estrutura DE 48.
