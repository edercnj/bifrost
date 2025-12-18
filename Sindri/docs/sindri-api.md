---
id: sindri-api
title: Sindri API (The Interface)
type: Component-Architecture
version: 2.3.0
compatibility: ["sindri-controller-v2.3"]
tech_stack: ["Go 1.22", "REST", "OpenAPI", "OIDC"]
domain: Infrastructure-Core
owners: ["Platform Engineering Team"]
status: Draft
---

**Tipo:** Componente (Management API)
**Responsabilidade:** Porta de entrada para operadores humanos (SRE/Platform Engineers) e sistemas de governança interagirem com a infraestrutura global. Permite aplicar políticas, forçar rotações e visualizar o estado da frota.

---

## 1. Visão Geral

O **Sindri API** é a interface "segura" para o caos. Enquanto o Controller é a máquina que opera, a API é o painel de controle. Ela valida permissões, audita intenções e traduz comandos administrativos em recursos Kubernetes que o Controller entende.

### 1.1 Responsabilidades

1. **Policy Management (Interface de Governança):**

   - Recebe atualizações na `InfrastructurePolicy` (ex: "Mudança de versão do K8s" ou "Aumento de Budget").
   - Valida a sintaxe e a semântica (ex: "Não permitir minStamps < 1").
   - **Trigger Padrão:** Ocorre raramente (Deploy de versões).

2. **Manual Overrides (Freio de Emergência):**

   - Permite que um SRE force a rotação de um Stamp específico (`ForceRotation`).
   - Permite pausar o auto-scaling em caso de incidentes (`EmergencyHalt`).

3. **Fleet State Inspection (Read-Only):**

   - Agrega o status de todos os Stamps globais em uma view unificada JSON para dashoboards e CLI.

4. **Audit Integration:**
   - Registra quem mudou o que e quando. Fundamental para conformidade em infraestrutura crítica.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Sindri API

    Person(sre, "SRE Operator", "Usa CLI/Portal")

    Container_Boundary(sindri_api_boundary, "Sindri Management Plane") {
        Container(api_server, "API Server", "Go/Gin", "REST API Endpoint")
        Container(auth_middleware, "Auth Guard", "Middleware", "Valida JWT/OIDC")
        Container(policy_validator, "Policy Validator", "Go", "Regras de Negócio de Config")
        Container(k8s_client, "K8s Client", "Go", "Grava CRDs no Control Plane")
    }

    System_Ext(keycloak, "Keycloak", "Identity Provider (SREs)")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Audit Local")
    System_Ext(k8s_cp, "K8s Control Plane", "Armazena CRDs")

    Rel(sre, api_server, "1. Update Policy / Get Status", "HTTPS/REST")
    Rel(api_server, auth_middleware, "2. Authenticate")
    Rel(auth_middleware, keycloak, "Validate Token", "OIDC")
    Rel(api_server, policy_validator, "3. Validate Logic")
    Rel(api_server, sidecar, "4. Audit Log", "gRPC")
    Rel(api_server, k8s_cp, "5. Apply CRD (InfrastructurePolicy)", "K8s API")
```

---

## 3. Fluxos de Uso

### 3.1 Atualização de Política (Deploy de Versão)

Quando a Platform Engineering decide atualizar a versão do Kubernetes globalmente.

1. **SRE:** Envia `PUT /policies/br-region` com `{ "k8sVersion": "1.30.0" }`.
2. **API:** Valida se `1.30.0` é uma versão homologada e suportada pelo CAPI.
3. **API:** Aplica a mudança no CRD `InfrastructurePolicy` no cluster de gestão.
4. **Efeito:** O **Sindri Controller** (assincronamente) detecta a mudança e inicia a estratégia de _Rolling Update_ ou _Blue/Green_ dos Stamps daquela região para atingir a nova conformidade.

### 3.2 Force Rotation (Manutenção Corretiva)

Quando um Stamp específico apresenta comportamento degradado (ex: "Stamp-BR-02" com problemas de rede física na AWS).

1. **SRE:** Envia `POST /stamps/stamp-br-02/rotate` com razão "Degradação de Hardware".
2. **API:** Marca o Stamp com annotation `sindri.io/rotation-requested: "true"`.
3. **Efeito:** O **Sindri Controller** vê a anotação, prioriza a criação de um substituto e inicia a drenagem do Stamp problemático imediatamente.

### 3.3 Command Propagation (API -> Controller)

A API não toca na infraestrutura diretamente. Ela apenas declara "intenções" no Kubernetes (Control Plane), que são satisfeitas assincronamente pelo Controller.

```mermaid
sequenceDiagram
    autonumber
    participant Client as SRE/CLI
    participant API as Sindri API
    participant K8s as K8s API Server
    participant Controller as Sindri Controller

    Note over Client, API: 1. Intenção (Síncrono)
    Client->>API: POST /stamps/br-01/rotate
    API->>API: Valida Permissões (RBAC)
    API->>K8s: Patch(Stamp, Annotation="rotate=true")
    K8s-->>API: OK (Resource Updated)
    API-->>Client: 202 Accepted (Operation Queued)

    Note over K8s, Controller: 2. Reconciliação (Assíncrono)
    Controller->>K8s: Watch Event (Modified)
    K8s-->>Controller: Stamp br-01 changed

    Controller->>Controller: Check Annotations
    Note right of Controller: Detecta pedido de rotação
    Controller->>Controller: SetState(DRAINING)

    Controller->>K8s: Update Status (Phase=Draining)
```

> **Garantia de Entrega:** Como o estado é persistido no etcd (via K8s API), mesmo que o Controller esteja reiniciando no momento do POST, ele lerá a intenção assim que subir (_Level Triggered_).

---

## 4. Endpoints (Resumo)

A documentação completa (OpenAPI) deve ser consultada em `/docs/openapi.yaml`.

| Método | Caminho                         | Descrição                                                 | Permissão  |
| :----- | :------------------------------ | :-------------------------------------------------------- | :--------- |
| `GET`  | `/v1/status`                    | Retorna visão agregada da saúde da frota global.          | `reader`   |
| `GET`  | `/v1/policies`                  | Lista políticas ativas por região.                        | `reader`   |
| `PUT`  | `/v1/policies/{region}`         | Atualiza parâmetros de infraestrutura (versão, limites).  | `admin`    |
| `POST` | `/v1/stamps/{id}/rotate`        | Força a rotação (reciclagem) de um Stamp.                 | `operator` |
| `POST` | `/v1/emergency/halt`            | Para todo provisionamento automático (Panic Button).      | `admin`    |
| `POST` | `/v1/regions/{region}/evacuate` | Remove tráfego de uma região inteira (Disaster Recovery). | `admin`    |

---

## 5. Observabilidade

| Métrica                         | Tipo    | Descrição                                       |
| :------------------------------ | :------ | :---------------------------------------------- |
| `sindri_api_requests_total`     | Counter | Total de requisições recebidas (status/method). |
| `sindri_policy_updates_total`   | Counter | Número de atualizações de política aplicadas.   |
| `sindri_manual_overrides_total` | Counter | Número de ações manuais (rotações forçadas).    |

---

## 6. Referências

- **[sindri-controller](./sindri-controller.md):** O componente que executa as ordens dadas via API.
- **Sindri.md:** Documentação arquitetural principal.
