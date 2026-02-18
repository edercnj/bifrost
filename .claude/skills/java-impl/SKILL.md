---
name: java-impl
description: "Skill: Java Implementation — Guia de implementação Java 21 + Quarkus seguindo arquitetura hexagonal."
---

# Skill: Java Implementation

## Core Principles

1.  **Imutabilidade:** Use `record` para DTOs, mensagens e Value Objects.
2.  **Null Safety:** Retorne `Optional<T>` em métodos que podem não encontrar valor. Nunca retorne `null`.
3.  **Composition:** Prefira composição a herança.
4.  **Hexagonal:**
    - `domain` não depende de nada.
    - `adapter` depende de `domain`.
    - `application` orquestra `domain` (opcional).

## Quarkus Cheat Sheet

- **CDI:** `@ApplicationScoped` (Singletons), `@RequestScoped` (Per-request).
- **Config:** `@ConfigProperty(name = "bifrost.feature") String feature`.
- **Logs:** `Log.info()`, `Log.error()` (jboss-logging).
- **Panache:** `repository.find("status", Status.ACTIVE).firstResult()`.

## Snippets

### Domain Model (Record)

```java
package com.bifrost.module.domain.model;

public record Transaction(
    String id,
    BigDecimal amount,
    String currency
) {
    public Transaction {
        if (amount.compareTo(BigDecimal.ZERO) <= 0) {
            throw new IllegalArgumentException("Amount must be positive");
        }
    }
}
```
