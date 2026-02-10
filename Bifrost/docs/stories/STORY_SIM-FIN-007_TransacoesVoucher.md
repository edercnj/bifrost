# História: Transações de Voucher (Benefício)

**ID:** SIM-FIN-007

## 1. Dependências

| Blocked By  | Blocks |
| :---------- | :----- |
| SIM-FIN-002 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |

## 3. Descrição

Como **Analista**, quero processar Vouchers e retornar o saldo (DE 54).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Layout exato do campo DE 54 (Saldo) definido conforme
      a ISO (Currency Code + Amount + Sign).

### DoD Local (Definition of Done)

- [ ] Campo DE 54 formatado corretamente e presente apenas nas aprovações.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Voucher):**

| Bit     | Nome             | Formato | Req (1200) | Resp (1210) | Origem / Regra                     |
| :------ | :--------------- | :------ | :--------- | :---------- | :--------------------------------- |
| **MTI** | Message Type     | n 4     | M          | M           | **Generate** (`1210`)              |
| **3**   | Proc Code        | n 6     | M          | M           | **Echo** (Validar Produto Voucher) |
| **39**  | Response Code    | an 2    | -          | M           | **Generate**                       |
| **54**  | **Add. Amounts** | an...   | -          | C           | **Generate** (Saldo se Aprovada)   |

| Campo | Descrição                  |
| :---- | :------------------------- |
| DE 54 | Additional Amounts (Saldo) |

## 6. Diagramas

N/A

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Voucher Aprovado com Saldo
  DADO que recebo Voucher Aprovado
  ENTÃO devo incluir o campo DE 54 formatado na resposta

Cenario: Voucher Recusado sem Saldo
  DADO que recebo Voucher Recusado
  ENTÃO o campo DE 54 NÃO deve ser enviado
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Lógica de Voucher e Campo 54.
- [ ] [Test] Unitário: Validar presença e formato do DE 54 em Aprovação.
- [ ] [Test] Unitário: Validar ausência do DE 54 em Recusa.
- [ ] [Doc] Atualizar Dicionário de Dados (DE 54).
