# História: Venda Financeira Débito (1200)

**ID:** SIM-FIN-002

## 1. Dependências

| Blocked By               | Blocks                                                          |
| :----------------------- | :-------------------------------------------------------------- |
| SIM-FIN-000, SIM-FIN-001 | SIM-FIN-003, SIM-FIN-004, SIM-FIN-005, SIM-FIN-007, SIM-FIN-008 |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |
| RULE-002 | Regra de Timeout               |

## 3. Descrição

Como **Analista**, quero processar vendas de débito (1200) aplicando regras de
centavos e validação de timeout.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Regra dos Centavos (.00 vs .51) compreendida pelo time.
- [ ] Lista de TIDs que devem gerar timeout definida.

### DoD Local (Definition of Done)

- [ ] Transações 1200 persistidas corretamente.
- [ ] Timeout validado com teste de integração (>35s).
- [ ] Regras de Simulação publicadas na Wiki.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210):**

| Bit     | Nome            | Formato | Req (1200) | Resp (1210) | Origem / Regra                    |
| :------ | :-------------- | :------ | :--------- | :---------- | :-------------------------------- |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1210`)             |
| **2**   | PAN             | n..19   | M          | M           | **Echo**                          |
| **3**   | Processing Code | n 6     | M          | M           | **Echo** (Validar se é Débito)    |
| **4**   | Amount          | n 12    | M          | M           | **Echo** (Gatilho Regra Centavos) |
| **14**  | Expiration Date | n 4     | C          | -           | Validar data > hoje.              |
| **18**  | MCC             | n 4     | M          | M           | **Echo**                          |
| **37**  | RRN             | an 12   | -          | M           | **Generate** (Hash único)         |
| **38**  | Auth Code       | an 6    | -          | C           | **Generate** (Se Aprovado)        |
| **39**  | Response Code   | an 2    | -          | M           | **Generate** (Regra Centavos)     |
| **41**  | TID             | ans 8   | M          | M           | **Echo** (Chave Timeout)          |
| **55**  | ICC Data        | b...    | C          | C           | **Echo**                          |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Client
    participant Simulator

    Client->>Simulator: 1200 (Debit)
    Simulator->>Simulator: Check Timeout Rule
    Simulator->>Simulator: Apply Cents Logic
    alt Approved
        Simulator-->>Client: 1210 (Response '00')
    else Denied
        Simulator-->>Client: 1210 (Response '51')
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Aprovação de Débito (Regra Centavos)
  DADO que recebo uma transação 1200 de Débito
  E o valor (DE 4) termina em ".00"
  QUANDO processo a transação
  ENTÃO devo retornar Response Code (DE 39) "00" e Auth Code presente

Cenario: Saldo Insuficiente (Regra Centavos)
  DADO que recebo uma transação 1200 de Débito
  E o valor (DE 4) termina em ".51"
  QUANDO processo a transação
  ENTÃO o Response Code (DE 39) deve ser "51" e Auth Code ausente

Cenario: Simulação de Timeout
  DADO que o TID da transação está cadastrado na lista de TIMEOUT
  QUANDO recebo a mensagem 1200
  ENTÃO o sistema deve aguardar 35 segundos antes de processar/responder
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Lógica de Negócio Débito (Handler 1200).
- [ ] [Dev] Implementar Middleware de Timeout.
- [ ] [Test] Unitário/Auto: Validar Débito Aprovado.
- [ ] [Test] Unitário/Auto: Validar Débito Reprovado.
- [ ] [Test] Automatizado: Validar latência > 35s para Timeout.
- [ ] [Doc] Publicar Regras de Simulação.
