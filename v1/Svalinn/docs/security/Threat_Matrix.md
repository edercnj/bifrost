---
id: svalinn-threat-matrix
title: Svalinn Threat Matrix
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# ⚔️ Svalinn Threat Matrix

| Ameaça         | Vetor          | Controle Primário  | Controle Secundário |
| :------------- | :------------- | :----------------- | :------------------ |
| CA Compromise  | Key theft      | Offline Root + HSM | Shamir (3/5)        |
| Cert Forgery   | API abuse      | RBAC + Audit       | Rate limiting       |
| CRL Tampering  | Man-in-middle  | Signature          | Hash verification   |
| Operator Abuse | Insider threat | Quorum             | WORM logging        |
