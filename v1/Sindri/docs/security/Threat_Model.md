---
id: sindri-threat-model
title: Sindri Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Sindri Threat Model

**Escopo:** Infrastructure Provisioner (Stamps)

## 1. Superfície de Ataque

| Superfície        | Exposição | Criticidade |
| :---------------- | :-------- | :---------- |
| Provisioning API  | Privado   | Crítica     |
| Cloud Credentials | Interno   | Crítica     |
| Terraform State   | Interno   | Crítica     |

## 2. Análise STRIDE

### Spoofing

| Vetor                  | Controle        |
| :--------------------- | :-------------- |
| Operator impersonation | MFA + OIDC      |
| Cloud API abuse        | Least privilege |

### Tampering

| Vetor            | Controle          |
| :--------------- | :---------------- |
| State corruption | Encrypted state   |
| Config injection | GitOps + approval |

### Information Disclosure

| Vetor               | Controle         |
| :------------------ | :--------------- |
| Credential exposure | Vault + rotation |
| State file leak     | Encryption + ACL |

### Elevation of Privilege

| Vetor             | Controle             |
| :---------------- | :------------------- |
| Cloud admin abuse | Maker/Checker        |
| Stamp takeover    | Multi-party approval |

## 3. PCI-DSS

- ✅ 2.2 - Secure config
- ✅ 7.2 - Access systems
- ✅ 10.2 - Admin logging
