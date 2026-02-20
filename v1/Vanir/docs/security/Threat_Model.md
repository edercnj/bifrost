---
id: vanir-threat-model
title: Vanir Threat Model
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🛡️ Vanir Threat Model

**Escopo:** Master Data Hub & Oracle

## 1. Superfície de Ataque

| Superfície      | Exposição | Criticidade |
| :-------------- | :-------- | :---------- |
| GraphQL API     | Privado   | Alta        |
| gRPC Internal   | Privado   | Crítica     |
| RabbitMQ Events | Privado   | Alta        |

## 2. Análise STRIDE

### Spoofing

| Vetor               | Controle    |
| :------------------ | :---------- |
| Admin impersonation | mTLS + OIDC |
| Service spoofing    | SPIFFE ID   |

### Tampering

| Vetor                  | Controle            |
| :--------------------- | :------------------ |
| Master data corruption | Transaction signing |
| Event replay           | Idempotency keys    |

### Information Disclosure

| Vetor           | Controle               |
| :-------------- | :--------------------- |
| PII exposure    | Field-level encryption |
| Query injection | Input validation       |

### Denial of Service

| Vetor              | Controle           |
| :----------------- | :----------------- |
| GraphQL complexity | Query depth limits |
| Replication lag    | Backpressure       |

## 3. PCI-DSS

- ✅ 3.4 - PII protection
- ✅ 6.5 - Injection prevention
- ✅ 10.1 - Change audit
