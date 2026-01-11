---
id: heimdall-core
title: Heimdall Core
type: Component-Architecture
version: 3.0.0
compatibility: ["heimdall-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "MinIO", "ECDSA"]
domain: Discovery-Core
owners: ["Bifrost Platform Team"]
status: Draft
---

# Heimdall Core

## 1. Papel e Responsabilidade

O **Heimdall Core** é o Publisher que gera e assina mapas de topologia.

### 1.1 Responsabilidades

| Responsabilidade     | Descrição                           |
| :------------------- | :---------------------------------- |
| **Map Generation**   | Gera mapas JSON de topologia        |
| **Map Signing**      | Assina mapas com ECDSA P-256        |
| **MinIO Upload**     | Faz upload para MinIO Global        |
| **Event Processing** | Processa eventos de CellUp/CellDown |

---

## 2. Arquitetura

```mermaid
sequenceDiagram
    participant Event as 🐇 RabbitMQ
    participant Core as 🦅 Heimdall Core
    participant Svalinn as 🛡️ Svalinn
    participant MinIO as 💾 MinIO

    Event->>Core: CellUp Event
    Core->>Core: Generate Map JSON
    Core->>Svalinn: Sign(MapHash)
    Svalinn-->>Core: Signature
    Core->>MinIO: Upload(map.json)
    Core->>CDN: Invalidate Cache
```

---

## 3. Formato do Mapa

```json
{
  "version": "1.0",
  "merchant_id": "M-123",
  "home_cell": {
    "stamp_id": "stamp-br-01",
    "endpoint": "https://cell-01.br.bifrost.io"
  },
  "spare_cells": [...],
  "ttl_seconds": 300,
  "integrity": {
    "alg": "ES256",
    "kid": "heimdall-sign-2026",
    "signature": "base64..."
  }
}
```

---

## 4. Configuração

| Variável          | Descrição                 | Valor Padrão    |
| :---------------- | :------------------------ | :-------------- |
| `MINIO_BUCKET`    | Bucket para mapas         | `topology-maps` |
| `SIGNING_KEY_ID`  | ID da chave de assinatura | -               |
| `MAP_TTL_SECONDS` | TTL dos mapas             | `300`           |

---

## 5. Referências

- [Heimdall.md](../Heimdall.md)
