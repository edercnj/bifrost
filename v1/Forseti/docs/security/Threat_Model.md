---
id: forseti-threat-model
title: Forseti Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Forseti Threat Model

**Escopo:** Financial Settlement Engine

## 1. Superfície de Ataque

| Superfície        | Exposição | Criticidade |
| :---------------- | :-------- | :---------- |
| Settlement API    | Privado   | Crítica     |
| Ledger DB         | Privado   | Crítica     |
| Bank Integrations | Parceiros | Crítica     |

## 2. Análise STRIDE

### Spoofing

| Vetor                    | Controle            |
| :----------------------- | :------------------ |
| Settlement request forge | Digital signature   |
| Bank API impersonation   | mTLS + IP whitelist |

### Tampering

| Vetor               | Controle               |
| :------------------ | :--------------------- |
| Ledger manipulation | Immutable entries      |
| Amount modification | Multi-party validation |

### Repudiation

| Vetor                    | Controle               |
| :----------------------- | :--------------------- |
| Settlement denial        | Cryptographic receipts |
| Adjustment without trail | Complete audit log     |

### Information Disclosure

| Vetor               | Controle         |
| :------------------ | :--------------- |
| Financial data leak | Field encryption |
| Report exposure     | RBAC + DLP       |

## 3. PCI-DSS

- ✅ 3.4 - Data protection
- ✅ 7.1 - Access control
- ✅ 10.2 - Activity logging
