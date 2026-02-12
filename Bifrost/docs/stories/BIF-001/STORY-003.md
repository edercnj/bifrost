# História: Venda Crédito e Parcelado (1200)

**ID:** STORY-003

## 1. Dependências

| Blocked By | Blocks |
| :--------- | :----- |
| STORY-002  | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                              |
| :------ | :---------------------------------- |
| RULE-01 | Regra dos Centavos (Authorizer Sim) |
| RULE-08 | Tratamento de Campos Privados (TLV) |

## 3. Descrição

Como **Analista de Qualidade**, quero processar transações de Venda a Crédito
(à vista e parcelado), garantindo o correto manuseio dos dados de parcelamento
no campo privado (DE 48), para validar fluxos de compra parcelada sem juros e
com juros no emissor.

A lógica de aprovação segue a mesma **Regra dos Centavos** do débito, mas a
estrutura da mensagem inclui campos adicionais obrigatórios para o crédito,
especificamente o DE 48 (Additional Data - Private), que carrega a quantidade
de parcelas.

### 3.1 Estrutura de Parcelamento (DE 48)

O campo 48 será tratado como um container **TLV (Tag-Length-Value)** ou
**Posicional**, dependendo do dialeto. Para este simulador, assumiremos um
formato simples de **String Posicional** para facilitar os testes:

**Formato Simples (exemplo):** `II00`

- Pos 1-2: Número de parcelas (ex: `01`, `12`).
- Pos 3-4: Tipo de parcelamento (`00`=Sem Juros, `01`=Com Juros).

O simulador deve:

1.  Receber o DE 48.
2.  Validar se o formato está consistente (opcional).
3.  **Ecoar** o DE 48 na resposta (1210) para confirmar o parcelamento.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Estrutura exata do DE 48 definida (ou assumida padrão simples).
- [ ] Processing Codes de Crédito definidos (se diferente de Débito, geralmente
      diferencia-se pelo Account Type ou no DE 3).

### DoD Local (Definition of Done)

- [ ] Handler 1200 estendido para suportar fluxo de Crédito.
- [ ] Parsing e Echo do DE 48 implementado.
- [ ] Validação de "Parcelado" no comprovante (simulado via log).

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Crédito):**

As diferenças principais para o Débito estão destacadas.

| Bit     | Nome            | Formato | Req (1200) | Resp (1210) | Origem / Regra                                      |
| :------ | :-------------- | :------ | :--------- | :---------- | :-------------------------------------------------- |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1210`)                               |
| **3**   | Processing Code | n 6     | M          | M           | **Echo** (Geralmente `003000` para Crédito)         |
| **4**   | Amount          | n 12    | M          | M           | **Echo** (Regra dos Centavos)                       |
| **38**  | Auth Code       | an 6    | -          | C           | **Generate** (Se Aprovado)                          |
| **39**  | Response Code   | an 2    | -          | M           | **Generate**                                        |
| **48**  | **Add. Data**   | ans...  | **C**      | **C**       | **Echo** (Dados Parcelamento - Mandatório se Parc.) |
| **49**  | Currency Code   | n 3     | M          | M           | **Echo**                                            |

**Estrutura do DE 48 (Simulação):**

| Posição | Nome              | Tamanho | Exemplo |
| :------ | :---------------- | :------ | :------ |
| 1-2     | Qtd Parcelas      | 2       | `12`    |
| 3-4     | Tipo Parcelamento | 2       | `02`    |

## 6. Diagramas

### 6.1 Fluxo de Venda Parcelada

```mermaid
sequenceDiagram
    participant POS
    participant Simulator

    POS->>Simulator: 1200 (Credit) [DE48="1202"]

    Simulator->>Simulator: Parse DE 48
    Note right of Simulator: 12 Parcelas, Tipo 02

    Simulator->>Simulator: Apply Cents Rule (DE 4)

    alt Approved
        Simulator-->>POS: 1210 (RC 00) [DE48="1202"]
    else Denied
        Simulator-->>POS: 1210 (RC 51)
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Crédito Parcelado Aprovado (12x)
  DADO uma transação 1200 de Crédito
  E o valor termina em ".00"
  E o campo DE 48 contém "1202" (12 parcelas)
  QUANDO processada
  ENTÃO deve retornar Response Code "00"
  E o campo DE 48 deve ser retornado idêntico na resposta
  Para confirmar que o parcelamento foi aceito

Cenario: Crédito à Vista Aprovado
  DADO uma transação 1200 de Crédito
  E o campo DE 48 está ausente ou contém "0100" (1 parcela)
  QUANDO processada
  ENTÃO deve retornar Response Code "00"

Cenario: Erro na Regra de Centavos (Crédito)
  DADO uma transação 1200 de Crédito com valor ".51"
  QUANDO processada
  ENTÃO deve retornar Response Code "51"
```

## 8. Sub-tarefas

- [ ] [Dev] Adicionar gestão de campo opcional DE 48 no `GenericHandler` ou específico.
- [ ] [Test] Unitário: Validar presença/ausência de DE 48.
- [ ] [Test] Integração: Transação parcelada (verificar se DE 48 volta no response).
