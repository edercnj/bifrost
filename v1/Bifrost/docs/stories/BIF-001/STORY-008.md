# História: Pré-Auth (1100) e Captura (1200)

**ID:** STORY-008

## 1. Dependências

| Blocked By | Blocks |
| :--------- | :----- |
| STORY-002  | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                         |
| :------ | :----------------------------- |
| RULE-01 | Regra dos Centavos (Aprovação) |
| RULE-13 | Ciclo de Vida de Autorização   |

## 3. Descrição

Como **HOSP (Hotelaria e Serviços)**, quero suportar o fluxo de **Pré-Autorização
(1100)** seguida de **Captura (1200)** (Sales Completion), permitindo que hotéis
e locadoras reservem fundos no cartão do cliente e confirmem o valor final apenas
no checkout.

O simulador deve manter o estado das transações. Uma captura só pode ocorrer
se houver uma pré-autorização "Pending" correspondente.

### 3.1 Ciclo de Vida (State Machine)

1. **Authorization Request (1100):** Cliente solicita reserva. Simulador aprova
   e gera `Auth Code`. Estado: `PENDING`.
2. **Financial Transaction Advice/Request (1200/1220):** Cliente confirma valor final.
   Simulador busca pela transação original (via Auth Code/RRN). Estado: `CAPTURED`.

Se o `Auth Code` da captura não existir ou já tiver sido capturado, o simulador
deve rejeitar.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Chave de correlação definida (Auth Code + RRN ou só Auth Code).
- [ ] Comportamento para captura parcial definido (Aceitar valor <= Auth).

### DoD Local (Definition of Done)

- [ ] Handler 1100 implementado (Gera estado PENDING).
- [ ] Handler 1200 adaptado para verificar estado se for Captura.
- [ ] Persistência de Estado (PENDING -> CAPTURED).
- [ ] Rejeição de captura duplicada.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**1100 - Authorization Request:**

| Bit | Req (1100) | Resp (1110)   | Regra                         |
| :-- | :--------- | :------------ | :---------------------------- |
| MTI | `1100`     | `1110`        | -                             |
| 38  | -          | **Generated** | Gera Auth Code (ex: `A1B2C3`) |
| 39  | -          | `00`          | Reserva Aprovada              |

**1200 - Capture (Sales Completion):**

| Bit | Req (1200)    | Resp (1210) | Regra                            |
| :-- | :------------ | :---------- | :------------------------------- |
| MTI | `1200`        | `1210`      | -                                |
| 38  | **Mandatory** | **Echo**    | Deve ser igual ao gerado no 1110 |
| 90  | Optional      | Optional    | Referência à original            |

## 6. Diagramas

### 6.1 Fluxo Hotelaria

```mermaid
sequenceDiagram
    participant Hotel
    participant Simulator
    participant DB

    Hotel->>Simulator: 1100 (Estimate: 500.00)
    Simulator->>Simulator: Generate Auth "AUTH01"
    Simulator->>DB: Insert (Status=PENDING, Auth="AUTH01")
    Simulator-->>Hotel: 1110 (Approved, Auth="AUTH01")

    Note over Hotel: 3 dias depois...

    Hotel->>Simulator: 1200 (Final: 450.00, Auth="AUTH01")
    Simulator->>DB: Select where Auth="AUTH01" AND Status=PENDING

    alt Found
        Simulator->>DB: Update Status=CAPTURED
        Simulator-->>Hotel: 1210 (Approved "00")
    else Not Found / Already Captured
        Simulator-->>Hotel: 1210 (Denied "21" - Unable to Locate)
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Pré-Autorização com Sucesso
  DADO que recebo 1100 com valor "500.00"
  QUANDO aprovada
  ENTÃO devo retornar Auth Code gerado
  E a transação deve ficar com status "PENDING" no banco

Cenario: Captura de Transação Pendente
  DADO que existe uma transação PENDING com Auth Code "XYZ123"
  QUANDO recebo 1200 informando Auth Code "XYZ123"
  ENTÃO devo aprovar a captura com "00"
  E atualizar o status para "CAPTURED"

Cenario: Captura de Transação Inexistente
  DADO que recebo 1200 com Auth Code "999999"
  E não existe registro desse código
  ENTÃO devo recusar com response "25" (Record Not Found) ou "21"
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Handler 1100 (Authorization).
- [ ] [Dev] Implementar lógica de correlação na Captura (1200).
- [ ] [Test] Integração: Fluxo feliz (1100 -> 1200).
- [ ] [Test] Unitário: Tentativa de Captura sem Pré-Auth.
- [ ] [Test] Unitário: Tentativa de Dupla Captura.
