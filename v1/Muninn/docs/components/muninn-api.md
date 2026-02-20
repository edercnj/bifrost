---
id: muninn-api
title: Muninn API (Interface)
type: Component-Architecture
version: 3.0.0
compatibility: ["muninn-v3.0"]
tech_stack: ["Kotlin Interface", "Swift Protocol"]
domain: Edge-API
owners: ["Bifrost Mobile Team"]
status: Final
---

# Muninn API (Interface)

**Muninn API** é a interface pública exposta para o Aplicativo Hospedeiro (o App
Android/iOS que instala o SDK). Ela deve ser simples, à prova de falhas ("Hard
to misuse") e fortemente tipada.

## 1. Arquitetura Interna

O design segue o padrão **Facade**, escondendo a complexidade do Core.

### 1.1 Diagrama de Classes (Abstrato)

```mermaid
classDiagram
    class MuninnClient {
        +initialize(Config)
        +transact(Transaction) Result
        +sync()
    }

    class Transaction {
        +UUID id
        +Long amount
        +CardData card
        +Type type
    }

    class Result {
        +Status status
        +String receipt
        +Error error
    }

    MuninnClient ..> Transaction
    MuninnClient ..> Result
```

### 1.2 Diagrama de Integração (App Lifecycle)

O fluxo típico de integração do App Host com o SDK segue o ciclo de vida do
aplicativo.

```mermaid
sequenceDiagram
    participant App as "Host App"
    participant SDK as "Muninn SDK"
    participant Callback as "App Callback"

    Note over App: App Startup (Application.onCreate)
    App->>SDK: initialize(Config)
    SDK-->>App: (Async) Return

    Note over SDK: Background Init (Load Map, Keys)
    SDK->>Callback: onReady()

    Note over App: User Clicks "Pay"
    App->>SDK: process(Transaction)

    activate SDK
    SDK->>SDK: UI Flow / Pinpad Interaction
    SDK->>SDK: Server Communication
    SDK-->>App: TransactionResult (APPROVED)
    deactivate SDK
```

---

## 2. Especificação da Interface

### 2.1 Inicialização (Builder Pattern)

O SDK deve ser inicializado no arranque do App.

```kotlin
val client = Muninn.Builder()
    .apiKey("xyz-123")
    .environment(Environment.PROD)
    .offlineEnabled(true)
    .build(context)

/// Interface para monitorar estado de conectividade e inicialização
interface StateListener {
    fun onConnectionStateChanged(isConnected: Boolean)
    fun onInitializationError(error: Throwable)
}

client.addListener(object : StateListener { ... })
```

### 2.2 Deep Linking (App-to-App)

O SDK suporta ser acordado por Deep Link para fluxos de pagamento iniciados por
outros Apps (ex: Carteira Digital chamando App do Lojista).

**Android Intent:**

```xml
<action android:name="io.bifrost.action.PAY" />
<data android:scheme="muninn" android:host="pay" />
```

**Payload (Uri):** `muninn://pay?amount=100&ref=ORDER_123`

### 2.2 Processamento de Transação

Método bloqueante (ou Suspend Function/Async Await) que retorna apenas quando há
certeza do resultado (ou armazenado offline).

`fun process(tx: Transaction): TransactionResult`

**Retornos Possíveis:**

- `APPROVED`: Sucesso Online.
- `OFFLINE_APPROVED`: Sucesso Offline (risco assumido).
- `DENIED`: Negada pelo banco/regra.
- `ERROR`: Falha técnica (tente novamente).

---

## 3. Lógica de Dados

### 3.1 Tratamento de Objetos

- **Imutabilidade**: Todos os objetos de request/response são imutáveis.
- **Validação**: O Builder lança exceções imediatas para dados inválidos
  (fail-fast) antes de tocar na rede/core.

---

## 4. Configuração

| Variável          | Tipo | Padrão | Descrição                   |
| :---------------- | :--- | :----- | :-------------------------- |
| `API_KEY`         | Str  | -      | Identifica o Tenant (App)   |
| `CONNECT_TIMEOUT` | Int  | `10s`  | Timeout agressivo p/ mobile |

---

## 5. Observabilidade

O SDK expõe callbacks de log para o App integrar com seu próprio Analytics (ex:
Firebase).
