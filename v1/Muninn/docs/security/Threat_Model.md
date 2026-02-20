---
id: muninn-threat-model
title: Muninn Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Muninn Threat Model

**Escopo:** Client SDK (Mobile, PoS, Backend)

## 1. Superfície de Ataque

| Superfície     | Exposição | Criticidade |
| :------------- | :-------- | :---------- |
| Device Storage | Local     | Crítica     |
| Network Comms  | Internet  | Crítica     |
| Secure Enclave | Hardware  | Crítica     |

## 2. Análise STRIDE

### Spoofing

| Vetor          | Controle            |
| :------------- | :------------------ |
| Device cloning | Hardware-bound keys |
| MITM attack    | Certificate pinning |
| Rooted device  | Attestation check   |

### Tampering

| Vetor             | Controle           |
| :---------------- | :----------------- |
| App modification  | Code signing       |
| Request tampering | Payload signature  |
| Map poisoning     | ECDSA verification |

### Information Disclosure

| Vetor            | Controle       |
| :--------------- | :------------- |
| Key extraction   | Secure Enclave |
| Memory dump      | Obfuscation    |
| Traffic sniffing | mTLS           |

### Denial of Service

| Vetor         | Controle          |
| :------------ | :---------------- |
| Network block | Fallback cells    |
| Battery drain | Efficient polling |

## 3. PCI-DSS

- ✅ 3.2 - No PAN storage
- ✅ 4.1 - Strong crypto
- ✅ 9.9 - Device protection
