---
id: mimir-threat-model
title: Mimir Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Mimir Threat Model

**Escopo:** Payment Protocol Center (EMV, BIN, TAC, CAPK)

## 1. Superfície de Ataque

| Superfície  | Exposição | Criticidade |
| :---------- | :-------- | :---------- |
| gRPC API    | Privado   | Alta        |
| Protocol DB | Privado   | Alta        |
| Config Sync | Privado   | Média       |

## 2. Análise STRIDE

### Spoofing

| Vetor              | Controle               |
| :----------------- | :--------------------- |
| Protocol injection | Signature verification |
| Config spoofing    | mTLS + SPIFFE          |

### Tampering

| Vetor                | Controle     |
| :------------------- | :----------- |
| BIN table corruption | Hash chains  |
| EMV parameter change | Change audit |

### Information Disclosure

| Vetor         | Controle           |
| :------------ | :----------------- |
| CAPK exposure | Encryption at rest |
| Config leak   | Access control     |

## 3. PCI-DSS

- ✅ 3.6 - Key procedures
- ✅ 6.4 - Change control
- ✅ 10.1 - Audit trail
