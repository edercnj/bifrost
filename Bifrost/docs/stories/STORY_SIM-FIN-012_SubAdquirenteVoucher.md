# História: Venda Voucher Sub-Adquirente (1200)

**ID:** SIM-FIN-012

## 1. Dependências

| Blocked By               | Blocks |
| :----------------------- | :----- |
| SIM-FIN-007, SIM-FIN-010 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |
| RULE-002 | Regra de Timeout               |

## 3. Descrição

Como **Facilitador de Pagamentos**, quero processar vendas de Voucher
(Alimentação/Refeição) enviando dados do Sub-Adquirente.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Regras de Voucher para Sub-Adquirente (ex: MCC específico de alimentação)
  validadas.

### DoD Local (Definition of Done)

- [ ] Transação de Voucher processada com dados de Sub-Adquirente.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Voucher Sub-Adq):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra        |
| :------ | :------------ | :------ | :--------- | :---------- | :-------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`) |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Voucher)    |
| **4**   | Amount        | n 12    | M          | M           | **Echo**              |
| **48**  | **Add. Data** | ans...  | M          | M           | **Echo** (Tag 92)     |

**Estrutura DE 48 (Tag 92):**
Identificador do Sub-Adquirente.

## 6. Diagramas

```mermaid
sequenceDiagram
    participant SubAcq
    participant Simulator

    SubAcq->>Simulator: 1200 (Voucher + DE 48.92)
    Simulator->>Simulator: Parse DE 48.92
    Simulator->>Simulator: Validate Voucher Rules
    alt Approved
        Simulator-->>SubAcq: 1210 (Response '00')
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Aprovação Voucher Sub-Adquirente
  DADO que recebo 1200 de Voucher
  E o DE 48 contém a Tag 92 com MCC de Alimentação/Refeição
  QUANDO processo a transação
  ENTÃO devo retornar "00"
```

## 8. Sub-tarefas

- [ ] [Dev] Validar Regras de Voucher com Sub-Adquirente.
- [ ] [Test] Automatizado: Venda Voucher Sub-Adquirente.
