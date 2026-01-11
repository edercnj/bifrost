---
id: brokkr-api
title: Brokkr API
type: Component-Architecture
version: 3.0.0
compatibility: ["brokkr-v3.0"]
tech_stack: ["Go 1.22", "Kubernetes API", "gRPC"]
domain: Infrastructure-API
owners: ["Bifrost Platform Team"]
status: Draft
---

# Brokkr API

## 1. Papel e Responsabilidade

O **Brokkr API** expõe operações de gerenciamento de Cells.

### 1.1 Responsabilidades

| Responsabilidade     | Descrição                     |
| :------------------- | :---------------------------- |
| **Cell Queries**     | Consulta status de Cells      |
| **Cell Operations**  | Operações CRUD de Cells       |
| **Metrics Exposure** | Expõe métricas do operator    |
| **Webhook Handlers** | Processa webhooks de admissão |

---

## 2. CRDs

| CRD             | Descrição                      |
| :-------------- | :----------------------------- |
| `Cell`          | Define uma célula de negócio   |
| `CellTemplate`  | Template para criação de Cells |
| `CellMigration` | Migração de Cells entre Stamps |

---

## 3. Referências

- [Brokkr.md](../Brokkr.md)
