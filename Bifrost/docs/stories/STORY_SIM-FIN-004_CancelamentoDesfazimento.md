# História: Cancelamento e Desfazimento (1420)

**ID:** SIM-FIN-004

## 1. Dependências

| Blocked By  | Blocks |
| :---------- | :----- |
| SIM-FIN-002 | -      |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **Suporte**, quero desfazer transações anteriores (Reversal).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Lógica de Chave de Busca (Primary Key) definida: (STAN + Data + TID).

### DoD Local (Definition of Done)

- [ ] Transações revertidas atualizam o status no Banco de Dados.
- [ ] Testes de regressão garantem que transações não encontradas retornam '25'.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1420 -> 1430):**

| Bit     | Nome           | Formato | Req (1420) | Resp (1430) | Origem / Regra              |
| :------ | :------------- | :------ | :--------- | :---------- | :-------------------------- |
| **MTI** | Message Type   | n 4     | M          | M           | **Generate** (`1430`)       |
| **4**   | Amount         | n 12    | M          | M           | **Echo**                    |
| **39**  | Response Code  | an 2    | -          | M           | **Generate** ('00' ou '25') |
| **90**  | **Orig. Data** | n 42    | M          | M           | **Echo** (Chave de Busca)   |

## 6. Diagramas

N/A

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Desfazimento (Reversal) com Sucesso
  DADO que recebo uma mensagem 1420 com DE 90 correspondente a uma transação original
  QUANDO processo a reversão
  ENTÃO devo atualizar o status original para "REVERSED" e responder "00"

Cenario: Tentativa de Desfazimento de Transação Inexistente
  DADO que recebo uma mensagem 1420 e o DE 90 não é encontrado
  QUANDO processo a reversão
  ENTÃO devo responder "25" (Unable to Locate Record)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Handler 1420 e Lógica de Reconciliação.
- [ ] [Test] Integração: Criar transação original, enviar Reversal e validar
  Sucesso.
- [ ] [Test] Unitário: Enviar Reversal randômico e validar Response 25.
- [ ] [Doc] Atualizar Especificação de Reversal.
