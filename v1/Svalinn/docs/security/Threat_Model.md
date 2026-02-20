---
id: svalinn-threat-model
title: Svalinn Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Svalinn Threat Model

**Escopo:** PKI Authority & Consensus Authority (PoA)

## 1. Superfície de Ataque

| Superfície       | Exposição | Criticidade |
| :--------------- | :-------- | :---------- |
| Vault PKI Engine | Interno   | Crítica     |
| gRPC Sign API    | Privado   | Crítica     |
| CRL Distribution | Público   | Alta        |

## 2. Análise STRIDE

### Spoofing

| Vetor              | Controle            |
| :----------------- | :------------------ |
| CA impersonation   | Offline Root CA     |
| Validator spoofing | Hardware-bound keys |

### Tampering

| Vetor               | Controle         |
| :------------------ | :--------------- |
| Certificate forging | HSM protection   |
| CRL manipulation    | Signature + Hash |

### Repudiation

| Vetor             | Controle            |
| :---------------- | :------------------ |
| Unsigned issuance | Audit log (WORM)    |
| Key ceremony      | Multi-party witness |

### Information Disclosure

| Vetor              | Controle                |
| :----------------- | :---------------------- |
| Private key leak   | HSM/Vault storage       |
| Shamir share theft | Geographic distribution |

### Denial of Service

| Vetor          | Controle              |
| :------------- | :-------------------- |
| Sign API flood | Rate limiting         |
| Vault sealed   | Multi-operator unseal |

### Elevation of Privilege

| Vetor          | Controle           |
| :------------- | :----------------- |
| Operator abuse | Quorum requirement |
| Vault breach   | Shamir threshold   |

## 3. PCI-DSS

- ✅ 3.5 - Key management
- ✅ 8.2.1 - Strong auth
- ✅ 10.5 - Secure logs
