---
id: yggdrasil-controller
title: Yggdrasil Controller (Streamer)
type: Component-Architecture
version: 3.0.0
compatibility: ["yggdrasil-v3.0"]
tech_stack: ["Go 1.22", "Debezium", "Kafka/RabbitMQ"]
domain: DataPlane-Controller
owners: ["Bifrost Data Team"]
status: Final
---

# Yggdrasil Controller (Replicator)

**Yggdrasil Controller** (comumente chamado de **Streamer**) é responsável pela replicação de dados entre Regiões e entre Camadas (Hot -> Cold).

## 1. Arquitetura Interna

Ele age como uma ponte "Store-and-Forward" de alta confiabilidade.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Yggdrasil_Streamer ["Yggdrasil Streamer"]
        CDCReader[CDC Reader]
        Router[Stream Router]
        Publisher[Cross-Region Publisher]

        CDCReader -- "Lê Log" --> Router
        Router -- "Local" --> Analytics[Data Lake]
        Router -- "Remoto" --> Publisher

        Publisher -- "gRPC" --> RemoteReg[Remote Yggdrasil]
    end
```

### 1.2 Lógica de Replicação

1.  **Captura**: Escuta `pgoutput` do PostgreSQL/Yugabyte.
2.  **Filtra**: Descarta tabelas temporárias.
3.  **Transforma**: Converte para CloudEvents.
4.  **Envia**:
    - Se tabela é `GLOBAL` (ex: Merchants), replica para todas as regiões.
    - Se tabela é `REGIONAL` (ex: Transactions), envia apenas para Data Lake (Forseti).

---

## 2. Cross-Region Sync

Para resolver conflitos de escrita multi-região (Active-Active), o Streamer implementa **Last-Writer-Wins (LWW)** baseado em vetor de relógios híbridos (HLC), embora o padrão Bifrost prefira "Home Region" (Active-Passive por Entidade) para evitar conflitos.

---

## 3. Configuração

| Variável         | Tipo | Padrão | Descrição                   |
| :--------------- | :--- | :----- | :-------------------------- |
| `SOURCE_DB_HOST` | Host | -      | Banco Origem                |
| `TARGET_REGIONS` | List | -      | Regiões destino (ex: us-e1) |

---

## 4. Observabilidade

| Nome da Métrica               | Tipo    | Descrição            |
| :---------------------------- | :------ | :------------------- |
| `streamer_replication_lag_ms` | Gauge   | Atraso da réplica    |
| `streamer_events_processed`   | Counter | Volume de throughput |
