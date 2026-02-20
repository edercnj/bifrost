---
id: sindri-api
title: Sindri API (Provisioner)
type: Component-Architecture
version: 3.0.0
compatibility: ["sindri-v3.0"]
tech_stack: ["Java 21", "Quarkus", "gRPC", "Protobuf"]
domain: Infrastructure-API
owners: ["Bifrost DevOps Team"]
status: Final
---

# Sindri API (Provisioner)

**Sindri API** expõe as capacidades de infraestrutura para o restante da
plataforma. É consumida principalmente pelo `Bifrost Controller` e pela CLI de
Ops.

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    Client[Bifrost Controller] -- "gRPC: CreateStamp" --> API[Sindri API]
    API -- "Valida Quota" --> QuotaMgr
    API -- "Enfileira Job" --> JobQueue[Redis Queue]

    Worker[Sindri Worker] -- "Pop Job" --> JobQueue
    Worker -- "Executa Terraform" --> TF[Terraform Core]
```

---

## 2. Especificações da API (gRPC)

### 2.1 Serviço: `InfraService`

```protobuf
service InfraService {
  // Cria um novo Cluster físico
  rpc CreateStamp(StampRequest) returns (JobStatus);

  // Destrói (com verificação de segurança)
  rpc DestroyStamp(StampID) returns (JobStatus);

  // Lista infraestrutura disponível
  rpc ListStamps(Filter) returns (StampList);
}

message StampRequest {
  string region = 1; // "br-se1"
  string provider = 2; // "aws"
  string size = 3; // "large"
}
```

### 2.2 Serviço: `CapacityService`

```protobuf
service CapacityService {
  // Retorna métricas de alocação de recursos
  rpc GetClusterStats(Filter) returns (ClusterStats);
}
```

---

## 3. Lógica de Dados

### 3.1 Gerenciamento de Jobs Assíncronos

Provisionar infraestrutura leva minutos (ou horas). A API nunca bloqueia.

1. **Request**: Cliente pede `CreateStamp`.
2. **Accept**: API retorna `Job ID: 123` e status `PENDING`.
3. **Process**: Worker inicia Terraform.
4. **Polling**: Cliente consulta `GetJobStatus(123)`.

---

## 4. Configuração

| Variável     | Tipo | Padrão | Descrição                           |
| :----------- | :--- | :----- | :---------------------------------- |
| `GRPC_PORT`  | Port | `9090` | Porta do Serviço (Netty)            |
| `REDIS_ADDR` | Host | -      | Fila de Jobs (Quarkus Redis Client) |

---

## 5. Observabilidade

| Nome da Métrica           | Tipo    | Descrição                  |
| :------------------------ | :------ | :------------------------- |
| `sindri_api_jobs_queued`  | Gauge   | Tamanho da fila de backlog |
| `sindri_api_job_failures` | Counter | Falhas de provisionamento  |
