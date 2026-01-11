---
id: bifrost-controller
title: Bifrost Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["bifrost-v3.0"]
tech_stack: ["Go 1.22", "Kubernetes Operator SDK"]
domain: Platform-Operations
owners: ["Bifrost Platform Team"]
status: Draft
---

# Bifrost Controller

## 1. Papel e Responsabilidade

O **Bifrost Controller** é o orquestrador global que coordena operações cross-stamp e gerencia o ciclo de vida da plataforma.

### 1.1 Responsabilidades

| Responsabilidade         | Descrição                                  |
| :----------------------- | :----------------------------------------- |
| **Global Coordination**  | Coordena operações entre múltiplos Stamps  |
| **Health Aggregation**   | Agrega saúde de todos os subsistemas       |
| **Event Routing**        | Roteia eventos globais entre componentes   |
| **Lifecycle Management** | Gerencia ciclo de vida de recursos globais |

---

## 2. Arquitetura

```mermaid
C4Container
    title Bifrost Controller Architecture

    Container(controller, "Bifrost Controller", "Go/K8s Operator", "Global Coordinator")

    Container_Ext(sindri, "Sindri", "Stamp Provisioning")
    Container_Ext(heimdall, "Heimdall", "Topology")
    Container_Ext(vanir, "Vanir", "Master Data")
    Container_Ext(rabbit, "RabbitMQ", "Event Bus")

    Rel(controller, sindri, "Coordinates")
    Rel(controller, heimdall, "Publishes")
    Rel(controller, vanir, "Queries")
    Rel(controller, rabbit, "Events")
```

---

## 3. CRDs Gerenciados

| CRD                 | Descrição                             |
| :------------------ | :------------------------------------ |
| `BifrostPlatform`   | Estado global da plataforma           |
| `GlobalPolicy`      | Políticas aplicadas a todos os Stamps |
| `MaintenanceWindow` | Janelas de manutenção programadas     |

---

## 4. Referências

- [Bifrost.md](../Bifrost.md)
- [Sindri.md](../../../Sindri/docs/Sindri.md)
