---
id: vanir-controller
title: Vanir Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "RabbitMQ"]
domain: MasterData-Controller
owners: ["Bifrost Platform Team"]
status: Draft
---

# Vanir Controller

## 1. Papel e Responsabilidade

O **Vanir Controller** orquestra operações de Master Data.

### 1.1 Responsabilidades

| Responsabilidade            | Descrição                        |
| :-------------------------- | :------------------------------- |
| **Placement Engine**        | Decide Home Stamp para merchants |
| **Replication Coordinator** | Coordena replicação para Stamps  |
| **Event Publishing**        | Publica eventos de mudança       |
| **Data Integrity**          | Garante integridade de dados     |

---

## 2. Eventos Publicados

| Evento                   | Descrição                |
| :----------------------- | :----------------------- |
| `merchant.created`       | Novo merchant cadastrado |
| `merchant.suspended`     | Merchant suspenso        |
| `merchant.home_assigned` | Home Stamp atribuído     |
| `terminal.provisioned`   | Terminal provisionado    |

---

## 3. Placement Rules

```mermaid
flowchart TD
    New[Novo Merchant] --> Rules{Placement Rules}
    Rules --> Geo[Geo: País/Estado]
    Rules --> Capacity[Capacidade do Stamp]
    Rules --> Affinity[Afinidade de negócio]
    Geo --> Select[Seleciona Stamp]
    Capacity --> Select
    Affinity --> Select
    Select --> Assign[Atribui Home Stamp]
```

---

## 4. Referências

- [Vanir.md](../Vanir.md)
