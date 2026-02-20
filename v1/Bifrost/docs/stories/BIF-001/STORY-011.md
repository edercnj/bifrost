# História: Venda Crédito Sub-Adquirente (1200)

**ID:** STORY-011

## 1. Dependências

| Blocked By           | Blocks |
| :------------------- | :----- |
| STORY-003, STORY-010 | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                              |
| :------ | :---------------------------------- |
| RULE-01 | Regra dos Centavos (Aprovação)      |
| RULE-08 | Tratamento de Campos Privados (TLV) |

## 3. Descrição

Como **Facilitador de Pagamentos**, quero processar vendas de crédito (Sub-Adquirente),
suportando simultaneamente os dados de **Parcelamento** e **Identificação do Lojista**
no mesmo campo (DE 48).

Este cenário é complexo pois exige que o parser do campo 48 suporte múltiplas tags
TLV coexistindo no mesmo payload, sem que uma sobrescreva a outra.

### 3.1 Coexistência de Tags

O DE 48 deve conter:

- **Tag 92:** Dados do Sub-Adquirente (ID/Nome/MCC).
- **Tag 01 (Exemplo):** Dados de Parcelamento (Qtd Parcelas).

O simulador deve ler todas as tags, processar a lógica de crédito (parcelado ou não)
e registrar o Sub-Merchant.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Especificação de tags concorrentes definida (ordem não importa).

### DoD Local (Definition of Done)

- [ ] Handler capaz de ler Tag 92 e Tag Parcelamento na mesma mensagem.
- [ ] Echo de todas as tags na resposta.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Crédito Sub):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                |
| :------ | :------------ | :------ | :--------- | :---------- | :---------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)         |
| **48**  | **Add. Data** | ans...  | M          | M           | **Echo** (Tags 92 + Tag Parc) |

**Exemplo Payload DE 48:**
`921C...(SubInfo)...010212...(12 Parcelas)`

## 6. Diagramas

### 6.1 Fluxo Multi-Tag

```mermaid
sequenceDiagram
    participant SubAcq
    participant Simulator

    SubAcq->>Simulator: 1200 (Credit) [DE48 = Tag92 + Tag01]

    Simulator->>Simulator: Parse TLV List
    Simulator->>Simulator: Found Tag 92 -> Set Merchant Context
    Simulator->>Simulator: Found Tag 01 -> Set Installment Context

    Simulator->>Simulator: Apply Credit Rules

    Simulator-->>SubAcq: 1210 (Response '00') [Echo DE 48]
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Crédito Parcelado Sub-Adquirente
  DADO que recebo 1200 de Crédito
  E o DE 48 contém Tag 92 (Lojista) e Tag 01 (12 Parcelas)
  QUANDO processo a transação
  ENTÃO deve aprovar "00"
  E registrar corretamente o parcelamento E o lojista
  E retornar ambas as tags no DE 48 da resposta
```

## 8. Sub-tarefas

- [ ] [Dev] Testar parser TLV com múltiplas tags concatenadas.
- [ ] [Test] Automatizado: Envio de payload misto (92 + 01).
