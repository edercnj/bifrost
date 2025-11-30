# 🌳 Yggdrasil — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Yggdrasil** é a camada de **Data Mesh** da plataforma Bifrost. Ele não é um monolito, mas um sistema distribuído composto por um **Control Plane** (Core Node em Rust) para consenso de topologia e um **Data Plane** (Sidecar em Go + YugabyteDB) para operações transacionais de baixa latência.

Este mapa detalha os artefatos técnicos que devem ser construídos, deployados e operados.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido  | Tipo                      | Stack               | Responsabilidade                                                                                                  | Origem                                   | Observações                                                                                                               |
| :--------------------- | :------------------------ | :------------------ | :---------------------------------------------------------------------------------------------------------------- | :--------------------------------------- | :------------------------------------------------------------------------------------------------------------------------ |
| `yggdrasil-core-node`  | **Service** (StatefulSet) | Rust 1.75+ / libp2p | Nó de consenso global (Control Plane). Mantém a topologia, chaves e metadados. Executa protocolo Gossipsub e PoS. | `Yggdrasil.md` (3.2), `ADR-01`, `ADR-14` | Deve ser deployado em cluster global (multi-region). Expõe API gRPC para Admin e P2P para outros nós.                     |
| `yggdrasil-sidecar`    | **Sidecar** (Container)   | Go 1.21+            | Proxy de dados local (Data Plane). Gerencia pool de conexões Yugabyte, Cache L1, SiP (Offline) e mTLS.            | `Yggdrasil.md` (3.2), `ADR-01`, `ADR-04` | Injetado no Pod do `huginn`. Comunica-se via `localhost` gRPC.                                                            |
| `yggdrasil-controller` | **Service** (Deployment)  | Go 1.21+            | API de Gestão (Backoffice) para criar Tenants/Merchants e orquestrar alocação de Shards.                          | `Yggdrasil.md` (4.3), `ADR-03`           | Pode ser um módulo do `yggdrasil-core-node` ou serviço separado. _Decisão: Serviço separado para API REST/gRPC de Admin._ |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador              | CRDs Gerenciados               | Escopo            | Origem      | Descrição                                                                                                                                           |
| :---------------------------- | :----------------------------- | :---------------- | :---------- | :-------------------------------------------------------------------------------------------------------------------------------------------------- |
| `yugabyte-operator`           | `YBCluster`, `YBUniverse`      | Global / Regional | `ADR-08`    | Gerencia o ciclo de vida dos clusters YugabyteDB (Provisionamento, Scaling, Upgrades, Backups).                                                     |
| `yggdrasil-topology-operator` | `DataShard`, `TenantPlacement` | Global            | _Implícito_ | _Proposto:_ Operador para reconciliar a intenção de localização de dados (ex: "Tenant A deve estar no Brasil") com a configuração real do Yugabyte. |

---

## 4. Databases, Schemas e Storage

| Nome Lógico         | Tipo         | Engine            | Papel                                                                                                | Origem                         | Estratégia de Replicação                                                                             |
| :------------------ | :----------- | :---------------- | :--------------------------------------------------------------------------------------------------- | :----------------------------- | :--------------------------------------------------------------------------------------------------- |
| `yb-global-meta`    | **Database** | YugabyteDB (YSQL) | **Control Plane:** Armazena topologia, configurações de tenants e chaves mestras.                    | `ADR-02`, `ADR-10`             | **Global Stretched Cluster (CP):** Replicação síncrona (RF=3 ou 5) entre regiões.                    |
| `yb-regional-shard` | **Database** | YugabyteDB (YSQL) | **Data Plane:** Armazena `payment_journal`, eventos e dados transacionais quentes.                   | `ADR-02`, `ADR-09`             | **Local Cluster (AP):** Um cluster por _Infrastructure Stamp_. Sem replicação síncrona entre Stamps. |
| `yggdrasil-ledger`  | **Embedded** | RocksDB           | **Consenso:** Armazena o ledger do blockchain (blocos, transações de topologia) dentro do Core Node. | `Yggdrasil.md` (3.2), `ADR-15` | Replicado via protocolo de consenso (PoS) do Core Node.                                              |
| `sip-buffer-pvc`    | **Volume**   | PVC (Local SSD)   | **Resiliência:** Buffer de escrita para modo Offline (Stand-in Processing).                          | `ADR-08`, `ADR-11`             | Local ao Pod (StatefulSet). Não replicado.                                                           |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject      | Tipo          | Sistema            | Produtores                       | Consumidores                              | Origem               |
| :-------------------- | :------------ | :----------------- | :------------------------------- | :---------------------------------------- | :------------------- |
| `/block/v1`           | **P2P Topic** | Gossipsub (libp2p) | `yggdrasil-core-node` (Proposer) | `yggdrasil-core-node` (Validators)        | `Yggdrasil.md` (4.1) |
| `sys.topology.events` | **Stream**    | CDC (Yugabyte)     | `yb-global-meta`                 | `yggdrasil-sidecar` (via xCluster/Poller) | `ADR-03`             |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib           | Linguagem | Propósito                                                                  | Origem   |
| :-------------------- | :-------- | :------------------------------------------------------------------------- | :------- |
| `yggdrasil-go-client` | Go        | Stubs gRPC gerados para `EventStore` e `ContextLoader`. Usado pelo Huginn. | `ADR-13` |
| `yggdrasil-proto`     | Protobuf  | Repositório central de contratos `.proto` (API interna e Consenso).        | `ADR-13` |

---

## 7. Diagramas Necessários

### Deploy Físico Global vs Local

```mermaid
flowchart LR
    Core["yggdrasil-core-node </br>(Global)"]
    Meta["yb-global-meta </br>(Global CP)"]
    ShardA["yb-regional-shard </br>(Stamp A)"]
    ShardB["yb-regional-shard </br>(Stamp B)"]
    SidecarA["Yggdrasil Sidecars </br>(Stamp A)"]
    SidecarB["Yggdrasil Sidecars </br>(Stamp B)"]

    Core -- "Consenso PoS" --> Core
    Core -- "Topologia/Chaves" --> Meta
    Meta -- "xCluster Config (CDC)" --> ShardA
    Meta -- "xCluster Config (CDC)" --> ShardB
    ShardA -- "Hot Data (Local)" --> SidecarA
    ShardB -- "Hot Data (Local)" --> SidecarB
```

### Sequência SiP com Drenagem

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "Huginn"
    participant Sidecar as "Sidecar"
    participant YB as "Yugabyte"
    participant PVC as "SiP PVC"

    Huginn->>Sidecar: PublishEvent
    Sidecar->>YB: INSERT
    alt DB erro/latência
        Sidecar--xYB: Falha
        Sidecar->>PVC: Buffer event
        Sidecar-->>Huginn: 202 Accepted
    else DB ok
        YB-->>Sidecar: OK
        Sidecar-->>Huginn: 200 OK
    end
    Sidecar->>PVC: Read batch (drain)
    Sidecar->>YB: INSERT batch (rate limited)
    YB-->>Sidecar: OK
```

---

## 8. Alterações necessárias no arquivo de arquitetura

Para refletir este mapa, o arquivo `Yggdrasil.md` deve ser atualizado:

- [ ] **Explicitar o `yggdrasil-controller`:** Se for um serviço separado, criar seção 3.x descrevendo-o.
- [ ] **Formalizar o `yggdrasil-topology-operator`:** Se a gestão de shards for via K8s, documentar o CRD.
- [ ] **Refinar Tabela de Componentes:** Atualizar a seção de Stack Tecnológico para incluir os nomes técnicos dos serviços (ex: `yggdrasil-core-node`).
