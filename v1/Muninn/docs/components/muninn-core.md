---
id: muninn-core
title: Muninn Core (SDK Engine)
type: Component-Architecture
version: 3.0.0
compatibility: ["muninn-v3.0"]
tech_stack: ["Kotlin (Android)", "Swift (iOS)", "C++ (POS)"]
domain: Edge-Core
owners: ["Bifrost Mobile Team"]
status: Final
---

# Muninn Core (SDK Engine)

**Muninn Core** é a biblioteca interna que roda embarcada no dispositivo. Ela
contém algoritmos proprietários de roteamento e segurança que não devem ser
reimplementados pela App.

## 1. Arquitetura Interna

O Core é projetado para minimizar o consumo de bateria e dados móveis.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Muninn_SDK ["Muninn SDK (Lib)"]
        Router[Smart Router]
        Queue[Offline Queue]
        Crypto[Crypto Engine]

        App --> Router
        Router -- "Online" --> Net[Network Client]
        Router -- "Offline" --> Queue

        Queue -- "Retry" --> Net
        Net -- "Sign" --> Crypto
    end
```

---

## 2. Algoritmos

### 2.1 CSLB (Client-Side Load Balancing)

Ao contrário de apps web que usam DNS, o Muninn decide para qual IP conectar.

1. **Baixa Mapa**: Obtém `topology.json` do CDN (assinado).
2. **Verifica Assinatura**: Usa chave pública da região.
3. **Selection**:
   - Randomiza entre células disponíveis.
   - Evita células marcadas como `drain`.
4. **Fallback**: Se falhar, tenta `FailoverStamp`.

### 2.2 Merkle Verification

Para dados críticos (ex: Taxas), o Muninn exige uma prova Merkle.
Se `Hash(Dado) + Prova != RootHash`, o dado é descartado como corrompido/ataque.

**Por que é leve?**
O SDK não baixa toda a árvore. Ele recebe apenas os hashes "irmãos" (Siblings)
necessários para reconstruir a raiz (`O(log n)`). Para 1 milhão de transações, o
SDK precisa de apenas ~20 hashes (alguns KB), tornando a verificação viavel em
mobile.

```mermaid
graph TD
    Root[Root Hash (Signed)]
    H12[Hash 1-2]
    H34[Hash 3-4]
    H1[Hash 1]
    H2[Hash 2]
    Tx[Tx Data (Leaf)]

    Root --> H12
    Root --> H34
    H12 --> H1
    H12 --> H2
    H2 --> Tx

    style Tx fill:#ccf,stroke:#333,stroke-width:2px
```

---

## 3. Armazenamento Local

- **Android**: Room (SQLite Encrypted).
- **iOS**: CoreData + Keychain.
- **POS**: Arquivos binários cifrados.

> [!DANGER] > **Segurança de Dados**: O `panToken` (Blob de Cartão) **NUNCA** é
> persistido no banco de dados local "em claro". Ele só reside na memória
> volátil (RAM) ou na `Offline Queue` (que é duplamente cifrada). O SDK limpa a
> memória com `SecureZeroMemory` após o envio.

---

## 4. Configuração

Configurado via `MuninnConfig` no momento da inicialização.

| Parâmetro        | Padrão | Descrição                     |
| :--------------- | :----- | :---------------------------- |
| `offline_mode`   | `true` | Permite enfileirar transações |
| `max_queue_size` | `1000` | Limite de persistência local  |

---

## 5. Observabilidade

O SDK envia telemetria em lotes compactados.

| Nome da Métrica           | Tipo      | Descrição                   |
| :------------------------ | :-------- | :-------------------------- |
| `sdk_transaction_time_ms` | Histogram | Latência vista pelo client  |
| `sdk_connectivity_errors` | Counter   | Erros de rede (timeout/dns) |
