---
id: vanir-api
title: Vanir API (Gateway & BFF)
type: Component-Architecture
version: 1.1.0
owner: Bifrost Core Team
status: Approved
---

**Tipo:** Componente (Service Gateway)
**Responsabilidade:** Ponto único de entrada para todas as operações do Control Plane. Atua como **Service Gateway** para integrações e para o BFF do Portal (`bifrost-console-bff`).

---

## 1. Visão Geral

O **Vanir API** é a interface pública do Vanir. Ele implementa o padrão **Gateway Offloader**, desacoplando clientes externos (Integradores e Portais) da complexidade de processamento do Core.

> **Filosofia:** "Fast Accept, Async Process."
> A API deve validar a intenção e liberar o cliente em milissegundos, delegando a execução pesada para o Core.

### 1.1 Responsabilidades

1. **Public Gateway (External):**

   - Autenticação e Autorização (OIDC/API Key).
   - Rate Limiting e Throttling.
   - Validação de Schema (JSON Schema).

2. **Service Gateway - Internal (via Console BFF):**

   - Serviços de domínio para o Portal Backoffice.
   - Conversão de protocolos (REST -> gRPC).

3. **Command Router (Write Path):**

   - Transforma requisições HTTP em **Comandos**.
   - Publica no **Cortex Bus** (RabbitMQ) para processamento assíncrono.

4. **Query Delegator (Read Path):**

   - Para leituras, consulta diretamente o **Yggdrasil Sidecar**, garantindo acesso unificado aos dados sem duplicar lógica de conexão.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Vanir API (Hybrid Gateway)

    Person(user, "Backoffice User", "Portal Web")
    System_Ext(partner, "Integrated Partner", "ERP / CRM")

    Container_Boundary(api_layer, "Vanir API Service") {
        Container(http_server, "HTTP Server", "Gin/Go", "REST & GraphQL")
        Container(grpc_server, "gRPC Server", "gRPC/Go", "Serviços Internos")
        Container(cmd_producer, "Command Producer", "AMQP", "Write Path (Async)")
        Container(query_client, "Query Client", "gRPC Client", "Read Path (Sync / Sidecar)")
    }

    ContainerQueue(msg_bus, "Command Bus", "RabbitMQ", "Fila de Comandos Persistentes")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Unified Data Access")

    Rel(user, http_server, "HTTPS / GraphQL", "Read/Write")
    Rel(partner, http_server, "HTTPS / REST", "Integration")

    Rel(http_server, cmd_producer, "1. Dispatch Command", "Struct")
    Rel(cmd_producer, msg_bus, "2. Publish", "AMQP")

    Rel(http_server, query_client, "1. Query Data", "gRPC")
    Rel(query_client, sidecar, "2. Fetch (Unified)", "gRPC")
```

> **Para ver os detalhes de execução passo-a-passo (Sequence Diagrams), consulte: [Fluxos de Negócio Detalhados](flows.md)**

---

## 3. Contratos REST (External)

A API REST segue o padrão **Resource-Oriented**.

### 3.1 Envelope Padrão

Todas as respostas seguem um envelope comum para garantir consistência no tratamento de erros pelo cliente.

```json
{
  "meta": {
    "request_id": "req-123-abc",
    "timestamp": "2025-10-10T10:00:00Z",
    "status": 200
  },
  "data": { ... }, // Payload real em caso de sucesso
  "errors": [ ... ] // Lista de erros em caso de falha
}
```

### 3.2 Endpoints de Intenção (Rich Domain Actions)

A API do Vanir foge do padrão CRUD anêmico (`PUT /merchants/{id}`). Cada endpoint representa uma **Intenção de Negócio** clara, com validações e efeitos colaterais específicos.

> **Nota:** Para a definição completa dos schemas de Request/Response, consulte a especificação [OpenAPI v3](../api/openapi.yaml).

| Intenção            | Rota                               | Descrição                                                           |
| :------------------ | :--------------------------------- | :------------------------------------------------------------------ |
| **Pessoa Jurídica** | `POST /v1/merchants/onboarding/pj` | Cria Merchant do tipo CORPORATE. Valida CNPJ na Receita via broker. |
| **Pessoa Física**   | `POST /v1/merchants/onboarding/pf` | Cria Merchant do tipo INDIVIDUAL. Valida CPF e regras de idade.     |

#### **Ciclo de Vida e Manutenção**

| Intenção                                  | Rota                                         | Descrição                                                                                                             |
| :---------------------------------------- | :------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------- |
| **Relocation (Mudança de Endereço)**      | `POST /v1/merchants/{id}/relocation`         | Altera endereço legal/físico. **Efeito:** Pode acionar troca de Stamp se mudar de região (Processo de **Re-homing**). |
| **Ownership Transfer (Troca de Titular)** | `POST /v1/merchants/{id}/ownership-transfer` | Altera quadro societário ou representante legal. **Efeito:** Dispara novo KYC e bloqueia antecipação até aprovação.   |
| **Business Update (Dados Cadastrais)**    | `POST /v1/merchants/{id}/business-profile`   | Atualiza MCC, Nome Fantasia ou Site. **Efeito:** Revalida enquadramento de risco (Risk Profile).                      |

### 3.3 Tratamento Assíncrono (Write Path)

Para operações de escrita, a API retorna `202 Accepted` indicando que o comando foi enfileirado.

**Request:**

```http
POST /v1/merchants/onboarding/pj
Content-Type: application/json

{ ... (Ver Contratos de Mensageria abaixo) ... }
```

**Response (202 Accepted):**

```json
{
  "meta": {
    "status": 202,
    "request_id": "req-xyz"
  },
  "data": {
    "command_id": "cmd-uuid-999",
    "status": "QUEUED",
    "estimated_completion": "500ms"
  }
}
```

---

## 4. Messaging & Production (Full Contracts)

O **Vanir API** atua como Producer. Abaixo detalhamos a estrutura exata das mensagens enviadas ao **RabbitMQ**.

### 4.1 Envelope Padrão (Command Wrapper)

Todas as mensagens seguem este envelope para garantir rastreabilidade.

```json
{
  "metadata": {
    "command_id": "uuid-v4",
    "correlation_id": "uuid-v4 (propagated)",
    "timestamp": "2025-10-10T10:00:00Z",
    "source": "vanir-api",
    "version": "1.0",
    "trace_context": { "trace_id": "...", "span_id": "..." }
  },
  "intent": "string (ex: onboarding_pj)",
  "payload": { ... }
}
```

### 4.2 Contratos de Comando (Payloads)

> **Nota:** Para a definição completa das mensagens e filas, consulte a especificação [AsyncAPI](../api/asyncapi.yaml).

Os comandos seguem a estrutura definida nos schemas do AsyncAPI.

_O cliente deve usar o `command_id` para consultar o status do processamento via WebSocket ou Polling, se necessário._

---

## 5. Contratos gRPC (Internal)

Utilizado para comunicação de alta performance entre serviços do Control Plane.

```protobuf
syntax = "proto3";
package bifrost.vanir.v1;

import "google/protobuf/timestamp.proto";

// Service Definition
service VanirGateway {
  // --- Write Operations (Command Submission) ---

  // Submete criação. Retorna Ack assim que estiver na fila.
  rpc SubmitCreateMerchant(CreateMerchantCmd) returns (CommandAck);

  // Submete atualização.
  rpc SubmitUpdateMerchant(UpdateMerchantCmd) returns (CommandAck);

  // --- Read Operations (Direct Query) ---

  // Busca síncrona otimizada (Read-Through Cache via Sidecar)
  rpc GetMerchant(GetMerchantRequest) returns (MerchantView);
}

// Messages
message CommandAck {
  string command_id = 1;
  string correlation_id = 2;
  CommandStatus status = 3; // QUEUED, REJECTED
}

message MerchantView {
  string id = 1;
  string document = 2;
  string status = 3;
  string home_stamp_id = 4;
  google.protobuf.Timestamp created_at = 5;
}
```

---

## 5. Integração com Dados (Hybrid Data Access)

O Vanir API é "poliglota" em termos de acesso a dados, usando o melhor caminho para cada operação:

### 5.1 Writes (RabbitMQ)

Nenhuma escrita toca o banco de dados diretamente. Tudo é convertido em **Command Message** e enviado ao RabbitMQ.

- **Por quê?** Garante desacoplamento, permite Throttling (o Core consome na velocidade que aguenta) e habilita Event Sourcing se necessário no futuro.

### 5.2 Reads (Yggdrasil Sidecar)

Leituras usam o canal gRPC do **Yggdrasil Sidecar**.

- **Por quê?** Aproveita o **Smart Routing** e **Caching** do Sidecar. Se o banco principal estiver lento, o Sidecar pode servir dados do cache (Stale-While-Revalidate), mantendo o Portal responsivo mesmo sob stress.

---

## 6. Observabilidade

A API deve ser " transparente". Se ela falha, ninguém entra no sistema.

| Métrica                         | Descrição                                   | Alerta (Threshold) |
| :------------------------------ | :------------------------------------------ | :----------------- |
| `http_request_duration_seconds` | Latência percebida pelo cliente.            | P99 > 200ms        |
| `command_publish_errors_total`  | Falhas ao postar no RabbitMQ.               | > 0 (Crítico)      |
| `schema_validation_failures`    | Erros de validação de input (Client Error). | Anomalia (> 20%)   |
