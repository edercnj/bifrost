---
service: vanir
version: v5.0
runtime: Java 21 / Quarkus 3.x
location: Stamp-MGMT
domain: Control Plane
---

# Vanir — Control Plane / Master Data

## Objetivo

Hub Global de Master Data, Placement e Topologia. Fonte única de verdade para dados cadastrais, regras de alocação e catálogo de Stamps/Cells. Publica eventos no Kafka Global para manter o ecossistema sincronizado.

## Responsabilidades

- CRUD de entidades de domínio: Merchants, Stores, Terminals, Devices, Products, Activation Policies.
- Placement Rules — decide Home Stamp com base em regras de negócio + capacidade (consulta [Sindri](sindri.md)).
- Catálogo de Topologia — mapa de Stamps, Cells e sua relação com Merchants.
- Publicação de eventos de domínio no Kafka Global.
- Gestão do ciclo de vida de entidades (state machine: Pending → Active → Suspended → Closed).
- Fonte de verdade consultada por [Heimdall](heimdall.md) (topologia) e [Svalinn](svalinn.md) (validação de Merchant na ativação de dispositivo).

## Stack Tecnológico

| Componente     | Tecnologia                                  | Detalhes                                                       |
| :------------- | :------------------------------------------ | :------------------------------------------------------------- |
| **Runtime**    | Java 21 / Quarkus 3.x                       | Serviço REST stateless.                                        |
| **Banco**      | PostgreSQL Global (HA via streaming replication) no Stamp-MGMT | Fonte de verdade. Schemas: merchants, devices, topology, etc.  |
| **Mensageria** | Kafka Global (KRaft)                         | Publica eventos: `MerchantCreated`, `CellUp`, `HomeAssigned`, `MasterDataChanged`. Topics: `bifrost.masterdata.*`, `bifrost.topology.*`. |
| **Kafka Fallback** | Tabela `kafka_fallback` (PG Global)      | Buffer local se Kafka indisponível. Drainer automático reprocessa ao reconectar.  |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Kafka publish + Fallback:** após escrita no PG Global, Vanir publica no Kafka. Se Kafka falhar, `kafka_fallback` no PG Global garante zero perda. Drainer automático reprocessa ao reconectar.
- **Fonte de verdade:** Vanir é a origem dos dados cadastrais e de topologia. Heimdall/Huginn consomem dados derivados via cache.
- **State Machine:** entidades seguem máquinas de estado explícitas (Pending → Active → Suspended → Closed).

### State Machine de Entidades

```mermaid
stateDiagram-v2
    [*] --> Pending: Onboard Requested
    Pending --> Active: Approved (KYC/KYB)
    Pending --> Rejected: Failed Check

    Active --> Suspended: Fraud/Risk Alert
    Active --> Closed: Offboard Requested

    Suspended --> Active: Manual Reactivation
    Suspended --> Closed: Permanent Ban

    Closed --> [*]
```

## Interfaces

### Expõe (REST/JSON)

| Endpoint                                         | Método   | Descrição                           |
| :----------------------------------------------- | :------- | :---------------------------------- |
| `/api/v1/merchants`                              | POST/GET | CRUD de Merchants                   |
| `/api/v1/merchants/{id}`                          | PUT/GET  | Gestão de Merchant individual       |
| `/api/v1/devices`                                 | POST/GET | CRUD de Devices                     |
| `/api/v1/topology/stamps`                         | GET      | Catálogo de Stamps                  |
| `/api/v1/topology/merchants/{id}/placement`       | GET      | Regra de placement do Merchant      |

### Publica Eventos (Kafka Global)

`MerchantCreated`, `MerchantUpdated`, `MerchantSuspended`, `DeviceActivated`, `CellUp`, `CellDown`, `HomeAssigned`, `MasterDataChanged`.

### Consome (Requires)

| Origem | Interface            | Propósito                              |
| :----- | :------------------- | :------------------------------------- |
| [Sindri](sindri.md) | API REST             | Consulta capacidade para Placement     |

## Consistência

- **No Stamp-MGMT:** consistência forte (escrita direto no PostgreSQL Global).
- **Nos Stamps regionais:** consistência eventual (segundos) via Kafka.
- **Topologia:** controlada por eventos de placement. [Huginn](huginn.md) invalida cache L1 ao receber `MasterDataChanged` via Kafka.

## Dependências

### Hard (Obrigatórias)

- PostgreSQL Global
- Kafka Global

### Soft (Degradáveis)

- [Sindri](sindri.md) (consulta capacidade para Placement)

## Localização

**Stamp-MGMT** (Nível 2 — Control Plane Global).
