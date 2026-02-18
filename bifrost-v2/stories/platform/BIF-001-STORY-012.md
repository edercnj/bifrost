# História: Venda Voucher Sub-Adquirente (1200)

**ID:** STORY-012

## 1. Dependências

| Blocked By           | Blocks |
| :------------------- | :----- |
| STORY-007, STORY-010 | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                         |
| :------ | :----------------------------- |
| RULE-01 | Regra dos Centavos (Aprovação) |
| RULE-16 | Validação de MCC Alimentação   |

## 3. Descrição

Como **Facilitador de Pagamentos**, quero processar vendas de Voucher (Alimentação/
Refeição) para meus lojistas, enviando os dados do Sub-Merchant (Tag 92).

O ponto crítico aqui é a validação do MCC do Sub-Merchant.

- Se for **Voucher Alimentação**, o MCC do Sub-Merchant deve ser `5411` (Mercado).
- Se for **Voucher Refeição**, o MCC do Sub-Merchant deve ser `5812` (Restaurante).

O simulador deve validar o MCC dentro da Tag 92 contra o Produto (Account Type 60)
para garantir a conformidade (PAT).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Matriz de MCC x Produto Voucher definida.

### DoD Local (Definition of Done)

- [ ] Validação cruzada (MCC da Tag 92 vs Tipo de Voucher) implementada.
- [ ] Retorno de saldo (DE 54) funcionando para Sub-Adquirente.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Voucher Sub):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                    |
| :------ | :------------ | :------ | :--------- | :---------- | :-------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)             |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Account Type `60`)      |
| **48**  | **Add. Data** | ans...  | M          | M           | **Echo** (Tag 92 com MCC correto) |
| **54**  | **Balance**   | ans...  | -          | C           | **Generate** (Saldo se Aprovada)  |

## 6. Diagramas

### 6.1 Fluxo de Validação PAT

```mermaid
flowchart TD
    Req[Request 1200 Voucher] --> ParseTag92[Parse Tag 92]
    ParseTag92 --> GetMCC[Get Sub-Merchant MCC]
    GetMCC --> CheckType{Tipo Voucher?}

    CheckType -- Alimentação --> CheckFood{MCC Mercado?}
    CheckType -- Refeição --> CheckMeal{MCC Restaurante?}

    CheckFood -- Sim --> Approve
    CheckFood -- Não --> Deny[Response 57]

    CheckMeal -- Sim --> Approve
    CheckMeal -- Não --> Deny
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Voucher Alimentação em Mercado (Sucesso)
  DADO Transação Voucher Alimentação
  E Tag 92 informa MCC "5411" (Mercado)
  QUANDO processada
  ENTÃO deve aprovar e retornar Saldo (DE 54)

Cenario: Voucher Refeição em Mercado (Erro PAT)
  DADO Transação Voucher Refeição
  E Tag 92 informa MCC "5411" (Mercado)
  QUANDO processada
  ENTÃO deve rejeitar com "57" (Transaction not permitted)

Cenario: Voucher Refeição em Restaurante (Sucesso)
  DADO Transação Voucher Refeição
  E Tag 92 informa MCC "5812" (Restaurante)
  QUANDO processada
  ENTÃO deve aprovar
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Validator de MCC x Voucher Type.
- [ ] [Test] Unitário: Validar matriz de rejeição PAT.
