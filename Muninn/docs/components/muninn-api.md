---
id: muninn-api
title: Muninn API (SDK Interface)
type: Component-Architecture
version: 3.0.0
compatibility: ["muninn-v3.0"]
tech_stack: ["Kotlin", "Swift", "C++", "gRPC"]
domain: Client-SDK
owners: ["Bifrost Platform Team"]
status: Draft
---

# Muninn SDK API

## 1. Papel e Responsabilidade

O **Muninn SDK** expõe APIs para integração com terminais e apps.

### 1.1 APIs Públicas

| API                | Plataforma       | Descrição    |
| :----------------- | :--------------- | :----------- |
| `MuninnPaymentSDK` | Android (Kotlin) | SDK Android  |
| `MuninnPaymentKit` | iOS (Swift)      | SDK iOS      |
| `MuninnCore`       | C++              | SDK para PoS |
| `muninn-node`      | Node.js          | SDK Backend  |

---

## 2. Interface (Kotlin)

```kotlin
interface MuninnPaymentSDK {
    suspend fun authorize(request: AuthorizeRequest): AuthorizeResponse
    suspend fun capture(transactionId: String): CaptureResponse
    suspend fun cancel(transactionId: String): CancelResponse
    suspend fun getTopologyMap(): TopologyMap
}
```

---

## 3. Referências

- [Muninn.md](../Muninn.md)
