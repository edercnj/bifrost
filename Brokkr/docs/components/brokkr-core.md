---
id: brokkr-core
title: Brokkr Core
type: Component-Architecture
version: 3.0.0
compatibility: ["brokkr-v3.0"]
tech_stack: ["Go 1.22", "Kubernetes API"]
domain: Infrastructure-Core
owners: ["Bifrost Platform Team"]
status: Draft
---

# Brokkr Core

## 1. Papel e Responsabilidade

O **Brokkr Core** contém a lógica de negócio do operator.

### 1.1 Responsabilidades

| Responsabilidade      | Descrição                   |
| :-------------------- | :-------------------------- |
| **Cell Template**     | Define template de Cells    |
| **Resource Schema**   | Schema de recursos por Cell |
| **Placement Logic**   | Lógica de placement         |
| **Mitosis Algorithm** | Algoritmo de split de Cells |

---

## 2. Cell Template

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: Cell
metadata:
  name: cell-merchant-001
spec:
  template: default
  tenant: merchant-001
  resources:
    huginn:
      replicas: 2
      resources:
        requests: { cpu: "500m", memory: "1Gi" }
    sidecar:
      cacheSize: "2Gi"
```

---

## 3. Referências

- [Brokkr.md](../Brokkr.md)
