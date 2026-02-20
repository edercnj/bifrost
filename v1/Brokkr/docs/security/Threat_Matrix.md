---
id: brokkr-threat-matrix
title: Brokkr Threat Matrix
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# ⚔️ Brokkr Threat Matrix

| Ameaça           | Vetor         | Controle Primário | Controle Secundário |
| :--------------- | :------------ | :---------------- | :------------------ |
| CRD Injection    | API abuse     | OPA Gatekeeper    | RBAC                |
| Container Escape | Operator pod  | Pod Security      | Seccomp             |
| Rogue Cell       | Malicious CRD | Admission webhook | Audit               |
| Config Tampering | GitOps bypass | Immutable config  | Review              |
