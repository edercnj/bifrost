---
id: forseti-controller
title: Forseti Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["forseti-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "RabbitMQ"]
domain: Settlement-Controller
owners: ["Bifrost Platform Team"]
status: Draft
---

# Forseti Controller

## 1. Papel e Responsabilidade

O **Forseti Controller** orquestra os processos de liquidação.

### 1.1 Responsabilidades

| Responsabilidade        | Descrição                     |
| :---------------------- | :---------------------------- |
| **Schedule Management** | Gerencia agenda de liquidação |
| **Bank Integration**    | Coordena integração bancária  |
| **Retry Logic**         | Gerencia retentativas         |
| **Notifications**       | Envia notificações de status  |

---

## 2. Jobs Agendados

| Job                     | Frequência   | Descrição                   |
| :---------------------- | :----------- | :-------------------------- |
| `calculate-receivables` | Diário 00:00 | Calcula recebíveis T+N      |
| `process-settlements`   | Diário 06:00 | Processa liquidações do dia |
| `reconcile`             | Diário 22:00 | Reconcilia com adquirentes  |

---

## 3. Referências

- [Forseti.md](../Forseti.md)
