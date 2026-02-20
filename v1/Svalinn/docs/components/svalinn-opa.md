---
id: svalinn-opa-sidecar
title: Svalinn OPA Sidecar Spec
type: Component-Architecture
version: 1.2.0 (Bifrost-Integrated)
tech_stack: ["OPA v0.68+", "Rego", "gRPC", "Go 1.22"]
compatibility: ["huginn-v2.2", "yggdrasil-v2.2", "svalinn-v2.3"]
status: Approved
---

## 🛡️ Svalinn OPA Sidecar: Especificação de Autorização

## 1. Definições Fundamentais: OPA e Rego

Para garantir o alinhamento técnico no projeto Bifrost, este componente
baseia-se em dois pilares fundamentais:

### 1.1 O que é o Open Policy Agent (OPA)?

O OPA é um motor de políticas de código aberto, de uso geral, que desacopla a
tomada de decisão da lógica de negócio.

- **Policy Decision Point (PDP):** Ele atua como uma autoridade local que
  responde "sim" ou "não" para requisições.
- **Desempenho Crítico:** No Bifrost, ele é executado como sidecar para garantir
  decisões em latência sub-milissegundo.
- **Independência:** Permite que o serviço Huginn continue operando mesmo se o
  plano de controle global estiver inacessível (Modo de Sobrevivência).

### 1.2 O que é a Linguagem Rego?

Rego é a linguagem de consulta declarativa do OPA, inspirada no Datalog.

- **Declarativa:** Você descreve _o que_ a política deve permitir, não _como_
  processar a lógica.
- **Focada em Dados:** Trata entradas (JSON) e dados externos (Bundles) como
  cidadãos de primeira classe.
- **Hierárquica:** Ideal para navegar em estruturas complexas de metadados de
  lojistas (Merchants) e configurações de células de processamento.

---

## 2. Visão Geral e Topologia

O **Svalinn OPA Sidecar** é o cérebro de autorização local do Pod **Huginn**.

### 2.1 Topologia do Pod (Deployment)

O componente é injetado como um container lateral, compartilhando o ciclo de
vida e o contexto de rede (localhost) com o Huginn.

```mermaid
graph LR
    subgraph Huginn_Pod ["📦 Huginn Pod (Cell Context)"]
        direction TB
        Huginn["🐦 Huginn Core<br/>(Business Logic)"]
        SvalinnOPA["🛡️ Svalinn OPA<br/>(Policy Engine)"]
    end

    Huginn -- "gRPC (localhost:50051)" --> SvalinnOPA
    SvalinnOPA -- "Polling HTTPS/S3" --> MinIO["🪣 MinIO Global<br/>(Bundle Store)"]
```

---

## 3. Políticas Rego Refatoradas (REST & gRPC)

Abaixo estão as regras fundamentais ajustadas para representar padrões de
mercado e a lógica do domínio Bifrost.

### 3.1 Política para API REST (Autorização de Transação)

Esta política valida o fluxo de pagamento simulando uma interface RESTful.

```rego
package bifrost.authz.payment

import future.keywords.if

# Bloqueio padrão (Deny by Default)
default allow = false
default reason = "DENIED_BY_DEFAULT"

# Regra principal baseada em Path e Method
allow if {
    input.method == "POST"
    input.path == ["v1", "payments"]
    merchant_is_active
    device_is_authorized
    transaction_within_limits
    not system_maintenance_active
}

# 1. Validação de Status (Data vinda do MinIO Bundle)
merchant_is_active if {
    data.merchants[input.merchant_id].status == "ACTIVE"
} else {
    reason := "MERCHANT_SUSPENDED"
}

# 2. Validação de Dispositivo (Identidade Svalinn)
device_is_authorized if {
    not data.revoked_devices[input.device_id] # Verifica lista de revogação
} else {
    reason := "DEVICE_REVOKED"
}

# 3. Validação de Limites Transacionais
transaction_within_limits if {
    limit := data.merchants[input.merchant_id].limits.max_per_tx
    input.amount <= limit
} else {
    reason := "LIMIT_EXCEEDED"
}

# 4. Kill-switch Global ou por Cell
system_maintenance_active if {
    data.cells[input.cell_id].maintenance_mode == true
}
```

### 3.2 Política para gRPC (Workload Identity)

Garante que apenas identidades autorizadas acessem métodos específicos entre
sidecars.

```rego
package bifrost.authz.workload

import future.keywords.if

default allow = false

# Permite acesso se o SPIFFE ID e o método gRPC forem válidos
allow if {
    input.full_method == "/bifrost.storage.v1.YggdrasilService/AppendEvent"
    is_valid_huginn_identity
}

is_valid_huginn_identity if {
    expected_id := concat("", ["spiffe://bifrost.io/ns/", input.cell_namespace, "/sa/huginn"])
    input.source_spiffe_id == expected_id
}
```

---

## 4. Contrato de Interface (Protobuf)

O Huginn utiliza gRPC para consultar o OPA, garantindo tipagem forte e
performance superior ao HTTP/JSON.

```proto
syntax = "proto3";
package bifrost.security.svalinn.v1;

service PolicyService {
  rpc CheckPermission(CheckPermissionRequest) returns (CheckPermissionResponse);
}

message CheckPermissionRequest {
  string policy_path = 1;     // Ex: "bifrost.authz.payment"
  string method = 2;          // Ex: "POST" ou "FullMethod Name"
  repeated string path = 3;   // Ex: ["v1", "payments"]
  string merchant_id = 4;
  string device_id = 5;
  double amount = 6;
  string source_spiffe_id = 7;
}

message CheckPermissionResponse {
  bool allow = 1;
  string reason = 2;
  string policy_version = 3; // Versão do bundle usado na decisão
}
```

---

## 5. Observabilidade (Métricas RED)

| Métrica                  | Descrição                           | Alerta Crítico  |
| :----------------------- | :---------------------------------- | :-------------- |
| `opa_decision_latency`   | Tempo de avaliação Rego.            | > 5ms (p95)     |
| `opa_bundle_age_seconds` | Tempo desde a última sincronização. | > 600s (10 min) |
| `opa_decision_deny_rate` | Taxa de negações de transações.     | > 15% de desvio |

---

**Referências:**

- [svalinn-pki-service](./Svalinn.md)
- [bifrost-platform](./Bifrost.md)
- [svalinn-opa-global](./svalinn-opa.md)
