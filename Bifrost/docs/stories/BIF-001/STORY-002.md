# História: Venda Financeira Débito (1200)

**ID:** STORY-002

## 1. Dependências

| Blocked By           | Blocks                                                |
| :------------------- | :---------------------------------------------------- |
| STORY-000, STORY-001 | STORY-003, STORY-004, STORY-005, STORY-007, STORY-008 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                              |
| :------ | :---------------------------------- |
| RULE-01 | Regra dos Centavos (Authorizer Sim) |
| RULE-02 | Regra de Timeout (Latency Sim)      |

## 3. Descrição

Como **Analista de Qualidade**, quero que o simulador processe transações de
Venda a Débito (Message Type 1200, Processing Code 00xxxx), aplicando regras de
negócio sintéticas para simular cenários de aprovação, recusa por saldo e timeout,
permitindo a validação de comportamento dos terminais (POS) e gateways.

A transação de débito é a operação financeira mais básica. O simulador deve atuar
como um **Issuer (Emissor)**, validando o saldo (simulado via centavos) e
retornando a autorização.

### 3.1 Lógica da Regra dos Centavos (RULE-01)

O simulador não mantém saldo real de contas. A decisão de aprovação é baseada
exclusivamente nos **dois últimos dígitos** do valor da transação (DE 4):

| Final (Centavos) | Resposta (DE 39)           | Cenário de Negócio   |
| :--------------- | :------------------------- | :------------------- |
| `.00` a `.50`    | `00` (Approved)            | Transação Aprovada   |
| `.51`            | `51` (Insufficient Funds)  | Saldo Insuficiente   |
| `.05`            | `05` (Do Not Honor)        | Erro Genérico        |
| `.12`            | `12` (Invalid Transaction) | Transação Inválida   |
| `.91`            | `91` (Issuer Inoperative)  | Emissor Indisponível |
| `.96`            | `96` (System Malfunction)  | Erro de Sistema      |

Exemplo:

- Valor `100.00` -> Aprovada (`00`).
- Valor `100.51` -> Recusada (`51`).

### 3.2 Lógica de Timeout (RULE-02)

Para testar a resiliência do client (Timeouts e Retries), o simulador deve
introduzir latência artificial baseada no Terminal ID (DE 41) ou Merchant ID (DE 42).

- Se o TID estiver na lista de `TIMEOUT_TIDS` (configurada via env/db).
- O simulador deve dormir (`Thread.sleep`) por **35 segundos** antes de responder.
- Isso força o terminal a dar timeout (geralmente em 30s) e disparar um desfazimento.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Tabela de DE 39 (Response Codes) mapeada.
- [ ] Configuração de TIDs de Timeout definida.

### DoD Local (Definition of Done)

- [ ] Handler 1200 implementado.
- [ ] Decisor de resposta baseado em centavos implementado.
- [ ] Delay injetado para TIDs específicos.
- [ ] Geração de NSU (DE 38) para transações aprovadas.
- [ ] Persistência de transação financeira.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210):**

| Bit     | Nome            | Formato | Req (1200) | Resp (1210) | Origem / Regra                                     |
| :------ | :-------------- | :------ | :--------- | :---------- | :------------------------------------------------- |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1210`)                              |
| **2**   | PAN             | n..19   | M          | M           | **Echo**                                           |
| **3**   | Processing Code | n 6     | M          | M           | **Echo** (Validar prefixo `00` para Compra)        |
| **4**   | Amount          | n 12    | M          | M           | **Echo** (Usado na Regra dos Centavos)             |
| **7**   | Trans Date/Time | n 10    | M          | M           | **Echo**                                           |
| **11**  | STAN            | n 6     | M          | M           | **Echo**                                           |
| **12**  | Time Local      | n 6     | M          | M           | **Echo**                                           |
| **13**  | Date Local      | n 4     | M          | M           | **Echo**                                           |
| **22**  | POS Entry Mode  | n 3     | M          | M           | **Echo**                                           |
| **37**  | RRN             | an 12   | -          | M           | **Generate** (Unique Ref Number, ex: Date + STAN)  |
| **38**  | Auth Code       | an 6    | -          | C           | **Generate** (Random 6 chars) **SE** DE 39 == '00' |
| **39**  | Response Code   | an 2    | -          | M           | **Generate** (Conforme Regra dos Centavos)         |
| **41**  | Terminal ID     | ans 8   | M          | M           | **Echo** (Chave para Regra de Timeout)             |
| **42**  | Merchant ID     | ans 15  | M          | M           | **Echo**                                           |
| **49**  | Currency Code   | n 3     | M          | M           | **Echo** (Ex: 986 para BRL)                        |

## 6. Diagramas

### 6.1 Fluxo de Autorização de Débito

```mermaid
sequenceDiagram
    participant POS
    participant Simulator
    participant RulesEngine
    participant DB

    POS->>Simulator: 1200 (Debit Request)

    Simulator->>RulesEngine: checkTimeout(DE 41)
    alt is Timeout TID
        RulesEngine-->>Simulator: Wait 35s
        Simulator->>Simulator: sleep(35000)
    end

    Simulator->>RulesEngine: evaluateCents(DE 4)
    RulesEngine-->>Simulator: ResponseCode (e.g., '00' or '51')

    Simulator->>DB: Save Transaction (Pending)

    intent response = 1210
    copy mandatory fields (2, 3, 4, 11, etc.)
    set DE 39 = ResponseCode

    alt Approved ('00')
        Simulator->>Simulator: Generate AuthCode (DE 38)
        Simulator->>Simulator: Generate RRN (DE 37)
    else Denied
        Simulator->>Simulator: Clear AuthCode
        Simulator->>Simulator: Generate RRN (DE 37)
    end

    Simulator->>DB: Update Transaction (Completed)
    Simulator-->>POS: 1210 (Response)
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Débito Aprovado com Sucesso
  DADO uma transação 1200 de valor "100.00" (000000010000)
  E um cartão válido
  QUANDO processada pelo simulador
  ENTÃO deve retornar MTI 1210
  E o Response Code (DE 39) deve ser "00"
  E deve conter um Auth Code (DE 38) preenchido
  E o RRN (DE 37) deve ser gerado

Cenario: Débito Recusado por Saldo Insuficiente
  DADO uma transação 1200 de valor "50.51" (000000005051)
  QUANDO processada pelo simulador
  ENTÃO deve retornar MTI 1210
  E o Response Code (DE 39) deve ser "51"
  E o campo Auth Code (DE 38) NÃO deve estar presente

Cenario: Timeout Simulado
  DADO que o TID "TIMEOUT1" está configurado para latência
  QUANDO envio uma transação 1200 com DE 41 = "TIMEOUT1"
  ENTÃO o simulador deve aguardar pelo menos 35 segundos antes de responder
  E a resposta deve ser processada normalmente após o atraso

Cenario: Erro de Formato no Processing Code
  DADO uma transação 1200 com Processing Code "300000" (Balance Inquiry)
  MAS o endpoint é de Venda
  QUANDO processada
  ENTÃO deve rejeitar com Response Code "12" (Invalid Transaction)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar `DebitTransferHandler` (MTI 1200).
- [ ] [Dev] Implementar `CentsBypassRule` para decisão de DE 39.
- [ ] [Dev] Implementar `LatencyRule` para injeção de delay.
- [ ] [Test] Unitário: Validar matriz de decisão de centavos (todas as variações).
- [ ] [Test] Integração: Envio de pacote 1200 e validação de echo de campos.
- [ ] [Test] Automatizado: Teste de integração de Timeout (validar duração > 35s).
