# Épico: Simulador de Transações Financeiras ISO8583:1993 (Core Financial 1200)

**Autor:** Product Owner (Especialista em Pagamentos)
**Data:** 30 de Janeiro de 2026
**Versão:** 7.6 (Versão Completa com Mapas de Bits)

---

## 1. Visão Geral do Épico

**Título:** Simulador Transacional ISO8583:1993 Full-Stack (Parser, Rules & Socket)
**Chave Sugerida:** SIM-ISO-CORE

### Descrição

Este épico abrange a construção de um Simulador de Bandeira/Emissor compatível com a norma **ISO 8583:1993**. O sistema deve operar via Socket TCP (Persistente/Não-Persistente), validar rigorosamente a estrutura das mensagens recebidas e aplicar regras de negócio configuráveis.

O foco transacional é a mensagem **Financial Transaction (MTI 1200)**. O simulador deve atuar como um "Autorizador", recebendo a venda, persistindo-a e devolvendo a resposta (1210) com base em regras de Terminal (TID), Estabelecimento (MID) e Valor (Centavos).

### Definições de Qualidade Globais

#### Global Definition of Ready (DoR)

- Especificação técnica dos campos (Tamanho, Tipo, Obrigatoriedade) validada conforme ISO 8583:1993 Annex C.
- Mapa de Bits de Request e Response definidos e validados.
- Dependências de infraestrutura (Banco de Dados, Docker) resolvidas.

#### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso, Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

---

## 2. Regras Transversais (Business Rules)

### Regra dos Centavos (Decisão de Aprovação)

O simulador decide o Código de Resposta (DE 39) baseado nos centavos do valor (DE 4):

- `xx,00` -> **Aprovada ('00')**
- `xx,51` -> **Saldo Insuficiente ('51')**
- `xx,05` -> **Erro Genérico ('05')**
- Outros -> **Aprovada ('00')** (Default).

### Regra de Timeout

Se um TID ou MID estiver configurado com a flag `TIMEOUT`, o simulador deve forçar um `sleep` de **35 segundos** antes de responder (ou encerrar a conexão, configurável).

---

## 3. Histórias de Usuário

### História 0: Engine de Mensageria ISO8583 (Parser e Validação)

**ID:** SIM-FIN-000
**Dependências:** Nenhuma

**Descrição:**
Como **Desenvolvedor Core**, eu quero implementar o Driver ISO8583 capaz de realizar o `Unpack` e `Pack` de mensagens, validando tipos de dados (n, an, ans) e tamanhos conforme a norma 1993.

**Definition of Ready (DoR):**

- [ ] Dicionário de Dados ISO 8583:1993 (Annex C) disponível e revisado.
- [ ] Stack tecnológica (Linguagem/Framework) definida.

**Definition of Done (DoD):**

- [ ] Unit Tests cobrindo 100% dos tipos de dados (Numeric, Alpha, Binary).
- [ ] Engine capaz de rejeitar mensagens malformadas sem crashar.
- [ ] Documentação da Especificação Base publicada na Wiki.

**Mapa de Bits (Escopo de Validação):**

| Bit          | Nome             | Formato          | Regra de Validação                                                                                                                                         |
| :----------- | :--------------- | :--------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Generico** | Todos do Annex C | n, an, ans, b... | **Format Validation**: Números não podem ter letras; Tamanhos fixos devem ser respeitados; Tamanhos variáveis (LL/LLL) devem bater com o length indicator. |

**Diagrama de Sequência:**

```mermaid
sequenceDiagram
    participant Client
    participant Parser
    participant Handler

    Client->>Parser: Send Raw Bytes
    Parser->>Parser: Read MTI
    alt MTI Invalid
        Parser--x Client: Close Connection
    else MTI Valid
        Parser->>Parser: Read Bitmap & Fields
        alt Field Format Error (e.g. Alpha in Numeric)
            Parser-->>Client: Generate Response with DE 39='30'
        else Format OK
            Parser->>Handler: Forward Message Object
        end
    end
```

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Parse de Mensagem Válida
  DADO que recebo um stream de bytes de uma mensagem ISO 1993
  E o MTI é válido (ex: "1200")
  E todos os campos correspondem aos tipos definidos (n, an, ans)
  QUANDO o parser processa os dados
  ENTÃO deve gerar um objeto de mensagem estruturado
  E nenhum erro de formato deve ser levantado

Cenario: Rejeição por Erro de Formato (Numérico com Letras)
  DADO que recebo uma mensagem onde o campo Amount (n) contém "100A50"
  QUANDO o parser tenta descompactar o campo
  ENTÃO deve interromper o processamento
  E deve retornar uma mensagem de erro ou Response Code '30' (Format Error)

Cenario: MTI Desconhecido
  DADO que recebo um stream iniciando com MTI "9999"
  QUANDO o parser lê o cabeçalho
  ENTÃO deve rejeitar a conexão ou ignorar a mensagem imediatamente
```

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Core ISO Engine (Unpacker/Packer/Validator).**
- **[Dev] Implementar Router de MTI.**
- **[Test]** Unitário: Validar Parse de Mensagem Válida (Cenário 1).
- **[Test]** Unitário: Validar Rejeição por Erro de Formato (Cenário 2).
- **[Test]** Unitário: Validar desconexão por MTI Desconhecido (Cenário 3).
- **[Doc] Documentar Especificação Base.**

---

### História 1: Infraestrutura Socket e Echo Test (1804)

**ID:** SIM-FIN-001
**Dependências:** SIM-FIN-000

**Descrição:**
Como **Engenheiro de Redes**, eu quero processar mensagens de Network Management (Echo Test - 1804).

**Definition of Ready (DoR):**

- [ ] Porta TCP e Protocolo de Rede (Length-Prefixed ou Raw) definidos.
- [ ] Estrutura da tabela de logs (DB) definida.

**Definition of Done (DoD):**

- [ ] Servidor aceita conexões simultâneas.
- [ ] Logs de request/response persistidos no banco.
- [ ] Interface de Rede documentada.

**Mapa de Bits Completo (1804 -> 1814):**

| Bit     | Nome            | Formato | Req (1804) | Resp (1814) | Origem / Regra            |
| :------ | :-------------- | :------ | :--------- | :---------- | :------------------------ |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1814`)     |
| **7**   | Trans Date/Time | n 10    | M          | M           | **Echo** (Devolver igual) |
| **11**  | STAN            | n 6     | M          | M           | **Echo** (Devolver igual) |
| **24**  | Function Code   | n 3     | M          | M           | **Echo** (Ex: 831)        |
| **39**  | Response Code   | an 2    | -          | M           | **Generate** ('00')       |
| **70**  | Net Mgt Info    | n 3     | M          | M           | **Echo** (Ex: 301)        |

**Diagrama de Sequência:**

```mermaid
sequenceDiagram
    participant Client
    participant Simulator
    participant DB

    Client->>Simulator: 1804 (Echo Request)
    Simulator->>DB: Log Request
    Simulator->>Simulator: Validate MTI & DE 24
    Simulator->>DB: Log Response
    Simulator-->>Client: 1814 (Echo Response)
```

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Processamento de Echo Test (Heartbeat)
  DADO que o simulador está rodando na porta TCP configurada
  QUANDO recebo uma mensagem 1804 (Network Management Request)
  ENTÃO devo responder imediatamente com uma mensagem 1814
  E o campo Response Code (DE 39) deve ser "00"
  E os campos STAN (DE 11) e Network Info (DE 70) devem ser idênticos aos recebidos

Cenario: Persistência de Log de Rede
  DADO que recebi um Echo Test
  QUANDO processo a resposta
  ENTÃO devo salvar o log da requisição e da resposta no banco de dados para auditoria de latência
```

**Sub-tarefas (Híbridas):**

- **[Dev] Infraestrutura: Implementar Socket Server TCP.**
- **[Dev] Implementar Handler 1804 e Pipeline de Logging.**
- **[Test]** Automatizado: Validar Processamento e Echo de campos 1804 -> 1814.
- **[Test]** Integração: Validar persistência de Logs (Request/Response).
- **[Doc] Documentar Interface de Rede.**

---

### História 2: Venda Financeira Débito (1200)

**ID:** SIM-FIN-002
**Dependências:** SIM-FIN-000, SIM-FIN-001

**Descrição:**
Como **Analista**, quero processar vendas de débito (1200) aplicando regras de centavos e validação de timeout.

**Definition of Ready (DoR):**

- [ ] Regra dos Centavos (.00 vs .51) compreendida pelo time.
- [ ] Lista de TIDs que devem gerar timeout definida.

**Definition of Done (DoD):**

- [ ] Transações 1200 persistidas corretamente.
- [ ] Timeout validado com teste de integração (>35s).
- [ ] Regras de Simulação publicadas na Wiki.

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

**Diagrama de Sequência:**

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

**Critérios de Aceite (Gherkin):**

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

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Lógica de Negócio Débito (Handler 1200).**
- **[Dev] Implementar Middleware de Timeout.**
- **[Test]** Unitário/Auto: Validar Débito Aprovado.
- **[Test]** Unitário/Auto: Validar Débito Reprovado.
- **[Test]** Automatizado: Validar latência > 35s para Timeout.
- **[Doc] Publicar Regras de Simulação.**

---

### História 3: Venda Crédito e Parcelado (1200)

**ID:** SIM-FIN-003
**Dependências:** SIM-FIN-002

**Descrição:**
Como **Analista**, quero processar vendas de Crédito, garantindo o eco dos dados de parcelamento (DE 48).

**Definition of Ready (DoR):**

- [ ] Estrutura interna do DE 48 (TLV ou String fixa) especificada.

**Definition of Done (DoD):**

- [ ] Campo DE 48 sendo retornado integralmente na resposta 1210.
- [ ] Estrutura DE 48 documentada.

**Mapa de Bits Completo (1200 -> 1210 - Crédito):**

| Bit     | Nome            | Formato | Req (1200) | Resp (1210) | Origem / Regra                |
| :------ | :-------------- | :------ | :--------- | :---------- | :---------------------------- |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1210`)         |
| **3**   | Processing Code | n 6     | M          | M           | **Echo** (Validar Crédito)    |
| **4**   | Amount          | n 12    | M          | M           | **Echo** (Regra Centavos)     |
| **38**  | Auth Code       | an 6    | -          | C           | **Generate** (Se Aprovado)    |
| **39**  | Response Code   | an 2    | -          | M           | **Generate**                  |
| **48**  | **Add. Data**   | ans...  | C          | C           | **Echo** (Dados Parcelamento) |

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Venda Crédito Parcelado Aprovada
  DADO que recebo uma transação 1200 de Crédito
  E o campo DE 48 contém a estrutura de parcelamento
  E o valor termina em ".00"
  QUANDO processo a aprovação
  ENTÃO devo retornar "00" e ecoar o campo DE 48 idêntico na resposta

Cenario: Venda Crédito Recusada
  DADO que recebo uma transação 1200 de Crédito
  E o valor termina em ".51"
  QUANDO processo a transação
  ENTÃO devo retornar o código "51"
```

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Suporte a Crédito e Campo DE 48.**
- **[Test]** Unitário: Validar Venda Crédito Parcelado Aprovada com Echo de DE 48.
- **[Test]** Unitário: Validar Venda Crédito Recusada.
- **[Doc] Documentar Estrutura DE 48.**

---

### História 4: Cancelamento e Desfazimento (1420)

**ID:** SIM-FIN-004
**Dependências:** SIM-FIN-002

**Descrição:**
Como **Suporte**, quero desfazer transações anteriores (Reversal).

**Definition of Ready (DoR):**

- [ ] Lógica de Chave de Busca (Primary Key) definida: (STAN + Data + TID).

**Definition of Done (DoD):**

- [ ] Transações revertidas atualizam o status no Banco de Dados.
- [ ] Testes de regressão garantem que transações não encontradas retornam '25'.

**Mapa de Bits Completo (1420 -> 1430):**

| Bit     | Nome           | Formato | Req (1420) | Resp (1430) | Origem / Regra              |
| :------ | :------------- | :------ | :--------- | :---------- | :-------------------------- |
| **MTI** | Message Type   | n 4     | M          | M           | **Generate** (`1430`)       |
| **4**   | Amount         | n 12    | M          | M           | **Echo**                    |
| **39**  | Response Code  | an 2    | -          | M           | **Generate** ('00' ou '25') |
| **90**  | **Orig. Data** | n 42    | M          | M           | **Echo** (Chave de Busca)   |

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Desfazimento (Reversal) com Sucesso
  DADO que recebo uma mensagem 1420 com DE 90 correspondente a uma transação original
  QUANDO processo a reversão
  ENTÃO devo atualizar o status original para "REVERSED" e responder "00"

Cenario: Tentativa de Desfazimento de Transação Inexistente
  DADO que recebo uma mensagem 1420 e o DE 90 não é encontrado
  QUANDO processo a reversão
  ENTÃO devo responder "25" (Unable to Locate Record)
```

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Handler 1420 e Lógica de Reconciliação.**
- **[Test]** Integração: Criar transação original, enviar Reversal e validar Sucesso.
- **[Test]** Unitário: Enviar Reversal randômico e validar Response 25.
- **[Doc] Atualizar Especificação de Reversal.**

---

### História 5: Transações de Transporte (MTT/KFT)

**ID:** SIM-FIN-005
**Dependências:** SIM-FIN-002

**Descrição:**
Como **Especialista em Mobilidade**, quero validar transações de transporte (Crédito/Débito) por MCC.

**Definition of Ready (DoR):**

- [ ] Lista de MCCs permitidos (4111, 4789) validada.
- [ ] Regra de distinção (Bit 3 vs Bit 35) esclarecida.

**Definition of Done (DoD):**

- [ ] Simulador processa corretamente fluxos MTT/KFT.
- [ ] MCCs inválidos são rejeitados com código específico.

**Mapa de Bits Completo (1200 -> 1210 - Transporte):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                       |
| :------ | :------------ | :------ | :--------- | :---------- | :----------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)                |
| **3**   | Proc Code     | n 6     | M          | M           | **Echo** (Validar Tipo Conta)        |
| **18**  | **MCC**       | n 4     | M          | M           | **Echo** (Validar 4111/4789)         |
| **22**  | **POS Entry** | n 3     | M          | M           | **Echo** (Validar Contactless `07x`) |
| **35**  | **Track 2**   | z..37   | M          | -           | **Consume** (Validar Service Code)   |
| **39**  | Response Code | an 2    | -          | M           | **Generate**                         |
| **41**  | TID           | ans 8   | M          | M           | **Echo** (Timeout Rígido)            |
| **55**  | ICC Data      | b...    | C          | C           | **Echo**                             |

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Transação de Transporte Crédito Aprovada
  DADO que recebo 1200 com MCC Transporte e ProcCode Crédito
  QUANDO processo a transação
  ENTÃO devo retornar "00"

Cenario: Transação de Transporte Débito com Saldo Insuficiente
  DADO que recebo 1200 com MCC Transporte e ProcCode Débito e valor ".51"
  QUANDO processo a transação
  ENTÃO devo retornar "51"

Cenario: Rejeição por MCC Inválido
  DADO que a configuração espera Transporte Estrito e recebo MCC Varejo
  QUANDO processo a transação
  ENTÃO devo retornar erro de permissão ("57"/"58")
```

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Validação de Transporte (MCC e Modalidade).**
- **[Test]** Unitário: Validar Transação de Transporte Crédito Aprovada.
- **[Test]** Unitário: Validar Transação de Transporte Débito com Saldo Insuficiente.
- **[Test]** Unitário: Validar Rejeição de MCC não-transporte.
- **[Doc] Documentar MCCs e Modalidades.**

---

### História 6: Recuperação de Débito em Transporte (Debit Recovery)

**ID:** SIM-FIN-006
**Dependências:** SIM-FIN-005

**Descrição:**
Como **Operador de Transporte**, quero processar transações de **Recuperação de Débito**.

**Definition of Ready (DoR):**

- [ ] Tabela de decisão por centavos para Recovery (.80, .81, .85) validada com Product Owner.

**Definition of Done (DoD):**

- [ ] Lógica de "Force Approval" para centavos .80 implementada e testada.
- [ ] Tabela de Recovery documentada na Wiki.

**Mapa de Bits Completo (1200 -> 1210 - Recovery):**

| Bit     | Nome              | Formato | Req (1200) | Resp (1210) | Origem / Regra                              |
| :------ | :---------------- | :------ | :--------- | :---------- | :------------------------------------------ |
| **MTI** | Message Type      | n 4     | M          | M           | **Generate** (`1210`)                       |
| **4**   | **Amount**        | n 12    | M          | M           | **Echo** (Centavos .8x)                     |
| **39**  | **Response Code** | an 2    | -          | M           | **Generate** (Regra Específica Recovery)    |
| **48**  | **Add. Data**     | ans...  | O          | O           | **Echo** (Tag de "Debt Recovery" se houver) |

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Recuperação de Débito com Sucesso
  DADO que recebo Recovery com valor final ".80"
  ENTÃO Response Code deve ser "00" (Liquidada)

Cenario: Falha na Recuperação de Débito
  DADO que recebo Recovery com valor final ".85"
  ENTÃO Response Code deve ser "51" (Insuficiente)

Cenario: Recuperação Parcial
  DADO que recebo Recovery com valor final ".81"
  ENTÃO Response Code deve ser "00" com log de Parcial
```

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Estratégia de Recovery (Centavos .8x).**
- **[Test]** Automatizado: Validar Recovery Sucesso Total - Final .80.
- **[Test]** Automatizado: Validar Recovery Falha - Final .85.
- **[Test]** Automatizado: Validar Recovery Parcial - Final .81.
- **[Doc] Documentar Tabela de Recovery.**

---

### História 7: Transações de Voucher (Benefício)

**ID:** SIM-FIN-007
**Dependências:** SIM-FIN-002

**Descrição:**
Como **Analista**, quero processar Vouchers e retornar o saldo (DE 54).

**Definition of Ready (DoR):**

- [ ] Layout exato do campo DE 54 (Saldo) definido conforme a ISO (Currency Code + Amount + Sign).

**Definition of Done (DoD):**

- [ ] Campo DE 54 formatado corretamente e presente apenas nas aprovações.

**Mapa de Bits Completo (1200 -> 1210 - Voucher):**

| Bit     | Nome             | Formato | Req (1200) | Resp (1210) | Origem / Regra                     |
| :------ | :--------------- | :------ | :--------- | :---------- | :--------------------------------- |
| **MTI** | Message Type     | n 4     | M          | M           | **Generate** (`1210`)              |
| **3**   | Proc Code        | n 6     | M          | M           | **Echo** (Validar Produto Voucher) |
| **39**  | Response Code    | an 2    | -          | M           | **Generate**                       |
| **54**  | **Add. Amounts** | an...   | -          | C           | **Generate** (Saldo se Aprovada)   |

**Critérios de Aceite (Gherkin):**

```gherkin
Cenario: Voucher Aprovado com Saldo
  DADO que recebo Voucher Aprovado
  ENTÃO devo incluir o campo DE 54 formatado na resposta

Cenario: Voucher Recusado sem Saldo
  DADO que recebo Voucher Recusado
  ENTÃO o campo DE 54 NÃO deve ser enviado
```

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Lógica de Voucher e Campo 54.**
- **[Test]** Unitário: Validar presença e formato do DE 54 em Aprovação.
- **[Test]** Unitário: Validar ausência do DE 54 em Recusa.
- **[Doc] Atualizar Dicionário de Dados (DE 54).**

---

### História 8: Pré-Auth (1100) e Captura (1200)

**ID:** SIM-FIN-008
**Dependências:** SIM-FIN-002

**Descrição:**
Como **Analista**, quero suportar o fluxo de Autorização Inicial (1100) e Captura (1200).

**Definition of Ready (DoR):**

- [ ] Máquina de Estados definida (Pending -> Captured).
- [ ] Regra de expiração de Pré-Auth (se houver) definida.

**Definition of Done (DoD):**

- [ ] Fluxo completo de duas pernas (1100 + 1200) funcionando com sucesso.
- [ ] Tentativa de capturar transação inexistente retorna erro tratado.
- [ ] Fluxo documentado.

**Mapa de Bits Resumido (1100 & 1200):**

| Msg      | Bit | Nome      | Origem / Regra                                       |
| :------- | :-- | :-------- | :--------------------------------------------------- |
| **1100** | 38  | Auth Code | **Generate** (Gera código único para reserva)        |
| **1100** | 39  | Resp Code | **Generate** ('00')                                  |
| **1200** | 38  | Auth Code | **Consume** (Deve dar match com o da 1100)           |
| **1200** | 39  | Resp Code | **Generate** ('00' se match, '21' se não encontrado) |

**Critérios de Aceite (Gherkin):**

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

**Sub-tarefas (Híbridas):**

- **[Dev] Implementar Handler 1100 (Pré-Auth).**
- **[Dev] Implementar Lógica de Captura (Handler 1200 Extendido).**
- **[Test]** Integração: Validar fluxo completo 1100 -> PENDING -> 1110.
- **[Test]** Integração: Validar Captura de transação PENDING -> CAPTURED.
- **[Test]** Unitário: Validar erro '21' ao capturar transação inexistente.
- **[Doc] Documentar Fluxo de Captura.**
