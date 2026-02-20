# História: Recuperação de Débito em Transporte (Debit Recovery)

**ID:** STORY-006

## 1. Dependências

| Blocked By | Blocks |
| :--------- | :----- |
| STORY-005  | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                                     |
| :------ | :----------------------------------------- |
| RULE-10 | Validação de MCC de Transporte (4111/4789) |
| RULE-11 | Regra de Centavos para Recovery (.8x)      |

## 3. Descrição

Como **Operador de Transporte**, quero processar transações de **Recuperação de
Débito (Debt Recovery)** para liquidar dívidas de viagens anteriores onde o
cartão foi negado (Deny List), permitindo que o usuário volte a utilizar o sistema.

A recuperação de débito ocorre geralmente quando um cartão que estava bloqueado
no sistema de bilhetagem (por falta de saldo anterior) é reapresentado. O validador
envia uma transação online forçada para tentar cobrar o valor pendente.

O simulador deve reconhecer esses cenários através de valores de centavos específicos
(série `.80`), simulando o sucesso ou falha da recuperação da dívida.

### 3.1 Regra de Centavos para Recovery (RULE-11)

| Final (Centavos) | Resposta (DE 39) | Ação de Negócio                |
| :--------------- | :--------------- | :----------------------------- |
| `.80`            | `00`             | Dívida Total Recuperada        |
| `.81`            | `00`             | Dívida Parcialmente Recuperada |
| `.85`            | `51`             | Saldo ainda insuficiente       |

**Nota sobre Recuperação Parcial (.81):**
Nesse cenário, o Emissor cobra o que é possível. A resposta `1210` deve retornar
no DE 4 (Amount) um valor **menor** que o solicitado no `1200`, indicando que
apenas uma parte foi liquidada.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Matriz de decisão de centavos (.8x) aprovada.
- [ ] Comportamento de Partial Approval (alteração do DE 4) definido.

### DoD Local (Definition of Done)

- [ ] Lógica de Recovery implementada.
- [ ] Suporte a Partial Approval (modificação do DE 4 no response) implementado.
- [ ] Persistência do valor original vs valor aprovado.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Recovery):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                                  |
| :------ | :------------ | :------ | :--------- | :---------- | :---------------------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)                           |
| **4**   | **Amount**    | n 12    | M          | M           | **Modify** (Se final .81, retornar valor menor) |
| **18**  | MCC           | n 4     | M          | M           | **Echo** (4111/4789)                            |
| **39**  | Response Code | an 2    | -          | M           | **Generate** (00 ou 51 conf. centavos)          |

## 6. Diagramas

### 6.1 Fluxo de Partial Recovery

```mermaid
sequenceDiagram
    participant Validator
    participant Simulator

    Validator->>Simulator: 1200 [Amount=100.81]

    Simulator->>Simulator: Detect Recovery (.81)
    Simulator->>Simulator: Calculate Partial (e.g. 50%)

    Simulator-->>Validator: 1210 [Amount=50.00, RC=00]

    Note right of Validator: Validador abate 50.00 da dívida
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Recuperação Total com Sucesso
  DADO uma transação de recovery com valor "25.80"
  QUANDO processada
  ENTÃO deve retornar Response Code "00"
  E o valor (DE 4) na resposta deve ser "25.80" (Integral)

Cenario: Recuperação Parcial
  DADO uma transação de recovery com valor "100.81"
  QUANDO processada
  ENTÃO deve retornar Response Code "00"
  E o valor (DE 4) na resposta deve ser menor que "100.81" (ex: "50.00")
  Indicando que apenas parte da dívida foi paga

Cenario: Recuperação Falha (Ainda sem saldo)
  DADO uma transação de recovery com valor "10.85"
  QUANDO processada
  ENTÃO deve retornar Response Code "51" (Insufficient Funds)
  E a dívida permanece pendente no validador
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar lógica de detecção de Recovery (sufixo .8x).
- [ ] [Dev] Implementar lógica de alteração do DE 4 para Partial Approval.
- [ ] [Test] Unitário: Validar cálculo de Partial Approval.
- [ ] [Test] Integração: Fluxo completo de Recovery Total e Parcial.
