---
id: brokkr-threat-model
title: Brokkr Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Brokkr Threat Model

**Escopo:** Kubernetes Operator (Cell Management)

## 1. Superfície de Ataque

| Superfície      | Exposição | Criticidade |
| :-------------- | :-------- | :---------- |
| K8s API         | Interno   | Crítica     |
| CRD Definitions | Interno   | Alta        |
| Operator Pod    | Interno   | Alta        |

## 2. Análise STRIDE

### Spoofing

| Vetor                | Controle          |
| :------------------- | :---------------- |
| ServiceAccount abuse | RBAC strict       |
| CRD injection        | Admission webhook |

### Tampering

| Vetor            | Controle           |
| :--------------- | :----------------- |
| CRD manipulation | OPA Gatekeeper     |
| Pod spec change  | GitOps + immutable |

### Elevation of Privilege

| Vetor               | Controle               |
| :------------------ | :--------------------- |
| Cluster admin abuse | Namespace isolation    |
| Operator escape     | Pod Security Standards |

## 3. PCI-DSS

- ✅ 2.2 - Secure config
- ✅ 6.4 - Change control
- ✅ 10.2 - Admin logging
