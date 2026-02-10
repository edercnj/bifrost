---
id: huginn-core
title: Huginn Core (Orchestrator)
type: Component-Architecture
version: 3.0.0
compatibility: ["huginn-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "LuaJIT/Wasmer"]
domain: Transaction-Core
owners: ["Bifrost Payment Team"]
status: Final
---

## Huginn Core (Orchestrator)

**Huginn Core** é o coração transacional. Ele orquestra o fluxo de autorização
síncrono, garantindo atomicidade, isolamento e durabilidade (via Yggdrasil).

## 1. Arquitetura Interna

O Core implementa o padrão **Saga (Orchestration)** para coordenar etapas de
validação e execução.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Huginn_Core ["Huginn Core (Orchestrator)"]
        Orchestrator[Saga Orchestrator]
        Sandbox[Smart Contract Sandbox]
        Ledger[Ledger Client]

        Orchestrator -- "1. Load Rules" --> Sandbox
        Sandbox -- "2. Validate" --> Orchestrator
        Orchestrator -- "3. Reserve Balance" --> Ledger
        Ledger -- "4. Commit" --> DB[(Yggdrasil Sidecar)]
    end
```

### 1.2 Sandbox de Contratos Inteligentes

Regras de negócio (ex: "Bloquear transações acima de R$500 em MT") não são
hardcoded. Elas rodam em uma Sandbox.

- **Tecnologia**: LuaJIT (Performance) ou WebAssembly (Segurança).
- **Isolamento**: O script, não tem acesso a rede/disco, apenas ao Contexto da
  Transação.
- **Timeout**: Hard limit de 10ms de CPU por script.

---

## 2. Integração com Ledger

Huginn não escreve SQL diretamente. Ele emite **Eventos de Contabilidade de
Dupla Entrada**.

Exemplo de Transação Aprovada:

1. **Débito**: Conta do Portador (Limite).
2. **Crédito**: Conta Transitória do Adquirente.

Essa instrução é enviada atomicamente ao Yggdrasil Sidecar.

---

## 3. Configuração

| Variável            | Tipo | Padrão | Descrição                |
| :------------------ | :--- | :----- | :----------------------- |
| `SCRIPT_TIMEOUT_MS` | Int  | `10`   | Max tempo execução regra |
| `ACQUIRER_TIMEOUT`  | Int  | `2000` | Tempo limite upstream    |

---

## 4. Observabilidade

| Nome da Métrica            | Tipo      | Descrição                |
| :------------------------- | :-------- | :----------------------- |
| `huginn_transaction_total` | Counter   | Volume total (aprov/neg) |
| `huginn_rule_latency_ms`   | Histogram | Overhead dos scripts     |
