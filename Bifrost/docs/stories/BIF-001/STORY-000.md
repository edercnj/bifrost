# História: Engine de Mensageria ISO8583 (Parser e Validação)

**ID:** STORY-000

## 1. Dependências

| Blocked By | Blocks               |
| :--------- | :------------------- |
| -          | STORY-001, STORY-002 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                    |
| :------ | :------------------------ |
| RULE-04 | Tipagem Forte e Validação |
| RULE-05 | Tratamento de Exceções    |

## 3. Descrição

Como **Desenvolvedor Core**, eu quero implementar o Driver ISO8583 capaz de
realizar o `Unpack` e `Pack` de mensagens, integrando a biblioteca de parsing
(BIF-000) ao fluxo da aplicação, para garantir que apenas mensagens estruturalmente
válidas sejam processadas pelas regras de negócio.

O Engine de Mensageria atua como o "porteiro" do sistema. Ele é responsável
por converter os bytes brutos recebidos da rede em objetos de negócio manuseáveis
e, inversamente, converter os objetos de resposta em bytes para envio.

### 3.1 Responsabilidades do Engine

1.  **Unpack (Deserialização):**
    - Ler o stream de entrada.
    - Validar o MTI (Message Type Indicator).
    - Ler os Bitmaps (Primário e Secundário).
    - Extrair cada Data Element conforme o Dicionário de Dados configurado.
2.  **Validação Estrutural:**
    - Garantir que campos numéricos (`n`) contenham apenas dígitos.
    - Garantir que campos alfanuméricos (`an`, `ans`) respeitem o charset.
    - Validar comprimentos de campos fixos e variáveis.
3.  **Roteamento (Routing):**
    - Identificar o tipo de mensagem (ex: `1200`, `1804`) e despachar para
      o Handler específico.
4.  **Pack (Serialização):**
    - Construir a string de resposta final a partir do objeto de mensagem.
    - Calcular e anexar o Bitmap correto.

### 3.2 Tratamento de Erros de Parse

Se uma mensagem não puder ser parseada (ex: lixo na rede, comprimento inválido),
o Engine deve **rejeitar a conexão imediatamente** ou responder com um código
de erro genérico, dependendo da gravidade, sem derrubar a aplicação.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Biblioteca Core (BIF-000) importada e configurada no projeto.
- [ ] Dicionário de Dados ISO 8583:1993 (Annex C) disponível.
- [ ] Estratégia de injeção de dependência para os Handlers definida.

### DoD Local (Definition of Done)

- [ ] Componente `IsoMessageParser` integrado e funcional.
- [ ] Componente `IsoMessageFactory` para criação de respostas implementado.
- [ ] Router de MTI implementado e testado.
- [ ] Tratamento de exceção `IsoFormatException` capturado e logado.
- [ ] Métricas de tempo de parsing (unmarshalling) coletadas.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Escopo de Validação do Engine:**

O Engine não valida regras de negócio (ex: saldo, senha), apenas formato.

| Bit          | Nome             | Formato          | Regra de Validação Engine                                                                                                                                  |
| :----------- | :--------------- | :--------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **MTI**      | Message Type     | n 4              | Deve existir na lista de MTIs suportados (`1200`, `1420`, `1804`, etc.).                                                                                   |
| **Bitmap**   | Primary/Second   | b 64/128         | Deve ser lido corretamente para determinar a presença dos campos.                                                                                          |
| **Generico** | Todos do Annex C | n, an, ans, b... | **Format Validation**: Números não podem ter letras; Tamanhos fixos devem ser respeitados; Tamanhos variáveis (LL/LLL) devem bater com o length indicator. |

**Códigos de Erro de Nível de Protocolo:**

| Cenário             | Ação do Engine                       | Resposta (se houver)  |
| :------------------ | :----------------------------------- | :-------------------- |
| MTI Inválido        | Descartar mensagem / Fechar Socket   | Nenhuma (Silent Drop) |
| Bitmap Malformado   | Descartar mensagem                   | Nenhuma               |
| Erro de Parse Campo | Responder com erro de formato (`30`) | 1xxx + DE 39=`30`     |
| Erro Interno Engine | Responder com erro genérico (`96`)   | 1xxx + DE 39=`96`     |

## 6. Diagramas

### 6.1 Fluxo de Processamento de Mensagem

```mermaid
sequenceDiagram
    participant Client
    participant NetLayer as Camada de Rede
    participant Engine as ISO Engine
    participant Router as MTI Router
    participant Handler as Transaction Handler

    Client->>NetLayer: Envia Bytes Brutos
    NetLayer->>Engine: InputStream
    Engine->>Engine: Unpack (Bytes -> IsoMsg)

    alt Erro de Parse (Formato Inválido)
        Engine-->>NetLayer: Lança IsoFormatException
        NetLayer-->>Client: Resposta 96/30 ou Close
    else Parse OK
        Engine->>Router: route(IsoMsg)

        alt MTI Desconhecido
            Router-->>Engine: HandlerNotFoundException
            Engine-->>Client: Close Connection
        else Handler Encontrado
            Router->>Handler: process(IsoMsg)
            Handler-->>Router: IsoMsg (Response)
            Router-->>Engine: IsoMsg (Response)
            Engine->>Engine: Pack (IsoMsg -> Bytes)
            Engine-->>Client: Envia Bytes Resposta
        end
    end
```

### 6.2 Estrutura de Classes

```mermaid
classDiagram
    class IsoEngine {
        +unpack(byte[] data) IsoMsg
        +pack(IsoMsg msg) byte[]
    }
    class IsoMsg {
        -String mti
        -Bitmap bitmap
        -Map fields
        +set(int bit, String value)
        +get(int bit) String
    }
    class MtiRouter {
        -Map~String, IsoHandler~ handlers
        +route(IsoMsg msg) IsoMsg
        +register(String mti, IsoHandler h)
    }
    class IsoHandler {
        <<interface>>
        +process(IsoMsg request) IsoMsg
    }

    IsoEngine ..> IsoMsg : creates
    MtiRouter --> IsoHandler : dispatches to
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Parse de Mensagem Válida e Roteamento
  DADO que recebo um stream de bytes de uma mensagem ISO 1993 válida
  E o MTI é "1200"
  E existe um Handler registrado para "1200"
  QUANDO o engine processa os dados
  ENTÃO deve gerar um objeto IsoMsg estruturado
  E deve encaminhar o objeto para o Handler correto
  E nenhum erro deve ser levantado

Cenario: Rejeição por Erro de Formato (Campo Numérico com Letras)
  DADO que recebo uma mensagem onde o campo Amount (DE 4) contém "100A50"
  QUANDO o parser tenta descompactar o campo
  ENTÃO deve interromper o processamento imediatamente
  E deve gerar uma exceção de formato
  E o sistema deve responder com Response Code '30' (Format Error)

Cenario: MTI Desconhecido (Mensagem não suportada)
  DADO que recebo um stream com MTI válido "1100"
  MAS não existe Handler registrado para "1100"
  QUANDO o Router tenta despachar a mensagem
  ENTÃO deve logar o evento como "MTI Not Supported"
  E deve rejeitar a conexão ou ignorar a mensagem

Cenario: Packing de Resposta
  DADO um objeto IsoMsg de resposta (MTI 1210)
  E todos os campos estão preenchidos corretamente
  QUANDO o engine serializa a mensagem
  ENTÃO deve gerar um array de bytes ISO 8583 válido
  E o bitmap deve corresponder exatamente aos campos presentes
```

## 8. Sub-tarefas

- [ ] [Dev] Configurar dependência da Lib ISO Core (BIF-000).
- [ ] [Dev] Implementar `IsoEngine` wrapping as chamadas da Lib.
- [ ] [Dev] Implementar `MtiRouter` pattern (Strategy).
- [ ] [Dev] Implementar Pipeline de Validação de Entrada.
- [ ] [Test] Unitário: Validar unpack de mensagens de sucesso (1200, 1804).
- [ ] [Test] Unitário: Validar exceções de formato (Alpha em Numeric).
- [ ] [Test] Unitário: Validar comportamento com MTI não cadastrado.
- [ ] [Test] Performance: Validar overhead do engine (< 2ms).
