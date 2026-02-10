# História: Venda Crédito Sub-Adquirente (1200)

**ID:** SIM-FIN-011

## 1. Dependências

| Blocked By               | Blocks |
| :----------------------- | :----- |
| SIM-FIN-003, SIM-FIN-010 | -      |

## 2. Regras Transversais Aplicáveis

| ID       | Título                         |
| :------- | :----------------------------- |
| RULE-001 | Regra dos Centavos (Aprovação) |
| RULE-002 | Regra de Timeout               |

## 3. Descrição

Como **Facilitador de Pagamentos**, quero processar vendas de crédito (à vista
ou parcelado) enviando dados do Sub-Adquirente.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Coexistência de dados de Parcelamento e Sub-Adquirente no DE 48 definida.

### DoD Local (Definition of Done)

- [ ] Transação de Crédito processada com sucesso contendo dados do Sub.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Crédito Sub-Adq):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                           |
| :------ | :------------ | :------ | :--------- | :---------- | :--------------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)                    |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Crédito)                       |
| **4**   | Amount        | n 12    | M          | M           | **Echo**                                 |
| **48**  | **Add. Data** | ans...  | M          | M           | **Echo** (Tags de Parcelamento + Tag 92) |

**Estrutura DE 48 (TLV Composta):**
Deve suportar múltiplas tags simultâneas.

| Tag    | Nome                  | Descrição                               |
| :----- | :-------------------- | :-------------------------------------- |
| **92** | **Sub-Acquirer Info** | Dados do Sub-Adquirente (ID, Nome, MCC) |
| **XX** | **Installment Info**  | Dados de Parcelamento (se houver)       |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant SubAcq
    participant Simulator

    SubAcq->>Simulator: 1200 (Credit + DE 48 [Tag 92 + Tag Installments])
    Simulator->>Simulator: Parse DE 48 (Multipart TLV)
    Simulator->>Simulator: Process Credit Logic
    alt Approved
        Simulator-->>SubAcq: 1210 (Response '00')
    else Parsing Error
        Simulator-->>SubAcq: 1210 (Response '30')
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Aprovação Crédito Parcelado com Sub-Adquirente
  DADO que recebo 1200 de Crédito
  E o DE 48 contém dados de Parcelamento
  E o DE 48 contém a Tag 92 (Sub-Adquirente)
  QUANDO processo a transação
  ENTÃO devo retornar "00" e preservar todas as tags do DE 48
```

## 8. Sub-tarefas

- [ ] [Dev] Evoluir Parser DE 48 para suportar múltiplas Tags TLV.
- [ ] [Test] Unitário: Validar Parsing de DE 48 com
      múltiplas tags (Parcelamento + Sub).
- [ ] [Test] Automatizado: Venda a Crédito Sub-Adquirente.
