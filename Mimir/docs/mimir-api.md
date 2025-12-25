---
id: mimir-api
title: Mimir API (Hybrid Gateway)
type: Component-Architecture
version: 1.1.0
owner: Bifrost Payments Team
status: Approved
---

**Tipo:** Componente (Hybrid Gateway)
**Responsabilidade:** Ponto único de entrada para a gestão técnica de pagamentos e distribuição de tabelas para terminais. Atua como **Gateway Híbrido** servindo REST (Backoffice) e Protobuf (IoT/Devices).

---

## 1. Visão Geral

O **Mimir API** é a autoridade técnica do ecossistema. Ele desacopla a complexidade dos protocolos de pagamento (EMV, Contactless) das aplicações de negócio.

> **Filosofia:** "The Technical Truth."
> O Mimir não opina sobre _quem_ pode transacionar (papel do Vanir), mas dita _como_ a transação deve ocorrer tecnicamente.

### 1.1 Responsabilidades

1. **Management Plane (REST):**

   - Gestão canônica de AIDs, CAPKs, BINs e Famílias de Terminais.
   - Autenticação OAuth2 (Engenheiros/Backoffice).
   - Validação de Schema rigorosa (ISO 7816).

2. **Device Plane (Protobuf):**

   - Distribuição de tabelas otimizada para terminais (SmartPOS e Legacy).
   - Autenticação mTLS (Mutual TLS).
   - Assinatura de payload para garantir integridade offline.

3. **Command Router (Write Path):**

   - Transforma requisições de configuração em **Comandos**.
   - Publica no **RabbitMQ** para validação profunda pelo Core.

4. **Query Delegator (Read Path):**
   - Consulta o **Yggdrasil Sidecar** para leituras rápidas e globais.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Mimir API (Hybrid Gateway)

    Person(engineer, "Payment Engineer", "Backoffice User")
    System_Ext(terminal, "POS Terminal", "SmartPOS / Verifone")

    Container_Boundary(api_layer, "Mimir API Service") {
        Container(http_server, "HTTP Server", "Gin/Go", "REST (Mgmt) & HTTP (Device)")
        Container(proto_handler, "Protobuf Handler", "Go", "Serialização Otimizada")
        Container(cmd_producer, "Command Producer", "AMQP", "Write Path (Async)")
        Container(query_client, "Query Client", "gRPC Client", "Read Path (Sync / Sidecar)")
    }

    ContainerQueue(msg_bus, "Command Bus", "RabbitMQ", "mimir.cmd.*")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Unified Data Access")

    Rel(engineer, http_server, "HTTPS / REST", "Gestão")
    Rel(terminal, http_server, "HTTPS / Protobuf", "Pull Config")

    Rel(http_server, cmd_producer, "1. Dispatch Command", "Struct")
    Rel(cmd_producer, msg_bus, "2. Publish", "AMQP")

    Rel(http_server, query_client, "1. Query Data", "gRPC")
    Rel(query_client, sidecar, "2. Fetch (Unified)", "gRPC")
```

---

## 3. Contratos REST (Management Plane)

API utilizada para gestão do ciclo de vida das configurações de pagamento.

### 3.1 Envelope Padrão

Todas as respostas REST seguem um envelope comum (RFC 7807 para erros).

```json
{
  "meta": {
    "request_id": "req-123-abc",
    "timestamp": "2025-10-10T10:00:00Z",
    "status": 200
  },
  "data": { ... }
}
```

### 3.2 Endpoints de Intenção (Rich Domain Actions)

| Intenção        | Rota                            | Descrição                                                   |
| :-------------- | :------------------------------ | :---------------------------------------------------------- |
| **Manage AID**  | `POST /v1/protocols/emv/aids`   | Define parâmetros de execução do Kernel EMV (TACs, Limits). |
| **Upload CAPK** | `POST /v1/protocols/emv/capks`  | Ingestão de chaves públicas de bandeiras (RSA).             |
| **Ingest BINs** | `POST /v1/directory/bins/batch` | Dispara ingestão assíncrona de arquivo de BINs (S3).        |

#### Exemplo: Configurar AID

**Request:**

```json
POST /v1/protocols/emv/aids
{
  "aid": "A0000000031010",
  "label": "Visa Credit",
  "version": "0140",
  "tac_default": "DC4000A000",
  "allow_contactless": true
}
```

**Response (202 Accepted):**

```json
{
  "meta": { "status": 202, "request_id": "req-xyz" },
  "data": {
    "command_id": "cmd-emv-999",
    "status": "QUEUED"
  }
}
```

---

## 4. Contratos Device Plane (Protobuf)

API binária de alta performance para atualização de parque.

### 4.1 Protocolo de Sincronização

Os terminais realizam **Pull** periódico ou sob demanda.

**Endpoint:** `POST /device/v1/config/profile`

**Request (Protobuf):**

```protobuf
message DeviceCapabilities {
  string serial_number = 1;
  string model = 2;       // ex: "Pax A920"
  string kernel_ver = 3;  // ex: "EMV_L2_v4.3"
}
```

**Response (Protobuf):**

```protobuf
message ConfigProfile {
  string version_token = 1;     // Hash da configuração atual
  repeated EmvAid aids = 2;     // AIDs compatíveis
  repeated Capk capks = 3;      // Chaves ativas
  bytes signature = 99;         // Assinatura digital do Mimir
}
```

---

## 5. Messaging & Production

O **Mimir API** publica a intenção de mudança para validação assíncrona.

### 5.1 Envelope de Comando

```json
{
  "metadata": {
    "command_id": "uuid",
    "source": "mimir-api",
    "type": "cmd.emv.update_aid"
  },
  "payload": {
    "aid": "A0000000031010",
    "risk_params": { ... }
  }
}
```

---

## 6. Integração com Dados

O acesso a dados é segregado por responsabilidade:

### 6.1 Writes (RabbitMQ)

Nenhuma escrita REST toca o DB. Garantia de que **apenas configurações validadas pelo Core** (que consome a fila) sejam persistidas.

### 6.2 Reads (Yggdrasil Sidecar)

Leituras usam o **Yggdrasil Sidecar**.

- **Management:** Lê do Master ou Réplica próxima.
- **Device:** Lê massivamente do Cache L2 distribuído do Sidecar para não derrubar o banco.

---

## 7. Observabilidade

| Métrica                    | Descrição                                | Alerta (Threshold)  |
| :------------------------- | :--------------------------------------- | :------------------ |
| `device_config_pull_count` | Volume de downloads de tabela.           | Queda súbita (-50%) |
| `proto_serialization_time` | Latência de encoding Protobuf.           | P99 > 50ms          |
| `invalid_emv_params`       | Tentativas de configurar AIDs inválidos. | > 10/min (Ataque?)  |
