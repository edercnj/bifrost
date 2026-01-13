---
id: mimir-api
title: Mimir API (Parameter Gateway)
type: Component-Architecture
version: 3.0.0
compatibility: ["mimir-v3.0"]
tech_stack: ["Java 21", "gRPC", "Protobuf"]
domain: Config-API
owners: ["Bifrost Mobile Team"]
status: Final
---

# Mimir API (Parameter Gateway)

**Mimir API** é o ponto de contato para terminais baixarem suas configurações. Otimizado para eficiência de banda (apenas deltas).

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Mimir_API ["Mimir API (Quarkus)"]
        Grpc[TerminalConfig Service]
        DiffC[Delta Calculator]

        Client[Terminal] -- "GetConfig(v1)" --> Grpc
        Grpc -- "v1 vs v2" --> DiffC
        DiffC -- "Patch" --> Client
    end

    Grpc -- "Read" --> Redis[(Redis Cache)]
```

---

## 2. Especificações da API

### 2.1 Serviço gRPC: `TerminalConfig`

```protobuf
service TerminalConfig {
  // Long-polling ou Request/Response
  rpc FetchConfig(ConfigRequest) returns (ConfigResponse);

  // Terminal reporta versão aplicada
  rpc ReportStatus(StatusReport) returns (Ack);
}

message ConfigRequest {
  string terminal_id = 1;
  string current_version_hash = 2; // Para checagem de delta
}

message ConfigResponse {
  string new_version_hash = 1;
  bool has_update = 2;
  bytes config_bundle = 3; // JSON comprimido ou Binary diff
}
```

---

## 3. Lógica de Dados

### 3.1 Atualizações Delta (Economia de Dados)

Se o terminal tem versão Hash `A` e a atual é Hash `B`:

1.  API calcula `Diff(A, B)`.
2.  Envia apenas as chaves alteradas.
3.  Terminal aplica patch local.

---

## 4. Configuração

| Variável            | Tipo | Padrão | Descrição       |
| :------------------ | :--- | :----- | :-------------- |
| `MAX_DELTA_SIZE_KB` | Int  | `1024` | Limite de patch |

---

## 5. Observabilidade

| Nome da Métrica             | Tipo    | Descrição                   |
| :-------------------------- | :------ | :-------------------------- |
| `mimir_downloads_total`     | Counter | Downloads completos         |
| `mimir_delta_savings_bytes` | Counter | Bytes economizados por Diff |
