# História: Venda Débito Sub-Adquirente (1200)

**ID:** SIM-FIN-010

## 1. Dependências

| Blocked By  | Blocks |
| :---------- | :----- |
| SIM-FIN-002 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |
| RULE-002 | Regra de Timeout               |

## 3. Descrição

Como **Facilitador de Pagamentos (Sub-Adquirente)**, quero processar vendas de
débito enviando meus dados identificadores no campo DE 48 (Tag 92).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Estrutura TLV da Tag 92 validada.

### DoD Local (Definition of Done)

- [ ] Transação aprovada ecoando dados do Sub-Adquirente.
- [ ] Validação de formato dos sub-campos (01, 02, 03).

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Débito Sub-Adq):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra           |
| :------ | :------------ | :------ | :--------- | :---------- | :----------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)    |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Débito)        |
| **4**   | Amount        | n 12    | M          | M           | **Echo**                 |
| **39**  | Response Code | an 2    | -          | M           | **Generate**             |
| **48**  | **Add. Data** | ans...  | M          | M           | **Echo** (Contém Tag 92) |

**Estrutura DE 48 (TLV):**

| Tag    | Nome                  | Formato   | Descrição                          |
| :----- | :-------------------- | :-------- | :--------------------------------- |
| **92** | **Sub-Acquirer Info** | Container | Dados do Sub-Adquirente            |
| .01    | Sub-Acquirer ID       | n 15      | Identificador do Sub (CNPJ/Código) |
| .02    | Sub-Acquirer Name     | an 20     | Nome Comercial do Sub              |
| .03    | Sub-Acquirer MCC      | n 4       | MCC do Sub-Adquirente              |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant SubAcq
    participant Simulator

    SubAcq->>Simulator: 1200 (Debit + DE 48.92)
    Simulator->>Simulator: Parse DE 48.92 (Sub info)
    Simulator->>Simulator: Process Debit Logic
    alt Approved
        Simulator-->>SubAcq: 1210 (Response '00' + Echo DE 48.92)
    else Invalid Format
        Simulator-->>SubAcq: 1210 (Response '30' - Format Error)
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Aprovação Débito Sub-Adquirente
  DADO que recebo 1200 de Débito
  E o campo DE 48 contém a Tag 92 com ID, Nome e MCC válidos
  QUANDO processo a transação
  ENTÃO devo retornar "00" e ecoar os dados do Sub-Adquirente

Cenario: Rejeição por Formato Inválido
  DADO que recebo 1200 de Débito com DE 48 mal formado (sem Tag 92)
  QUANDO processo a transação
  ENTÃO devo retornar "30" (Format Error)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Parser para DE 48 Tag 92 (TLV).
- [ ] [Test] Unitário: Validar Parsing correto de Sub-Acquirer ID/Name/MCC.
- [ ] [Test] Automatizado: Envio de Débito com Sub-Adquirente (Sucesso).
- [ ] [Test] Automatizado: Envio de Débito sem Tag 92 (Falha ou Default
  behavior).
