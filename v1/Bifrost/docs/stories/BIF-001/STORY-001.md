# História: Infraestrutura Socket e Echo Test (1804)

**ID:** STORY-001

## 1. Dependências

| Blocked By | Blocks    |
| :--------- | :-------- |
| -          | STORY-002 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                    |
| :------ | :------------------------ |
| RULE-06 | Persistência de Logs      |
| RULE-07 | Gerenciamento de Conexões |

## 3. Descrição

Como **Engenheiro de Redes**, eu quero estabelecer a infraestrutura de comunicação
TCP/IP do simulador e implementar o processamento de mensagens de Network Management
(Echo Test - 1804/1814), garantindo que o sistema esteja acessível e monitorável
pelas bandeiras e adquirentes conectados.

O **Echo Test** é o heartbeat do protocolo ISO 8583. Ele serve para:

1. **Verificar** se a aplicação está ativa.
2. **Verificar** se a base de dados está acessível (ao persistir o log).
3. **Manter** a conexão TCP ativa (keep-alive) em firewalls intermediários.

### 3.1 Requisitos de Infraestrutura Socket

- **Protocolo:** TCP/IP.
- **Framing:** As mensagens ISO 8583 devem ser precedidas por um **Header de
  Tamanho** de 2 bytes (big-endian), indicando o comprimento total da mensagem
  (excluindo o header).
- **Concorrência:** O servidor deve suportar múltiplas conexões simultâneas (Múltiplos
  Sockets ou NIO).
- **Timeouts:** Deve haver um Read Timeout configurável para evitar conexões
  zumbi (slowloris).

### 3.2 Lógica do Echo Test (1804 → 1814)

Ao receber uma mensagem `1804` (Network Management Request), o simulador deve:

1. **Parsear** a mensagem.
2. **Validar** se é um Echo (`Function Code 831` no DE 24 — opcional, mas boa prática).
3. **Persistir** a requisição no banco de dados (`ISO_LOGS`).
4. **Gerar** a resposta `1814` (Network Management Response).
5. **Copiar (Echo)** os campos mandatórios: DE 7, DE 11, DE 70.
6. **Gerar** o código de resposta (DE 39) como `'00'` (Aprovado).
7. **Persistir** a resposta no banco de dados.
8. **Enviar** a resposta.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Porta TCP definida (ex: 9000).
- [ ] Comportamento do Header de tamanho (2 bytes vs 4 bytes vs sem header) definido.
- [ ] Schema da tabela `ISO_LOGS` ou equivalente criado.

### DoD Local (Definition of Done)

- [ ] Servidor TCP aceitando conexões (Netty/Java Socket).
- [ ] Framing de 2 bytes implementado (Leitura e Escrita).
- [ ] Handler 1804 funcional.
- [ ] Persistência de logs (Request/Response) validada.
- [ ] Teste de carga com múltiplas conexões simultâneas (Simultaneidade).

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Header TCP (Framing):**
`[Len High Byte] [Len Low Byte] [ISO Message Bytes...]`

**Mapa de Bits Completo (1804 -> 1814):**

| Bit     | Nome            | Formato | Req (1804) | Resp (1814) | Origem / Regra                                  |
| :------ | :-------------- | :------ | :--------- | :---------- | :---------------------------------------------- |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1814`)                           |
| **7**   | Trans Date/Time | n 10    | M          | M           | **Echo** (Devolver valor exato da request)      |
| **11**  | STAN            | n 6     | M          | M           | **Echo** (System Trace Audit Number da request) |
| **24**  | Function Code   | n 3     | M          | M           | **Echo** (Geralmente `831` - Echo Test)         |
| **39**  | Response Code   | an 2    | -          | M           | **Generate** (`00` = Sucesso)                   |
| **70**  | Net Mgt Info    | n 3     | M          | M           | **Echo** (Geralmente `301` - Echo Test)         |

## 6. Diagramas

### 6.1 Fluxo de Conexão e Echo

```mermaid
sequenceDiagram
    participant Client as Client (POS/Acquirer)
    participant Server as Socket Server
    participant Handler as Echo Handler
    participant DB as Persistence Layer

    Note over Client, Server: Handshake TCP (SYN/ACK)

    Client->>Server: [Length][1804][DE 7][DE 11][DE 24][DE 70]

    Server->>Server: Read Length (2 bytes)
    Server->>Server: Read Body (Length bytes)
    Server->>Server: Parse ISO

    Server->>Handler: handle(1804 Msg)

    Handler->>DB: Log Request (Async ou Sync)
    DB-->>Handler: Log ID / Ack

    Handler->>Handler: Validate DE 24 (831)
    Handler->>Handler: Create Response (1814)
    Handler->>Handler: Clone DE 7, 11, 24, 70
    Handler->>Handler: Set DE 39 = "00"

    Handler->>DB: Log Response (Async ou Sync)
    DB-->>Handler: Ack

    Handler-->>Server: Response Object

    Server->>Server: Pack ISO -> Bytes
    Server->>Server: Prepend Length Header

    Server-->>Client: [Length][1814][DE 7][DE 11][DE 24][DE 39="00"][DE 70]
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Processamento de Echo Test com Sucesso
  DADO que o simulador está rodando na porta TCP configurada
  QUANDO recebo uma mensagem 1804 (Network Management Request)
  E a mensagem contém os campos mandatórios (7, 11, 24, 70)
  ENTÃO devo responder com uma mensagem 1814
  E o MTI deve ser 1814
  E o Response Code (DE 39) deve ser "00"
  E os campos DE 7, DE 11, DE 24 e DE 70 devem ser idênticos aos recebidos

Cenario: Persistência de Logs de Auditoria
  DADO que recebi um Echo Test válido
  QUANDO processo a resposta
  ENTÃO devo salvar o log da requisição na tabela ISO_LOGS
  E devo salvar o log da resposta na tabela ISO_LOGS
  E os logs devem conter o timestamp, MTI e o payload completo

Cenario: Mensagem Malformada (Length Header Errado)
  DADO que o cliente envia um length header indicando 500 bytes
  MAS envia apenas 10 bytes e fecha a conexão
  QUANDO o servidor tenta ler o corpo
  ENTÃO o servidor deve detectar o fim prematuro
  E deve descartar a mensagem incompleta
  E não deve persistir log de uma mensagem corrompida

Cenario: Concorrência (Múltiplos Echos)
  DADO que 10 clientes enviam mensagens 1804 simultaneamente
  QUANDO o servidor processa as requisições
  ENTÃO deve responder a todas as 10 conexões corretamente
  E nenhum "cross-talk" (mistura de respostas) deve ocorrer
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar Servidor TCP (Socket/Netty).
- [ ] [Dev] Implementar Protocolo Encoder/Decoder (2-byte length header).
- [ ] [Dev] Implementar `EchoHandler` para lógica 1804 -> 1814.
- [ ] [Dev] Implementar DAO/Repository para logs.
- [ ] [Test] Unitário: Validar lógica de Echo dos campos DE 7, 11, 70.
- [ ] [Test] Integração: Startup do servidor e handshake TCP.
- [ ] [Test] Integração: Envio de pacote real e validação da resposta binária.
- [ ] [Doc] Documentar IP, Porta e formato de Header na Wiki.
