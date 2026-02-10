---
id: mimir-core
title: Mimir Core (Config Engine)
type: Component-Architecture
version: 3.0.0
compatibility: ["mimir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "Redis"]
domain: Config-Core
owners: ["Bifrost Mobile Team"]
status: Final
---

# Mimir Core (Config Engine)

**Mimir Core** é a fonte da verdade para parametrização de terminais. Ele gerencia tabelas EMV, faixas de BIN, e configurações de UX do terminal.

## 1. Arquitetura Interna

O Core implementa um sistema de herança hierárquica de configuração.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Mimir_Core ["Mimir Core"]
        ConfigMgr[Config Manager]
        GitSync[Version Control]
        Distributor[Redis Distributor]

        ConfigMgr -- "Calcula Herança" --> MergedConfig
        MergedConfig -- "Versiona" --> GitSync
        GitSync -- "Push" --> Redis[(Redis Cache)]
    end
```

### 1.2 Lógica de Herança

Uma configuração final é o merge de várias camadas:

1.  **Global**: Todas os terminais (ex: BINs Master).
2.  **Group**: Terminais de um Merchant (ex: Aceita Voucher).
3.  **Terminal**: Override específico (ex: TID lógico).

`FinalConfig = Global + Group + Terminal`

---

## 2. Lógica de Dados

### 2.1 Tabelas EMV (CAPK/AID)

O Mimir mantém a versão mais recente das chaves públicas das bandeiras (CAPKs) e IDs de Aplicação (AIDs).

- **Rotação**: Quando uma bandeira expira uma chave, o Mimir agenda a remoção e push da nova chave.

---

## 3. Configuração

| Variável       | Tipo | Padrão | Descrição              |
| :------------- | :--- | :----- | :--------------------- |
| `REDIS_TTL`    | Dur  | `24h`  | Cache nos Edges        |
| `GIT_REPO_URL` | URL  | -      | Audit Trail de configs |

---

## 4. Observabilidade

| Nome da Métrica         | Tipo    | Descrição               |
| :---------------------- | :------ | :---------------------- |
| `mimir_config_updates`  | Counter | Atualizações publicadas |
| `mimir_cache_hit_ratio` | Gauge   | Eficiência do Redis     |
