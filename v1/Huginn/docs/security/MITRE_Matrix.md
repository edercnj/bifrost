---
id: huginn-mitre-matrix
title: Huginn MITRE ATT&CK Matrix
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🎯 Huginn MITRE ATT&CK Matrix

| Técnica                           | ID    | Relevância | Mitigação              |
| :-------------------------------- | :---- | :--------- | :--------------------- |
| Valid Accounts                    | T1078 | Alta       | mTLS + SPIFFE          |
| Exploit Public-Facing Application | T1190 | Alta       | Input validation       |
| Container Administration Command  | T1609 | Média      | RBAC estrito           |
| Account Manipulation              | T1098 | Média      | Audit logs             |
| Unsecured Credentials             | T1552 | Média      | Vault + rotation       |
| Remote Services                   | T1021 | Alta       | mTLS obrigatório       |
| Data Manipulation                 | T1565 | Alta       | Merkle proofs          |
| Financial Theft                   | T1657 | Alta       | Multi-layer validation |
