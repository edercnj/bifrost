---
id: yggdrasil-api
title: Yggdrasil API (Sidecar Interface)
type: Component-Architecture
version: 3.0.0
compatibility: ["yggdrasil-v3.0"]
tech_stack: ["gRPC", "Protobuf"]
domain: DataPlane-API
owners: ["Bifrost Data Team"]
status: Final
---

# Yggdrasil API (Sidecar Interface)

**Yggdrasil API** é a interface exposta pelo **Sidecar** (que roda junto com cada Huginn/Vanir). Ela abstrai a complexidade do Ledger distribuído e Sharding.

## 1. Arquitetura Interna

O Sidecar age como um proxy inteligente de banco de dados.

### 1.1 Visão Modular

```mermaid
graph TD
    Client[App (Huginn)] -- "gRPC Local" --> Sidecar[Yggdrasil Sidecar]

    subgraph Yggdrasil_Sidecar
        GrpcServer[gRPC Server]
        Router[Shard Router]
        Cache[Local Cache (LRU)]
    end

    Sidecar -- "Persist" --> Ledger[(Regional Ledger)]
    Sidecar -- "Query" --> Global[(Global Store)]
```

---

## 2. Especificações da API

### 2.1 Serviço Ledger

Para escritas imutáveis de alto throughput.

```protobuf
service LedgerService {
  // Apenda um evento ao Ledger de forma síncrona
  rpc AppendEvent(EventData) returns (AppendReceipt);

  // Lê estado atual (reconstruído a partir de eventos)
  rpc GetState(Key) returns (StateData);
}

message AppendReceipt {
  uint64 block_height = 1;
  bytes merkle_proof = 2; // Opcional
}
```

### 2.2 Serviço Query (SQL)

Para leituras relacionais complexas (via YugabyteDB).

```protobuf
service QueryService {
  rpc ExecuteSQL(SqlQuery) returns (SqlRows);
}
```

---

## 3. Lógica de Dados

### 3.1 Stand-in Processing (SiP)

Se o banco central cair, o Sidecar entra em modo **Stand-in**.
Ele aceita escritas, guarda em disco local (buffer criptografado), e responde `OK (Buffered)`. Quando a conexão volta, ele drena o buffer.

---

## 4. Configuração

| Variável         | Tipo | Padrão  | Descrição                 |
| :--------------- | :--- | :------ | :------------------------ |
| `LOCAL_PORT`     | Port | `50051` | Porta gRPC para container |
| `BUFFER_SIZE_MB` | Int  | `512`   | Max buffer SiP            |

---

## 5. Observabilidade

| Nome da Métrica            | Tipo    | Descrição                |
| :------------------------- | :------ | :----------------------- |
| `sidecar_buffer_usage_pct` | Gauge   | % de uso do buffer local |
| `sidecar_query_errors`     | Counter | Erros de SQL/Ledger      |
