---
id: sindri-threat-matrix
title: Sindri Threat Matrix
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# ⚔️ Sindri Threat Matrix

| Ameaça           | Vetor          | Controle Primário    | Controle Secundário |
| :--------------- | :------------- | :------------------- | :------------------ |
| Credential Theft | API abuse      | Vault + short TTL    | Rotation            |
| Rogue Stamp      | Operator abuse | Multi-party approval | Audit               |
| State Tampering  | Direct access  | Encryption           | ACL                 |
| Config Injection | GitOps bypass  | Webhook validation   | Review              |
