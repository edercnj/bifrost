---
id: huginn-controller
title: Huginn Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["huginn-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "RabbitMQ"]
domain: Payments-Controller
owners: ["Bifrost Platform Team"]
status: Draft
---

# Huginn Controller

## 1. Papel e Responsabilidade

O **Huginn Controller** gerencia o ciclo de vida dos componentes Huginn.

### 1.1 Responsabilidades

| Responsabilidade         | Descrição                          |
| :----------------------- | :--------------------------------- |
| **Connector Management** | Gerencia conectores de adquirentes |
| **Configuration Sync**   | Sincroniza configurações           |
| **Health Coordination**  | Coordena health checks             |
| **Scaling Decisions**    | Decide escalonamento               |

---

## 2. Eventos Consumidos

| Evento              | Origem     | Ação                    |
| :------------------ | :--------- | :---------------------- |
| `config.updated`    | Mimir      | Recarrega configurações |
| `connector.health`  | Connectors | Atualiza status         |
| `contract.deployed` | Yggdrasil  | Recarrega contratos     |

---

## 3. Referências

- [Huginn.md](../Huginn.md)
