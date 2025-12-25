---
id: svalinn-opa-sidecar
title: Svalinn OPA Sidecar Spec
type: Component-Architecture
version: 1.1.0 (Bifrost-Integrated)
tech_stack: ["OPA v0.68+", "Rego", "gRPC", "Go 1.22"]
compatibility: ["huginn-v2.2", "yggdrasil-v2.2", "svalinn-v2.3"]
status: Draft
---

# 🛡️ Svalinn OPA Sidecar

## 1. Visão Geral

O **Svalinn OPA Sidecar** é o "cérebro de autorização" local do Pod **Huginn**. Ele atua como um **Policy Decision Point (PDP)** distribuído, permitindo que as decisões de negócio e segurança (como limites de crédito, status de lojista e integridade de dispositivo) sejam tomadas em latência sub-milissegundo sem chamadas externas ao Control Plane Global.

### 1.1 Papel na Unidade de Sobrevivência (Survival Unit)

Seguindo o princípio de resiliência do Bifrost, este componente garante que, mesmo em caso de isolamento do Stamp regional, o Huginn continue autorizando transações com base no último "Bundle de Políticas" assinado e baixado do MinIO Global.

---

## 2. Topologia do Pod (Deployment)

O componente é injetado como um container lateral no mesmo Pod do serviço **Huginn**, compartilhando o ciclo de vida e a rede (localhost).

```mermaid
graph LR
    subgraph Huginn_Pod ["📦 Huginn Pod (Cell Context)"]
        direction TB
        Huginn["🐦 Huginn Core<br/>(Business Logic)"]
        Yggdrasil["🧭 Yggdrasil Sidecar<br/>(Data/SiP)"]
        SvalinnOPA["🛡️ Svalinn OPA<br/>(Policy Engine)"]
    end

    Huginn -- "gRPC (localhost:50051)" --> SvalinnOPA
    Huginn -- "gRPC (localhost:50052)" --> Yggdrasil
    SvalinnOPA -- "Polling HTTPS/S3" --> MinIO["🪣 MinIO Global<br/>(Bundle Store)"]
```

---

## 3. Propostas de Regras Rego (Domínio Bifrost)

Abaixo estão as regras fundamentais para o ecossistema de pagamentos, utilizando dados injetados via bundles (metadados de Merchants) e input da transação.

### 3.1 Política de Autorização de Transação (`bifrost.authz.payment`)

Esta regra valida o triângulo de confiança: Status do Merchant, Limites de Valor e Integridade do Dispositivo.

```rego
package bifrost.authz.payment

import future.keywords.if

# Bloqueio padrão (Deny by Default)
default allow = false
default reason = "DENIED_BY_DEFAULT"

# Regra principal de autorização
allow if {
    merchant_is_active
    device_is_authorized
    transaction_within_limits
    not system_maintenance_active
}

# 1. Validação de Status via Vanir (Master Data embutido no Bundle)
merchant_is_active if {
    data.merchants[input.merchant_id].status == "ACTIVE"
} else {
    reason := "MERCHANT_SUSPENDED_OR_INACTIVE"
}

# 2. Validação de Dispositivo (Identidade Svalinn)
device_is_authorized if {
    # Verifica se o ID do dispositivo não consta na lista de revogação (CRL)
    not data.revoked_devices[input.device_id]
} else {
    reason := "DEVICE_REVOKED_OR_STOLEN"
}

# 3. Validação de Limites Transacionais
transaction_within_limits if {
    limit := data.merchants[input.merchant_id].limits.max_per_tx
    input.amount <= limit
} else {
    reason := "TRANSACTION_AMOUNT_EXCEEDED"
}

# 4. Kill-switch Global ou por Cell
system_maintenance_active if {
    data.cells[input.cell_id].maintenance_mode == true
}
```

### 3.2 Política de Identidade de Carga de Trabalho (Workload Identity)

Garante que apenas o Huginn possa realizar operações de escrita no **Yggdrasil Sidecar**.

```rego
package bifrost.authz.workload

import future.keywords.if

default allow = false

# Permite acesso se o SPIFFE ID do chamador for o Huginn da mesma Cell
allow if {
    input.source_spiffe_id == concat("", ["spiffe://bifrost.io/ns/", input.cell_namespace, "/sa/huginn"])
    input.method == "AppendEvent"
}
```

---

## 4. Contrato de Interface (Protobuf)

O Huginn utiliza gRPC para consultar o OPA, garantindo tipagem forte e performance superior ao HTTP/JSON.

```proto
syntax = "proto3";

package bifrost.security.svalinn.v1;

import "google/protobuf/struct.proto";

service PolicyService {
  // Avaliação síncrona de permissão antes de processar o pagamento
  rpc CheckPermission(CheckPermissionRequest) returns (CheckPermissionResponse);
}

message CheckPermissionRequest {
  string trace_id = 1;
  string merchant_id = 2;
  string device_id = 3;
  double amount = 4;
  string policy_path = 5; // ex: "bifrost.authz.payment"
}

message CheckPermissionResponse {
  bool allow = 1;
  string reason = 2;
  string policy_version = 3; // Versão do bundle usado na decisão
}
```

---

## 5. Ciclo de Vida do Bundle

1. **Publicação:** O **Svalinn Core** (Global) agrega dados do **Vanir** e **Svalinn Audit DB**, gerando um arquivo `bundle.tar.gz` assinado digitalmente.
2. **Distribuição:** O bundle é carregado no **MinIO Global**.
3. **Sincronização:** O Sidecar OPA realiza polling (ou recebe via webhook) o novo bundle, validando a assinatura do Svalinn antes de carregar em memória.

---

## 6. Observabilidade (Métricas RED)

| Métrica                  | Descrição                                             | Alerta Crítico  |
| :----------------------- | :---------------------------------------------------- | :-------------- |
| `opa_decision_latency`   | Tempo de avaliação Rego.                              | > 5ms (p95)     |
| `opa_bundle_age_seconds` | Tempo desde a última sincronização bem-sucedida.      | > 600s (10 min) |
| `opa_decision_deny_rate` | Taxa de negações (possível ataque ou erro de config). | > 15% de desvio |

---

**Referências:**

- [svalinn-pki-service](./Svalinn.md)
- [bifrost-platform](./Bifrost.md)
- [svalinn-opa-global](./svalinn-opa.md)
