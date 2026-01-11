---
id: brokkr-controller
title: Brokkr Controller (Operator)
type: Component-Architecture
version: 3.0.0
compatibility: ["brokkr-v3.0"]
tech_stack: ["Go 1.22", "Kubernetes Operator SDK", "controller-runtime"]
domain: Infrastructure-Operator
owners: ["Bifrost Platform Team"]
status: Draft
---

# Brokkr Controller

## 1. Papel e Responsabilidade

O **Brokkr Controller** é um Kubernetes Operator que gerencia o ciclo de vida de Cells.

### 1.1 Responsabilidades

| Responsabilidade          | Descrição                           |
| :------------------------ | :---------------------------------- |
| **Cell Reconciliation**   | Reconcilia estado desejado vs atual |
| **Namespace Creation**    | Cria namespaces para Cells          |
| **Resource Provisioning** | Provisiona recursos K8s             |
| **Health Monitoring**     | Monitora saúde das Cells            |

---

## 2. Reconciliation Loop

```mermaid
flowchart TD
    Watch[Watch Cell CRD] --> Reconcile
    Reconcile --> Check{Cell Exists?}
    Check -- No --> Create[Create Namespace + Resources]
    Check -- Yes --> Compare{Spec Changed?}
    Compare -- Yes --> Update[Update Resources]
    Compare -- No --> Health[Check Health]
    Create --> Status[Update Status]
    Update --> Status
    Health --> Status
    Status --> Watch
```

---

## 3. Referências

- [Brokkr.md](../Brokkr.md)
