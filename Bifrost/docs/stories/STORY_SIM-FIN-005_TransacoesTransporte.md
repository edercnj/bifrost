# História: Transações de Transporte (MTT/KFT)

**ID:** SIM-FIN-005

## 1. Dependências

| Blocked By  | Blocks      |
| :---------- | :---------- |
| SIM-FIN-002 | SIM-FIN-006 |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |

## 3. Descrição

Como **Especialista em Mobilidade**, quero validar transações de transporte (Crédito/Débito) por MCC.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Lista de MCCs permitidos (4111, 4789) validada.
- [ ] Regra de distinção (Bit 3 vs Bit 35) esclarecida.

### DoD Local (Definition of Done)

- [ ] Simulador processa corretamente fluxos MTT/KFT.
- [ ] MCCs inválidos são rejeitados com código específico.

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
  DADO que recebo 1200 com MCC Transporte e ProcCode Crédito
  QUANDO processo a transação
  ENTÃO devo retornar "00"

Cenario: Transação de Transporte Débito com Saldo Insuficiente
  DADO que recebo 1200 com MCC Transporte e ProcCode Débito e valor ".51"
  QUANDO processo a transação
  ENTÃO devo retornar "51"

Cenario: Rejeição por MCC Inválido
  DADO que a configuração espera Transporte Estrito e recebo MCC Varejo
  QUANDO processo a transação
  ENTÃO devo retornar erro de permissão ("57"/"58")
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Validação de Transporte (MCC e Modalidade).
- [ ] [Test] Unitário: Validar Transação de Transporte Crédito Aprovada.
- [ ] [Test] Unitário: Validar Transação de Transporte Débito com Saldo Insuficiente.
- [ ] [Test] Unitário: Validar Rejeição de MCC não-transporte.
- [ ] [Doc] Documentar MCCs e Modalidades.
