---
id: yggdrasil-threat-model
title: Yggdrasil Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Yggdrasil Threat Model

**Escopo:** Data Platform (Sidecar, Store, Streamer, Cache)

## 1. Superfície de Ataque

| Superfície        | Exposição | Criticidade |
| :---------------- | :-------- | :---------- |
| Sidecar gRPC      | Localhost | Crítica     |
| YugabyteDB        | Privado   | Crítica     |
| RabbitMQ Streamer | Privado   | Alta        |
| Dragonfly Cache   | Privado   | Alta        |

## 2. Análise STRIDE

### Spoofing

| Vetor         | Controle             |
| :------------ | :------------------- |
| Sidecar falso | mTLS + SPIFFE        |
| DB hijack     | Smart Routing + mTLS |

### Tampering

| Vetor                | Controle             |
| :------------------- | :------------------- |
| Journal manipulation | Append-only + Merkle |
| SiP buffer tampering | Encryption + CRC     |
| Cache poisoning      | Proof verification   |

### Information Disclosure

| Vetor           | Controle           |
| :-------------- | :----------------- |
| Data leak       | Encryption at rest |
| Memory exposure | Secure memory      |

### Denial of Service

| Vetor          | Controle           |
| :------------- | :----------------- |
| DB overload    | Connection pooling |
| SiP exhaustion | Soft/Hard limits   |

## 3. PCI-DSS

- ✅ 3.4 - Encryption
- ✅ 6.5 - Input validation
- ✅ 10.1 - Event Journal
