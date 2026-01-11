---
id: muninn-core
title: Muninn Core
type: Component-Architecture
version: 3.0.0
compatibility: ["muninn-v3.0"]
tech_stack: ["Kotlin", "Swift", "C++"]
domain: Client-Core
owners: ["Bifrost Platform Team"]
status: Draft
---

# Muninn Core

## 1. Papel e Responsabilidade

O **Muninn Core** é a biblioteca central do SDK.

### 1.1 Responsabilidades

| Responsabilidade     | Descrição                         |
| :------------------- | :-------------------------------- |
| **CSLB**             | Client-Side Load Balancing        |
| **Map Verification** | Verifica assinatura de mapas      |
| **Key Management**   | Gerencia chaves no Secure Enclave |
| **Merkle Proof**     | Armazena e verifica provas        |

---

## 2. Arquitetura

```mermaid
C4Component
    title Muninn Core Internals

    Component(cslb, "CSLB Engine", "Logic", "Roteamento inteligente")
    Component(crypto, "Crypto Module", "Native", "Secure Enclave")
    Component(network, "Network Layer", "gRPC", "Comunicação")
    Component(cache, "Local Cache", "SQLite", "Mapas e provas")

    Rel(cslb, cache, "Reads maps")
    Rel(cslb, network, "Routes requests")
    Rel(crypto, cache, "Signs/verifies")
```

---

## 3. Referências

- [Muninn.md](../Muninn.md)
