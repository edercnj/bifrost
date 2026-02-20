---
id: heimdall-api
title: Heimdall API (Management)
type: Component-Architecture
version: 3.0.0
compatibility: ["heimdall-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "gRPC", "REST"]
domain: Discovery-API
owners: ["Bifrost Platform Team"]
status: Final
---

# Heimdall API (Management)

**Heimdall API** é a interface de Plano de Controle para o sistema de
Descoberta. É usado primariamente por operadores humanos e outros componentes do
sistema (Vanir, Brokkr) para gerenciar o estado da topologia.

> **Nota:** Clientes (muninn-sdk) **NÃO** falam com esta API. Eles consomem
> arquivos estáticos JSON do CDN (gerados pelo `Heimdall Core`).

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Heimdall_API ["Heimdall API (Quarkus)"]
        GRPC[gRPC Server]
        REST[Admin REST]

        Repo[Topology Repository]
        Publisher[Event Publisher]

        GRPC --> Repo
        REST --> Repo
        REST --> Publisher
    end

    Repo --> Yugabyte["YugabyteDB (Meta)"]
    Publisher --> Rabbit["RabbitMQ (Events)"]
```

---

## 2. Especificações da API

### 2.1 Serviço gRPC: `TopologyRegistry`

Usado por Brokkr para registrar novas Células conforme elas sobem.

```protobuf
service TopologyRegistry {
  // Chamado pelo Brokkr quando uma Célula está Pronta
  rpc RegisterCell(CellRegistration) returns (RegisterResponse);

  // Chamado pelo Brokkr quando uma Célula está Drenando
  rpc UnregisterCell(CellID) returns (Empty);

  // Validação de Integridade
  rpc GetStampStatus(StampID) returns (StampHealth);
}

message CellRegistration {
  string cell_id = 1;
  string stamp_id = 2;
  string region = 3;
  string public_endpoint = 4; // ex: cell-1.bifrost.com:443
}
```

### 2.2 API Admin (REST)

Usada por operadores para forçar atualizações.

**POST /v1/topology/rebuild**
Força a regeneração de mapas para uma região ou merchant.

```json
{
  "region": "br-southeast-1",
  "force": true
}
```

---

## 3. Modelo de Dados

### 3.1 Schema de Banco (Yggdrasil Meta)

```sql
CREATE TABLE heimdall.cells (
    cell_id UUID PRIMARY KEY,
    stamp_id UUID,
    status VARCHAR(20), -- 'ACTIVE', 'DRAINING', 'OFFLINE'
    endpoint VARCHAR(255),
    last_heartbeat TIMESTAMPTZ
);

CREATE TABLE heimdall.topology_log (
    event_id UUID PRIMARY KEY,
    entity_id UUID,
    action VARCHAR(50),
    timestamp TIMESTAMPTZ
);
```

---

## 4. Configuração

| Variável       | Tipo | Padrão          | Descrição             |
| :------------- | :--- | :-------------- | :-------------------- |
| `DB_HOST`      | Host | `yugabyte:5433` | Banco de Metadados    |
| `RABBITMQ_URL` | URL  | -               | Barramento de Eventos |

---

## 5. Observabilidade

| Nome da Métrica               | Tipo    | Descrição                    |
| :---------------------------- | :------ | :--------------------------- |
| `heimdall_cells_registered`   | Gauge   | Total de células ativas      |
| `heimdall_api_requests_total` | Counter | Volume de chamadas de gestão |
