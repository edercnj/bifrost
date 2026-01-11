---
id: muninn-controller
title: Muninn Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["muninn-v3.0"]
tech_stack: ["Kotlin", "Swift", "C++"]
domain: Client-Controller
owners: ["Bifrost Platform Team"]
status: Draft
---

# Muninn Controller

## 1. Papel e Responsabilidade

O **Muninn Controller** gerencia o ciclo de vida do SDK.

### 1.1 Responsabilidades

| Responsabilidade          | Descrição                          |
| :------------------------ | :--------------------------------- |
| **Initialization**        | Inicializa SDK e carrega configs   |
| **Certificate Lifecycle** | Gerencia renovação de certificados |
| **Map Refresh**           | Atualiza mapas periodicamente      |
| **Failover Logic**        | Gerencia failover entre Cells      |

---

## 2. Lifecycle

```mermaid
stateDiagram-v2
    [*] --> Uninitialized
    Uninitialized --> Initializing: init()
    Initializing --> Ready: Certificate Valid
    Initializing --> NeedsActivation: No Certificate
    NeedsActivation --> Activating: activate(code)
    Activating --> Ready: Certificate Issued
    Ready --> Refreshing: Certificate Expiring
    Refreshing --> Ready: Renewed
```

---

## 3. Referências

- [Muninn.md](../Muninn.md)
