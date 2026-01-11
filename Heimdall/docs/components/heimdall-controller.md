---
id: heimdall-controller
title: Heimdall Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["heimdall-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "RabbitMQ"]
domain: Discovery-Controller
owners: ["Bifrost Platform Team"]
status: Draft
---

# Heimdall Controller

## 1. Papel e Responsabilidade

O **Heimdall Controller** gerencia o ciclo de vida dos mapas e coordena atualizações.

### 1.1 Responsabilidades

| Responsabilidade           | Descrição                     |
| :------------------------- | :---------------------------- |
| **Event Listener**         | Escuta eventos de topologia   |
| **Map Orchestration**      | Orquestra geração de mapas    |
| **Cache Coordination**     | Coordena invalidação de cache |
| **Seed Server Management** | Gerencia Seed Servers         |

---

## 2. Eventos Consumidos

| Evento                   | Origem | Ação                          |
| :----------------------- | :----- | :---------------------------- |
| `cell.up`                | Brokkr | Atualiza mapa com nova Cell   |
| `cell.down`              | Brokkr | Remove Cell dos mapas         |
| `merchant.home_assigned` | Vanir  | Gera mapa para merchant       |
| `stamp.draining`         | Sindri | Atualiza mapas (remove stamp) |

---

## 3. Referências

- [Heimdall.md](../Heimdall.md)
- [heimdall-core.md](./heimdall-core.md)
