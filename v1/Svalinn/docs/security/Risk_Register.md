---
id: svalinn-risk-register
title: Svalinn Risk Register
version: 1.0.0
generated_at: 2026-01-11
status: Active
---

# 📋 Svalinn Risk Register

| ID       | Risco                 | Prob      | Impacto | Score | Mitigação             |
| :------- | :-------------------- | :-------- | :------ | :---- | :-------------------- |
| SVA-R001 | Root CA Compromise    | Mto Baixa | Crítico | 5     | Offline + Shamir      |
| SVA-R002 | Int CA Compromise     | Mto Baixa | Crítico | 5     | HSM + rotation        |
| SVA-R003 | Vault Sealed          | Baixa     | Alto    | 6     | Multi-operator unseal |
| SVA-R004 | CRL Stale             | Média     | Alto    | 7     | Monitoring + alerts   |
| SVA-R005 | Unauthorized Issuance | Mto Baixa | Crítico | 5     | RBAC + Audit          |
