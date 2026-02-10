# História: Infraestrutura Socket e Echo Test (1804)

**ID:** SIM-FIN-001

## 1. Dependências

| Blocked By  | Blocks      |
| :---------- | :---------- |
| SIM-FIN-000 | SIM-FIN-002 |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **Engenheiro de Redes**, eu quero processar mensagens de Network Management
(Echo Test - 1804).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Porta TCP e Protocolo de Rede (Length-Prefixed ou Raw) definidos.
- [ ] Estrutura da tabela de logs (DB) definida.

### DoD Local (Definition of Done)

- [ ] Servidor aceita conexões simultâneas.
- [ ] Logs de request/response persistidos no banco.
- [ ] Interface de Rede documentada.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1804 -> 1814):**

| Bit     | Nome            | Formato | Req (1804) | Resp (1814) | Origem / Regra            |
| :------ | :-------------- | :------ | :--------- | :---------- | :------------------------ |
| **MTI** | Message Type    | n 4     | M          | M           | **Generate** (`1814`)     |
| **7**   | Trans Date/Time | n 10    | M          | M           | **Echo** (Devolver igual) |
| **11**  | STAN            | n 6     | M          | M           | **Echo** (Devolver igual) |
| **24**  | Function Code   | n 3     | M          | M           | **Echo** (Ex: 831)        |
| **39**  | Response Code   | an 2    | -          | M           | **Generate** ('00')       |
| **70**  | Net Mgt Info    | n 3     | M          | M           | **Echo** (Ex: 301)        |

## 6. Diagramas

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

## 7. Critérios de Aceite (Gherkin)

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

## 8. Sub-tarefas

- [ ] [Dev] Infraestrutura: Implementar Socket Server TCP.
- [ ] [Dev] Implementar Handler 1804 e Pipeline de Logging.
- [ ] [Test] Unitário: Validar lógica do Handler 1804 (Echo de campos).
- [ ] [Test] Automatizado: Validar Processamento e Echo de campos 1804 -> 1814.
- [ ] [Test] Integração: Validar persistência de Logs (Request/Response).
- [ ] [Doc] Documentar Interface de Rede.
