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

**Muninn API** é a interface pública exposta para o Aplicativo Hospedeiro (o App Android/iOS que instala o SDK). Ela deve ser simples, à prova de falhas ("Hard to misuse") e fortemente tipada.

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
```

### 2.2 Processamento de Transação

Método bloqueante (ou Suspend Function/Async Await) que retorna apenas quando há certeza do resultado (ou armazenado offline).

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
- **Validação**: O Builder lança exceções imediatas para dados inválidos (fail-fast) antes de tocar na rede/core.

---

## 4. Configuração

| Variável          | Tipo | Padrão | Descrição                   |
| :---------------- | :--- | :----- | :-------------------------- |
| `API_KEY`         | Str  | -      | Identifica o Tenant (App)   |
| `CONNECT_TIMEOUT` | Int  | `10s`  | Timeout agressivo p/ mobile |

---

## 5. Observabilidade

O SDK expõe callbacks de log para o App integrar com seu próprio Analytics (ex: Firebase).
