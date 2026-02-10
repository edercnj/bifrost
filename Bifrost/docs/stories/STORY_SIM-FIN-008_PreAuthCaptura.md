# História: Pré-Auth (1100) e Captura (1200)

**ID:** SIM-FIN-008

## 1. Dependências

| Blocked By  | Blocks |
| :---------- | :----- |
| SIM-FIN-002 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |

## 3. Descrição

Como **Analista**, quero suportar o fluxo de Autorização Inicial (1100) e
Captura (1200).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Máquina de Estados definida (Pending -> Captured).
- [ ] Regra de expiração de Pré-Auth (se houver) definida.

### DoD Local (Definition of Done)

- [ ] Fluxo completo de duas pernas (1100 + 1200) funcionando com sucesso.
- [ ] Tentativa de capturar transação inexistente retorna erro tratado.
- [ ] Fluxo documentado.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Resumido (1100 & 1200):**

| Msg      | Bit | Nome      | Origem / Regra                                       |
| :------- | :-- | :-------- | :--------------------------------------------------- |
| **1100** | 38  | Auth Code | **Generate** (Gera código único para reserva)        |
| **1100** | 39  | Resp Code | **Generate** ('00')                                  |
| **1200** | 38  | Auth Code | **Consume** (Deve dar match com o da 1100)           |
| **1200** | 39  | Resp Code | **Generate** ('00' se match, '21' se não encontrado) |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant Client
    participant Simulator

    Client->>Simulator: 1100 (Pre-Auth)
    Simulator->>Simulator: Generate Auth Code, Status=PENDING
    Simulator-->>Client: 1110 (Response '00')

    Client->>Simulator: 1200 (Capture)
    Simulator->>Simulator: Find Pre-Auth
    alt Found
        Simulator->>Simulator: Status=CAPTURED
        Simulator-->>Client: 1210 (Response '00')
    else Not Found
        Simulator-->>Client: 1210 (Response '21')
    end
```

_(Diagram inferred from Gherkin as none was explicitly provided in source but
text asked to "Support flow")_

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Pré-Autorização (1100) com Sucesso
  DADO que recebo 1100
  ENTÃO gero Auth Code, salvo como PENDING e retorno "00"

Cenario: Captura (1200) de Transação Pré-Autorizada
  DADO que recebo 1200 com Auth Code PENDING
  ENTÃO atualizo para CAPTURED e retorno "00"

Cenario: Captura de Transação Inexistente
  DADO que recebo 1200 com Auth Code desconhecido
  ENTÃO retorno "21" (Not Found)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Handler 1100 (Pré-Auth).
- [ ] [Dev] Implementar Lógica de Captura (Handler 1200 Extendido).
- [ ] [Test] Integração: Validar fluxo completo 1100 -> PENDING -> 1110.
- [ ] [Test] Integração: Validar Captura de transação PENDING -> CAPTURED.
- [ ] [Test] Unitário: Validar erro '21' ao capturar transação inexistente.
- [ ] [Doc] Documentar Fluxo de Captura.
