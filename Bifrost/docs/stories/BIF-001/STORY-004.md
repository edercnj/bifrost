# História: Cancelamento e Desfazimento (1420)

**ID:** STORY-004

## 1. Dependências

| Blocked By | Blocks |
| :--------- | :----- |
| STORY-002  | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                 |
| :------ | :--------------------- |
| RULE-09 | Reconciliação Original |

## 3. Descrição

Como **Analista de Suporte**, quero processar mensagens de **Reversal (1420)**
para desfazer transações que sofreram timeout ou foram canceladas pelo usuário,
garantindo a integridade financeira do simulador (estorno do valor).

O fluxo de Reversal é crítico. Ele ocorre quando o terminal envia uma transação,
não recebe resposta (Timeout) e, consequentemente, envia um desfazimento automático.
O simulador deve ser capaz de:

1.  Receber o 1420.
2.  Extrair a chave da transação original do campo **DE 90 (Original Data Elements)**.
3.  Localizar a transação no banco de dados.
4.  Marcar a transação como "Estornada/Reversada".
5.  Responder com 1430.

### 3.1 Estrutura do DE 90 (Original Data Elements)

O DE 90 é composto por 42 dígitos numéricos que identificam a transação original:

| Posição | Nome           | Tamanho | Exemplo       |
| :------ | :------------- | :------ | :------------ |
| 1-4     | Original MTI   | 4       | `1200`        |
| 5-10    | Original STAN  | 6       | `123456`      |
| 11-20   | Original Date  | 10      | `0225103000`  |
| 21-31   | Original AcqID | 11      | `00000099999` |
| 32-42   | Original FwdID | 11      | `00000099999` |

A chave de busca primária deve ser **Original STAN + Original Date (MMDDhhmmss) + Terminal ID**.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Estrutura do DE 90 validada.
- [ ] Estratégia de busca no banco (Query performance) definida.

### DoD Local (Definition of Done)

- [ ] Handler 1420 implementado.
- [ ] Parser do DE 90 implementado.
- [ ] Query de busca por STAN+Date funcional.
- [ ] Update de status da transação original implementado.
- [ ] Retorno `25` (Record Not Found) se não achar a original.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1420 -> 1430):**

| Bit     | Nome           | Formato | Req (1420) | Resp (1430) | Origem / Regra               |
| :------ | :------------- | :------ | :--------- | :---------- | :--------------------------- |
| **MTI** | Message Type   | n 4     | M          | M           | **Generate** (`1430`)        |
| **2**   | PAN            | n..19   | M          | M           | **Echo**                     |
| **4**   | Amount         | n 12    | M          | M           | **Echo**                     |
| **11**  | STAN           | n 6     | M          | M           | **Echo** (Novo STAN do 1420) |
| **39**  | Response Code  | an 2    | -          | M           | **Generate** (`00` ou `25`)  |
| **90**  | **Orig. Data** | n 42    | M          | M           | **Echo** (Chave de Busca)    |

## 6. Diagramas

### 6.1 Fluxo de Desfazimento

```mermaid
sequenceDiagram
    participant POS
    participant Simulator
    participant DB

    POS->>Simulator: 1420 (Reversal) [DE90="1200..."]

    Simulator->>Simulator: Parse DE 90
    Simulator->>DB: Find Original (STAN, Date)

    alt Original Found
        DB-->>Simulator: Transaction Record
        Simulator->>DB: Update Status = REVERSED
        Simulator-->>POS: 1430 (RC 00)
    else Not Found
        DB-->>Simulator: null
        Simulator-->>POS: 1430 (RC 25 - Unable to Locate)
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Desfazimento (Sucesso)
  DADO que existe uma transação 1200 aprovada com STAN 123456
  QUANDO recebo um 1420 com DE 90 referenciando o STAN 123456
  ENTÃO devo responder 1430 com Response Code "00"
  E a transação original deve estar marcada como desfeita no banco

Cenario: Desfazimento de Transação Inexistente
  DADO que recebo um 1420 com DE 90 referenciando um STAN 999999
  E esse STAN não existe no banco
  QUANDO processo o desfazimento
  ENTÃO devo responder 1430 com Response Code "25" (Unable to Locate Record)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar `ReversalHandler` (MTI 1420).
- [ ] [Dev] Implementar parser utilitário para DE 90.
- [ ] [Dev] Implementar serviço de reconciliação (Busca + Update).
- [ ] [Test] Unitário: Parser DE 90.
- [ ] [Test] Integração: Fluxo completo (Authorize -> Reversal -> Check Status).
