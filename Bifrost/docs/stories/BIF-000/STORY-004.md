# História: Processador de MTI e Lógica de Mensagens

**ID:** STORY-004

## 1. Dependências

| Blocked By | Blocks    |
| :--------- | :-------- |
| -          | STORY-005 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                    |
| :------ | :------------------------ |
| RULE-01 | Padrão de MTI (1200/1210) |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero
implementar a validação e a lógica de "casamento" (matching)
do MTI (Message Type Indicator), o primeiro campo de 4 dígitos
da mensagem, para garantir que requisições e respostas sejam
corretamente identificadas e pareadas.

O MTI é o **primeiro elemento** de toda mensagem ISO 8583,
composto por exatamente **4 dígitos numéricos** que codificam
informações cruciais sobre a natureza da mensagem.

### 3.1 Estrutura do MTI (4 Dígitos)

Cada dígito do MTI tem um significado específico:

```text
  MTI = [V] [C] [F] [O]
         │   │   │   └─ Dígito 4: Origem (Origin)
         │   │   └───── Dígito 3: Função (Function)
         │   └───────── Dígito 2: Classe (Class)
         └───────────── Dígito 1: Versão (Version)
```

### 3.2 Dígito 1 — Versão da Norma ISO

| Valor | Versão        | Prefixo MTI |
| :---- | :------------ | :---------- |
| `0`   | ISO 8583:1987 | `0xxx`      |
| `1`   | ISO 8583:1993 | `1xxx`      |
| `2`   | ISO 8583:2003 | `2xxx`      |
| `3-8` | Reservado ISO | -           |
| `9`   | Uso privado   | `9xxx`      |

### 3.3 Dígito 2 — Classe da Mensagem

| Valor | Classe              | Descrição                 |
| :---- | :------------------ | :------------------------ |
| `1`   | Authorization       | Mensagens de autorização  |
| `2`   | Financial           | Transações financeiras    |
| `3`   | File Actions        | Atualização de arquivos   |
| `4`   | Reversal/Chargeback | Estornos e contestações   |
| `5`   | Reconciliation      | Conciliação de totais     |
| `6`   | Administrative      | Mensagens administrativas |
| `7`   | Fee Collection      | Cobrança de taxas         |
| `8`   | Network Management  | Gerenciamento de rede     |
| `9`   | Reserved / Private  | Uso privado               |

### 3.4 Dígito 3 — Função da Mensagem

| Valor | Função                   | Descrição                  |
| :---- | :----------------------- | :------------------------- |
| `0`   | Request                  | Requisição original        |
| `1`   | Response                 | Resposta à requisição      |
| `2`   | Advice                   | Aviso (store-and-forward)  |
| `3`   | Advice Response          | Resposta ao aviso          |
| `4`   | Notification             | Notificação unidirecional  |
| `5`   | Notification Ack         | Confirmação de notificação |
| `6-7` | Reservado                | -                          |
| `8`   | Response Acknowledgement | Confirmação de resposta    |
| `9`   | Negative Acknowledgement | Rejeição de mensagem       |

### 3.5 Dígito 4 — Origem da Mensagem

| Valor | Origem          | Descrição                   |
| :---- | :-------------- | :-------------------------- |
| `0`   | Acquirer        | Adquirente (terminal/POS)   |
| `1`   | Acquirer Repeat | Retransmissão do adquirente |
| `2`   | Issuer          | Emissor (banco emissor)     |
| `3`   | Issuer Repeat   | Retransmissão do emissor    |
| `4`   | Other           | Outra origem                |
| `5`   | Other Repeat    | Retransmissão de outra      |

### 3.6 Lógica de Matching Request ↔ Response

A lógica de matching entre request e response segue o padrão
de incremento do **dígito 3 (função)**:

```text
Request  (função=0) → Response (função=1)
Advice   (função=2) → Advice Response (função=3)
```

**Regra:** para encontrar a resposta esperada de um request,
incrementar o dígito 3 em 1 (se par → ímpar).

| Request | Response | Tipo                    |
| :------ | :------- | :---------------------- |
| `1100`  | `1110`   | Authorization (1987)    |
| `1200`  | `1210`   | Financial Req (1993)    |
| `1220`  | `1230`   | Financial Advice (1993) |
| `1420`  | `1430`   | Reversal (1993)         |
| `1804`  | `1814`   | Network Mgmt (1993)     |
| `1820`  | `1830`   | Network Advice (1993)   |

### 3.7 MTIs Mais Comuns em Pagamentos

| MTI    | Descrição                          |
| :----- | :--------------------------------- |
| `0100` | Authorization Request (1987)       |
| `0110` | Authorization Response (1987)      |
| `0200` | Financial Request (1987)           |
| `0210` | Financial Response (1987)          |
| `0400` | Reversal Request (1987)            |
| `0410` | Reversal Response (1987)           |
| `0800` | Network Management Request (1987)  |
| `0810` | Network Management Response (1987) |
| `1100` | Authorization Request (1993)       |
| `1110` | Authorization Response (1993)      |
| `1200` | Financial Request (1993)           |
| `1210` | Financial Response (1993)          |
| `1220` | Financial Advice (1993)            |
| `1230` | Financial Advice Response (1993)   |
| `1420` | Reversal Request (1993)            |
| `1430` | Reversal Response (1993)           |
| `1804` | Network Mgmt Request (1993)        |
| `1814` | Network Mgmt Response (1993)       |

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Tabela completa de classes de MTI (Authorization,
      Financial, Reversal, Network) definida.
- [ ] Regras de matching request/response documentadas.
- [ ] Tabela de versões ISO (1987, 1993, 2003) definida.
- [ ] Tabela de funções (request, response, advice, etc.)
      definida.
- [ ] Tabela de origens (acquirer, issuer, other) definida.

### DoD Local (Definition of Done)

- [ ] Validação de MTI rejeita valores fora do padrão.
- [ ] Lógica de matching (1200→1210, 1804→1814) funcional.
- [ ] Identificação de tipo (request/response/reversal)
      testada.
- [ ] Parsing de MTI em componentes (versão, classe, função,
      origem) implementado.
- [ ] Builder de MTI a partir de componentes implementado.
- [ ] Classe `MessageTypeIndicator` documentada com Javadoc.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos
  de Sucesso, Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência
  atualizados.
- **Persistência:** 100% das Requests e Responses salvas no
  banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

### Estrutura do MTI (MessageTypeIndicator)

```java
record MessageTypeIndicator(
    MtiVersion version,     // ISO_1987, ISO_1993, ISO_2003
    MtiClass messageClass,  // AUTH, FINANCIAL, REVERSAL...
    MtiFunction function,   // REQUEST, RESPONSE, ADVICE...
    MtiOrigin origin        // ACQUIRER, ISSUER, OTHER...
) {
    String toMtiString();           // "1200"
    boolean isRequest();            // function == REQUEST
    boolean isResponse();           // function == RESPONSE
    boolean isAdvice();             // function == ADVICE
    boolean isReversal();           // class == REVERSAL
    MessageTypeIndicator toResponse(); // 1200 → 1210
}
```

### Mapa Completo de Classes de MTI

| Classe | Tipo                | Req.   | Resp.  | Adv.   | Adv.R  | Rev. |
| :----- | :------------------ | :----- | :----- | :----- | :----- | :--- |
| 1      | Authorization       | `x100` | `x110` | `x120` | `x130` | -    |
| 2      | Financial           | `x200` | `x210` | `x220` | `x230` | -    |
| 4      | Reversal/Chargeback | `x400` | `x410` | `x420` | `x430` | -    |
| 5      | Reconciliation      | `x500` | `x510` | `x520` | `x530` | -    |
| 8      | Network Management  | `x800` | `x810` | `x820` | `x830` | -    |

> Onde `x` = dígito de versão (0, 1 ou 2).

## 6. Diagramas

```mermaid
flowchart TD
    Input["MTI (4 dígitos)"] --> Validate{"MTI válido?"}
    Validate -- Não --> Error["InvalidMTIException"]
    Validate -- Sim --> Parse["Decompor Dígitos"]
    Parse --> D1["Dígito 1: Versão"]
    Parse --> D2["Dígito 2: Classe"]
    Parse --> D3["Dígito 3: Função"]
    Parse --> D4["Dígito 4: Origem"]
    D1 --> Build["MessageTypeIndicator"]
    D2 --> Build
    D3 --> Build
    D4 --> Build
    Build --> Identify["isRequest / isResponse / isReversal"]
```

```mermaid
flowchart LR
    Req["Request (x=0)"] --> |"+1"| Resp["Response (x=1)"]
    Adv["Advice (x=2)"] --> |"+1"| AdvR["Advice Resp (x=3)"]
    Notif["Notification (x=4)"] --> |"+1"| NotifA["Notif Ack (x=5)"]
```

```mermaid
classDiagram
    class MessageTypeIndicator {
        +MtiVersion version
        +MtiClass messageClass
        +MtiFunction function
        +MtiOrigin origin
        +toMtiString() String
        +isRequest() boolean
        +isResponse() boolean
        +isAdvice() boolean
        +isReversal() boolean
        +toResponse() MessageTypeIndicator
    }
    class MtiVersion {
        <<enumeration>>
        ISO_1987
        ISO_1993
        ISO_2003
        PRIVATE
    }
    class MtiClass {
        <<enumeration>>
        AUTHORIZATION
        FINANCIAL
        FILE_ACTIONS
        REVERSAL
        RECONCILIATION
        ADMINISTRATIVE
        FEE_COLLECTION
        NETWORK_MANAGEMENT
    }
    class MtiFunction {
        <<enumeration>>
        REQUEST
        RESPONSE
        ADVICE
        ADVICE_RESPONSE
        NOTIFICATION
        NOTIFICATION_ACK
    }
    class MtiOrigin {
        <<enumeration>>
        ACQUIRER
        ACQUIRER_REPEAT
        ISSUER
        ISSUER_REPEAT
        OTHER
        OTHER_REPEAT
    }
    MessageTypeIndicator --> MtiVersion
    MessageTypeIndicator --> MtiClass
    MessageTypeIndicator --> MtiFunction
    MessageTypeIndicator --> MtiOrigin
```

### 3.8 MTI na ISO 8583:2021 (3 posições)

A versão 2021 elimina o dígito de versão, reduzindo
o MTI para **3 posições**:

```text
MTI 2021 = [C] [F] [O]
            │   │   └── Posição 3: Originator
            │   └────── Posição 2: Function
            └────────── Posição 1: Message Class
```

A biblioteca deve suportar ambas as formas:

- 4 posições (ISO 1987/1993): `VCFO`
- 3 posições (ISO 2021): `CFO`

#### Message Classes (Posição 1 — Annex E)

| Dígito | Classe                | Descrição             |
| :----- | :-------------------- | :-------------------- |
| 1      | Authorization         | Autorização de fundos |
| 2      | Financial Presentment | Transação financeira  |
| 3      | File Action           | Ações sobre arquivos  |
| 4      | Reversal/Chargeback   | Reversão e estorno    |
| 5      | Reconciliation        | Conciliação           |
| 6      | Administrative        | Mensagens admin.      |
| 7      | Fee Collection        | Cobrança de taxas     |
| 8      | Network Management    | Gestão de rede        |

#### Message Function (Posição 2 — Annex E)

| Dígito | Função                       |
| :----- | :--------------------------- |
| 0      | Request                      |
| 1      | Request Response             |
| 2      | Advice / Notification        |
| 3      | Advice/Notification Resp.    |
| 4      | Notification                 |
| 5      | Notification Acknowledgement |

#### Transaction Originator (Posição 3)

| Dígito | Originador         |
| :----- | :----------------- |
| 0      | Acquirer           |
| 1      | Acquirer Repeat    |
| 2      | Card Issuer        |
| 3      | Card Issuer Repeat |
| 4      | Other              |
| 5      | Other Repeat       |

#### MTIs na versão 2021 (Annex E)

| MTI | Mensagem                         | De          | Para        |
| :-- | :------------------------------- | :---------- | :---------- |
| 100 | Authorization Request            | Acquirer    | Card Issuer |
| 110 | Authorization Request Response   | Card Issuer | Acquirer    |
| 120 | Authorization Advice             | Acquirer    | Card Issuer |
| 130 | Authorization Advice Response    | Card Issuer | Acquirer    |
| 140 | Authorization Notification       | Acquirer    | Card Issuer |
| 150 | Auth. Notification Ack           | Card Issuer | Acquirer    |
| 200 | Financial Presentment Request    | Acquirer    | Card Issuer |
| 210 | Financial Present. Request Resp. | Card Issuer | Acquirer    |
| 220 | Financial Presentment Advice     | Acquirer    | Card Issuer |
| 240 | Financial Present. Notification  | Acquirer    | Card Issuer |
| 420 | Reversal Advice                  | Acquirer    | Card Issuer |
| 430 | Reversal Advice Response         | Card Issuer | Acquirer    |
| 800 | Network Management Request       | Any         | Any         |
| 810 | Network Management Response      | Any         | Any         |

#### Novas classes de mensagem (2021)

**Verification** (usa MTIs da classe Authorization
com Function Code 108-113):

- Usada para autenticação, verificação de endereço,
  transações de caixa, cheques, e operações que não
  requerem financial presentment subsequente.
- MTIs: 104/105 (request), 114 (response),
  124/125 (advice), 134 (advice response).

**Instruction** (na classe Financial Presentment):

- MTIs 240/250: notification e acknowledgement.
- Usada quando o acquirer envia notificações em
  batch, com acknowledgement periódico.

### 3.9 Function Codes (bit 24, Annex D)

O bit 24 (Function Code) detalha o tipo de operação
dentro de cada message class:

#### Authorization Function Codes

| Code    | Tipo                      |
| :------ | :------------------------ |
| 100-101 | Original Authorization    |
| 102-103 | Replacement Authorization |
| 104-105 | Resubmission              |
| 106-107 | Supplementary             |
| 108     | Inquiry                   |
| 109-113 | Verification              |

#### Financial Presentment Function Codes

| Code    | Tipo                           |
| :------ | :----------------------------- |
| 200-201 | Original Financial Presentment |
| 202-203 | Previously Authorised          |
| 204-205 | Retrieval                      |
| 206     | Representment                  |
| 210-211 | Chargeback                     |

#### Amounts no contexto de Authorization (E.2)

| Tipo          | Function Code | Amount Tx       | Original Amount |
| :------------ | :------------ | :-------------- | :-------------- |
| Original      | 100,101       | Valor transação | —               |
| Replacement   | 102,103       | Novo valor      | Valor original  |
| Resubmission  | 104,105       | Valor transação | —               |
| Supplementary | 106,107       | Valor adicional | Soma anterior   |
| Inquiry       | 108           | —               | —               |
| Verification  | 109-113       | —               | —               |

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Parsing de MTI em componentes
  DADO o MTI "1200"
  QUANDO decompô-lo em componentes
  ENTÃO versão deve ser ISO_1993
  E classe deve ser FINANCIAL
  E função deve ser REQUEST
  E origem deve ser ACQUIRER

Cenario: Validação de MTI Inválido (não numérico)
  DADO o MTI "12AB"
  QUANDO a engine tentar processar
  ENTÃO deve disparar InvalidMTIException
  E informar que o MTI deve conter apenas dígitos

Cenario: Validação de MTI com tamanho incorreto
  DADO o MTI "120"
  QUANDO a engine tentar processar
  ENTÃO deve disparar InvalidMTIException
  E informar que o MTI deve ter exatamente 4 dígitos

Cenario: Identificação de Mensagem de Resposta
  DADO o MTI "1210"
  QUANDO questionado pelo método isResponse()
  ENTÃO deve retornar true
  E isRequest() deve retornar false

Cenario: Matching de Request para Response
  DADO o MTI "1200"
  QUANDO chamar toResponse()
  ENTÃO o MTI resultante deve ser "1210"

Cenario: Matching de Reversal
  DADO o MTI "1420"
  QUANDO chamar toResponse()
  ENTÃO o MTI resultante deve ser "1430"
  E isReversal() do original deve retornar true

Cenario: MTI de Advice
  DADO o MTI "1220"
  QUANDO analisado
  ENTÃO isAdvice() deve retornar true
  E isRequest() deve retornar false
  E toResponse() deve retornar "1230"

Cenario: Identificação de versão ISO 1987
  DADO o MTI "0200"
  QUANDO decompô-lo em componentes
  ENTÃO versão deve ser ISO_1987
  E classe deve ser FINANCIAL

Cenario: MTI de Network Management
  DADO o MTI "1804"
  QUANDO decompô-lo em componentes
  ENTÃO classe deve ser NETWORK_MANAGEMENT
  E função deve ser REQUEST
  E origem deve ser OTHER
  E toResponse() deve retornar "1814"

Cenario: Construção de MTI via Builder
  DADO versão ISO_1993, classe FINANCIAL,
    função REQUEST, origem ACQUIRER
  QUANDO construir o MTI
  ENTÃO toMtiString() deve retornar "1200"

Cenario: Rejeição de classe desconhecida
  DADO o MTI "1900"
  QUANDO a engine tentar processar
  ENTÃO deve disparar InvalidMTIException
  E informar que a classe 9 é reservada/privada
```

## 8. Sub-tarefas

- [ ] [Dev] Criar record/classe `MessageTypeIndicator` com
      atributos version, messageClass, function, origin.
- [ ] [Dev] Criar enum `MtiVersion` com ISO_1987, ISO_1993,
      ISO_2003 e PRIVATE.
- [ ] [Dev] Criar enum `MtiClass` com AUTHORIZATION,
      FINANCIAL, REVERSAL, RECONCILIATION,
      NETWORK_MANAGEMENT, etc.
- [ ] [Dev] Criar enum `MtiFunction` com REQUEST, RESPONSE,
      ADVICE, ADVICE_RESPONSE, NOTIFICATION, etc.
- [ ] [Dev] Criar enum `MtiOrigin` com ACQUIRER,
      ACQUIRER_REPEAT, ISSUER, ISSUER_REPEAT, OTHER, etc.
- [ ] [Dev] Implementar parser estático
      `fromString(String mti)` com validação.
- [ ] [Dev] Implementar `toMtiString()` para serialização.
- [ ] [Dev] Implementar `toResponse()` para matching
      request→response.
- [ ] [Dev] Implementar métodos utilitários `isRequest()`,
      `isResponse()`, `isAdvice()`, `isReversal()`.
- [ ] [Test] Validar parsing de todos os MTIs comuns
      (0100-0810, 1100-1814).
- [ ] [Test] Validar rejeição de MTIs inválidos (não
      numérico, tamanho incorreto, classe reservada).
- [ ] [Test] Validar matching request↔response para todas
      as classes.
- [ ] [Test] Validar construção via builder/factory.
