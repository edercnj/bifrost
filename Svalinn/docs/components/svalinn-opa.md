---
id: svalinn-opa
title: Svalinn OPA (Policy Engine)
type: Component-Architecture
version: 1.0.0
owner: Security Team
status: Draft
---

## 1. Visão Geral

- **Objetivo:** O **svalinn-opa** é o motor de decisão de políticas (Policy Decision Point - PDP) distribuído da plataforma Bifrost. Ele atua como uma extensão do **Svalinn** (componente de segurança e PKI) para executar a autorização de transações e operações de infraestrutura diretamente na borda (Stamps).
- **Responsabilidades:**
  - **Avaliação de Regras (Rego):** Processar consultas de autorização de alta performance para o Huginn e outros serviços do Stamp.
  - **Sincronização de Bundles:** Consumir pacotes de políticas assinados e distribuídos pelo Svalinn através do MinIO Global.
  - **Decisões Locais (Edge-First):** Garantir latência sub-milissegundo operando como sidecar, permitindo a continuidade do negócio mesmo em cenários de instabilidade do Control Plane (Survival Unit).
  - **Identidade Zero Trust:** Validar o contexto das requisições com base em identidades criptográficas (certificados X.509) emitidas pelo Svalinn.
  - **Fronteiras:** Enquanto o Svalinn é o autorizador global e gestor de PKI no Stamp-MGMT, o svalinn-opa é o executor local daquelas políticas dentro de cada unidade física (Stamp).

---

## 2. Arquitetura

O componente é implantado seguindo a estratégia **Everything on Kubernetes**, operando preferencialmente como um sidecar dentro do mesmo Pod do Huginn para eliminar latência de rede externa.

```mermaid
C4Container
    title Diagrama de Arquitetura - svalinn-opa (Stamp Local)

    System_Boundary(stamp, "Infrastructure Stamp (Regional)") {
        Container(huginn, "Huginn Core", "Go/gRPC", "Orquestrador de pagamentos")
        Container(opa, "svalinn-opa", "OPA Engine", "PDP: Avalia regras em memória")
    }

    System_Boundary(global_cp, "Stamp-MGMT (Control Plane)") {
        Container(svalinn, "Svalinn", "Go", "Gestor de Segurança e Emissor de Políticas")
        ContainerDb(minio, "MinIO Global", "S3", "Hospeda Bundles de Políticas (.tar.gz)")
    }

    Rel(svalinn, minio, "Publica políticas e dados", "S3 API")
    Rel(opa, minio, "Sync de Bundles (Polling)", "HTTPS")
    Rel(huginn, opa, "IsAuthorized?", "gRPC/HTTP")
```

---

## 3. Fluxos de Uso

### 3.1. Autorização de Transação com Limites e Fraude

Este fluxo detalha como o componente avalia uma intenção de mudança de estado (Command) enviada pela API.

```mermaid
sequenceDiagram
    autonumber
    participant H as 🐦 Huginn
    participant O as 🛡️ svalinn-opa
    participant B as 💾 Bundle (Svalinn Data)

    H->>O: Check(action="authorize", amount=5000, merchant_id="M1")
    O->>B: Consulta metadados do Merchant M1
    O->>O: Avalia Rego: Status + Limite de Valor + Fraude
    Note over O: Decisão local sem<br/>chamada intercontinental.
    O-->>H: Resposta: { "allow": true, "reason": "Authorized" }
```

## 3.2. Exemplo de Política Rego (Limites e Status)

Abaixo, um exemplo de regra distribuída pelo Svalinn para o motor local:

```rego
package bifrost.authz

import future.keywords.if

# Bloqueio padrão (Deny by Default)
default allow = false

# Regra: Autorizar se o Merchant estiver ativo e abaixo do limite transacional
allow if {
    input.action == "transaction.authorize"
    merchant_is_active
    not transaction_limit_exceeded
    not is_blacklisted
}

merchant_is_active if {
    data.merchants[input.merchant_id].status == "ACTIVE"
}

# Limite dinâmico vindo do bundle do Svalinn
transaction_limit_exceeded if {
    input.amount > data.merchants[input.merchant_id].limits.max_per_tx
}

is_blacklisted if {
    data.blacklist.devices[input.device_id]
}
```

---

## 4. Interface / API

| Interface                     | Tipo      | Descrição                                           | Permissões            |
| :---------------------------- | :-------- | :-------------------------------------------------- | :-------------------- |
| `POST /v1/data/bifrost/authz` | HTTP/gRPC | Endpoint de decisão para o domínio de pagamentos.   | mTLS (Interno)        |
| `GET /health`                 | HTTP      | Status de prontidão e versão do bundle carregado.   | Público               |
| `POST /v1/data/bifrost/admin` | HTTP      | Consultas de políticas de gestão de infraestrutura. | Admin (Keycloak/OIDC) |

```proto
syntax = "proto3";

package bifrost.security.svalinn.v1;

import "google/protobuf/struct.proto";

// Serviço de decisão de políticas do Svalinn-OPA
service PolicyService {
  // Avalia uma intenção de acesso contra as políticas locais
  rpc CheckPermission(CheckPermissionRequest) returns (CheckPermissionResponse);
}

message CheckPermissionRequest {
  // Identificador único da transação para rastreabilidade
  string trace_id = 1;

  // O domínio/namespace da política (ex: "bifrost.payments")
  string policy_path = 2;

  // Objeto de entrada dinâmico para o motor Rego
  // Deve conter: merchant_id, device_id, action, amount, etc.
  google.protobuf.Struct input = 3;
}

message CheckPermissionResponse {
  // Resultado booleano da avaliação
  bool allow = 1;

  // Código de razão legível (ex: "MERCHANT_SUSPENDED", "LIMIT_EXCEEDED")
  string reason = 2;

  // Metadados adicionais ou obrigações pós-decisão
  google.protobuf.Struct obligations = 3;

  // Versão do bundle de políticas utilizado na decisão
  string policy_version = 4;
}
```

---

## 5. Observabilidade

### Métricas Douradas (RED Method)

| Métrica                                | Descrição                                         | Alvo      |
| :------------------------------------- | :------------------------------------------------ | :-------- |
| `opa_rego_evaluation_duration_seconds` | Tempo de processamento da regra.                  | p95 < 5ms |
| `opa_rego_policy_cache_age`            | Tempo desde a última sincronização com o Svalinn. | < 5min    |

## Logs Estruturados

- Inclusão de `decision_id`, `merchant_id` e `trace_id` em todos os logs de decisão para auditoria no Loki.

## Alertas

- **Crítico:** Caso o componente não consiga baixar novos bundles do MinIO Global por mais de 30 minutos.

---

## 6. Referências

- **Padrão de Componente:** `docs/components/template.md`
- **Arquitetura Global:** `Bifrost.md`
- **ADR Referenciada:** `ADR-BIFROST-10` (Matriz de Autenticação Zero-Trust).
