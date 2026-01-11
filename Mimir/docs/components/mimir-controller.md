---
id: mimir-controller
title: Mimir Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["mimir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "RabbitMQ"]
domain: Protocol-Controller
owners: ["Bifrost Platform Team"]
status: Draft
---

# Mimir Controller

## 1. Papel e Responsabilidade

O **Mimir Controller** gerencia o ciclo de vida dos protocolos de pagamento.

### 1.1 Responsabilidades

| Responsabilidade    | Descrição                           |
| :------------------ | :---------------------------------- |
| **Protocol Sync**   | Sincroniza protocolos com bandeiras |
| **BIN Updates**     | Atualiza tabelas de BIN             |
| **CAPK Management** | Gerencia chaves públicas            |
| **TAC Updates**     | Atualiza Terminal Action Codes      |

---

## 2. Jobs

| Job                 | Frequência | Descrição            |
| :------------------ | :--------- | :------------------- |
| `sync-bin-tables`   | Diário     | Sincroniza BINs      |
| `update-capk`       | Semanal    | Atualiza CAPKs       |
| `refresh-protocols` | Mensal     | Recarrega protocolos |

---

## 3. Referências

- [Mimir.md](../Mimir.md)
