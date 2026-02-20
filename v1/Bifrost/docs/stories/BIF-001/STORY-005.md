# História: Transações de Transporte (MTT/KFT)

**ID:** STORY-005

## 1. Dependências

| Blocked By | Blocks    |
| :--------- | :-------- |
| STORY-002  | STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                                     |
| :------ | :----------------------------------------- |
| RULE-01 | Regra dos Centavos (Aprovação)             |
| RULE-10 | Validação de MCC de Transporte (4111/4789) |

## 3. Descrição

Como **Especialista em Mobilidade**, quero que o simulador processe transações
específicas do setor de transporte público (Mass Transit Transaction - MTT) e
tarifas conhecidas (Known Fare Transaction - KFT), validando se o estabelecimento
(Merchant) está habilitado para este tipo de operação.

Transações de transporte possuem características críticas:

1.  **Alta velocidade:** Geralmente são Contactless (`07x`) e Offline ou Online Rápido.
2.  **Segurança:** Restritas a MCCs específicos para evitar fraudes em validadores.
3.  **Fluxo de Débito/Crédito:** Podem ocorrer em ambas as modalidades.

O simulador deve rejeitar transações com MCCs de varejo comum se o terminal estiver
configurado como validador de trânsito, ou aceitar apenas MCCs específicos (4111/4789)
para garantir a conformidade com as bandeiras (Visa/Mastercard Transit Rules).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Lista de MCCs de Transporte permitidos definida (4111, 4789).
- [ ] Códigos de resposta para MCC inválido definidos (`57` ou `58`).

### DoD Local (Definition of Done)

- [ ] Handler 1200 validando lista de MCCs (Allowlist).
- [ ] Transações com MCC 4111/4789 aprovadas (respeitando regra dos centavos).
- [ ] Transações com MCC inválido rejeitadas (Response 57).

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Transporte):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                                       |
| :------ | :------------ | :------ | :--------- | :---------- | :--------------------------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)                                |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Validar Tipo `00`)                         |
| **4**   | Amount        | n 12    | M          | M           | **Echo** (Regra dos Centavos)                        |
| **18**  | **MCC**       | n 4     | M          | M           | **Echo** (Validar `4111` ou `4789`)                  |
| **22**  | POS Entry     | n 3     | M          | M           | **Echo** (Geralmente `071` - Contactless)            |
| **39**  | Response Code | an 2    | -          | M           | **Generate** (`57` se MCC inválido, senão Regra Cnt) |
| **41**  | TID           | ans 8   | M          | M           | **Echo**                                             |
| **42**  | MID           | ans 15  | M          | M           | **Echo**                                             |

**Tabela de MCCs Permitidos (Transporte):**

| MCC  | Descrição                     |
| :--- | :---------------------------- |
| 4111 | Local Commuter Transport      |
| 4789 | Transportation Services n.e.c |

## 6. Diagramas

### 6.1 Lógica de Validação MCC

```mermaid
flowchart TD
    Start["Request 1200"] --> CheckMCC{"MCC válido? (4111/4789)"}
    CheckMCC -- Não --> Deny["Negar Response '57'"]
    CheckMCC -- Sim --> CheckCents{"Regra Centavos?"}
    CheckCents -- .00 --> Approve["Aprovar '00'"]
    CheckCents -- .51 --> DenyFund["Negar '51'"]
    Approve --> Pack["Pack 1210"]
    Deny --> Pack
    DenyFund --> Pack
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Transação de Transporte Válida (MCC 4111)
  DADO que recebo uma transação 1200
  E o MCC (DE 18) é "4111"
  E o valor termina em ".00"
  QUANDO processo a transação
  ENTÃO deve retornar Response Code "00"
  E a transação deve ser classificada como Transporte

Cenario: Transação de Transporte Válida (MCC 4789)
  DADO que recebo uma transação 1200
  E o MCC (DE 18) é "4789"
  E o valor termina em ".00"
  QUANDO processo a transação
  ENTÃO deve retornar Response Code "00"

Cenario: Rejeição por MCC Inválido (Varejo em Validador)
  DADO que o simulador está configurado para perfil Transporte
  E recebo uma transação 1200 com MCC "5411" (Supermercado)
  QUANDO processo a transação
  ENTÃO deve rejeitar com Response Code "57" (Transaction not permitted to cardholder)
  Para impedir uso indevido do terminal

Cenario: Transporte com Saldo Insuficiente
  DADO que recebo uma transação 1200 com MCC "4111"
  MAS o valor termina em ".51"
  QUANDO processo a transação
  ENTÃO deve rejeitar com Response Code "51" (Insufficient Funds)
```

## 8. Sub-tarefas

- [ ] [Dev] Criar enum/lista de MCCs de Transporte.
- [ ] [Dev] Implementar validador de MCC no Handler 1200.
- [ ] [Test] Unitário: Testar lista branca de MCCs.
- [ ] [Test] Unitário: Validar código de resposta 57 para MCC não autorizado.
- [ ] [Doc] Publicar lista de MCCs suportados na Wiki.
