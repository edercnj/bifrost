---
id: yggdrasil-topology-store
title: Yggdrasil
type: Component-Architecture
version: 2.2.0 (Audit-Remediation)
compatibility: ["bifrost-v2.2", "vanir-v2.2", "sindri-v2.2"]
tech_stack:
  [
    "Go 1.22",
    "YugabyteDB 2.20.x",
    "YugabyteDB Operator",
    "Kubernetes 1.29+",
    "Local PV",
    "gRPC",
  ]
domain: Data-Plane
owners: ["Bifrost Data Platform Team"]
status: Draft
---

# 🌳 Yggdrasil

**Tipo:** Unified Data Platform / Global Database & Topology
**Versão:** 2.2.0 (Unified Store)
**Escopo:** Global (Control Plane + Data Plane)
**Responsabilidade:** Ser a **Única Fonte de Verdade** para todos os dados persistentes do ecossistema Bifrost (Infraestrutura, Negócio, Segurança). Centraliza o armazenamento e o acesso a dados através do **Sidecar**.

> [!NOTE]
> Yggdrasil 2.2.0 já incorpora o modelo de Stamp‑MGMT (ADR‑BIFROST‑07); a numeração 2.2.x se refere ao contrato da Topology, que permanece estável entre Bifrost 2.2 e 2.4.

---

## Histórico de Versões

| Versão | Data       | Autor             | Descrição                                                                                          |
| ------ | ---------- | ----------------- | -------------------------------------------------------------------------------------------------- |
| 2.2.0  | 2025-11-28 | Bifrost Architect | Refatoração para Golden Template. Desacoplamento entre Topology Store Global e Sidecars regionais. |
| 2.1.0  | 2025-11-27 | Bifrost Architect | Introdução do conceito de Epoch de Catálogo e registro de Placement Rules no banco global.         |
| 1.0.0  | 2025-11-20 | Bifrost Architect | Versão inicial com xCluster entre Stamps regionais e Sidecar local acoplado ao Huginn.             |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                     | Definição                                                                                                                                                                                                |
| ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Yggdrasil**             | A "Árvore da Vida". Componente que mantém a topologia global de dados (Stamps, Shards, Tabelas) e coordena o roteamento inteligente entre Compute (Huginn) e Storage (YugabyteDB).                       |
| **Topology Store Global** | Cluster lógico de banco de dados que armazena metadados de topologia (placement de tenants, shards, réplicas e xCluster).                                                                                |
| **Yggdrasil Sidecar**     | Agente de dados que roda ao lado do Huginn em cada Célula (Cell). Faz cache local, SiP e resolve qual shard/stamp acessar com base na topologia obtida do Topology Store Global.                         |
| **Stamp‑MGMT**            | Stamp especial de gestão (Control Plane Global) onde residem os serviços globais do Bifrost, incluindo `bifrost-global-meta`, Yggdrasil Topology Store, Vanir, Sindri, Heimdall e Svalinn.               |
| **Epoch de Catálogo**     | Versão monotonicamente crescente da topologia (ex: v1023). Usada para detectar drift entre Stamps e o Topology Store Global.                                                                             |
| **Shard**                 | Partição lógica do banco de dados (`yb-tablet`) associada a um conjunto de tenants ou regiões.                                                                                                           |
| **Cell DB**               | O banco de dados YugabyteDB ou Redis _dentro_ de uma célula, contendo apenas dados daquela célula.                                                                                                       |
| **xCluster**              | (Legacy/Backup) Modo de replicação nativa do YugabyteDB. Utilizado apenas para DR (Disaster Recovery) ou backup, tendo sido substituído pelo **Streamer (CDC)** para a replicação de dados de aplicação. |
| **Topology Lease**        | Registro leve no Topology Store que garante que apenas um controlador (por região) executa operações destrutivas/impactantes na topologia ao mesmo tempo.                                                |

---

## 1. Sumário Executivo

O **Yggdrasil** é a espinha dorsal de dados do Bifrost. Ele não é apenas um "Topology Store", mas sim a **Plataforma de Dados Unificada** da organização. Ele centraliza a persistência de TODOS os componentes (Vanir, Sindri, Heimdall, Huginn) em um fabric de armazenamento consistente e distribuído.

Yggdrasil elimina a necessidade de cada microserviço gerenciar seu próprio banco de dados isolado ("Database-per-Service" estrito), oferecendo em vez disso namespaces lógicos (Schemas) dentro de uma infraestrutura física compartilhada e robusta, acessada universalmente através do **Yggdrasil Sidecar**.

Esta arquitetura responde de forma determinística a:

- **"Quem é o cliente?"** (Master Data / Vanir)
- **"Onde ele mora?"** (Topology / Sindri)
- **"Quanto ele gastou?"** (Transactional / Huginn)

## 2. Componentes Principais

### 2.1 Diagrama Unificado de Relacionamento

```mermaid
graph TD
    subgraph Control_Plane ["🎮 Control Plane (Write/Meta)"]
        Sindri["Sindri (Infra Provisioning)"]
        Controller["🧠 Controller (Write)"]
        TopoStore[("📚 Topology Store (Metadata)")]
        TopoSVC["🛡️ Topology (Read Gateway)"]

        %% New CDC Components
        Streamer["🌊 Streamer (CDC)"]
        Rabbit["🐇 RabbitMQ (Internal Bus)"]

        Sindri -->|1. Register Stamp| Controller
        Controller -->|2. Write Map| TopoStore
        TopoSVC -->|3. Read Map| TopoStore

        %% Replication Flow
        TopoStore -.->|4. WAL Stream| Streamer
        Streamer -->|5. Publish Event| Rabbit
    end

    subgraph Data_Plane ["⚡ Data Plane (Read/Write)"]
        App["📱 App (Huginn)"]
        Sidecar["🧭 Sidecar"]
        Cache[("🚀 Dragonfly (L2)")]
        TxStore[("🐘 YugabyteDB (Data)")]

        App -->|"gRPC (Local)"| Sidecar
        Sidecar -.->|"6. Poll Map (Smart Cache)"| TopoSVC
        Sidecar -->|"7. Cache Ops"| Cache
        Sidecar ==>|"8. Direct TCP"| TxStore

        %% Event Consumption
        Rabbit -.->|"9. Sync Catalog"| Sidecar
    end
```

O ecossistema é dividido em:

| Componente            | Papel                                                                                          | Documentação Detalhada                                   |
| :-------------------- | :--------------------------------------------------------------------------------------------- | :------------------------------------------------------- |
| **Yggdrasil Sidecar** | **Data Plane Agent**: Roteamento inteligente (Smart Routing), Caching (Otter/Dragonfly) e SiP. | **👉 [yggdrasil-sidecar](./yggdrasil-sidecar.md)**       |
| **Topology Store**    | **The Vault**: Banco de Dados Global (YugabyteDB) que guarda a verdade sobre a topologia.      | **👉 [yggdrasil-store](./yggdrasil-store.md)**           |
| **Topology**          | **The Gateway**: Interface gRPC de leitura para serviços globais (Heimdall, Vanir).            | **👉 [yggdrasil-topology](./yggdrasil-topology.md)**     |
| **Yggdrasil Cache**   | **The Accelerator**: Camada de cache distribuído (Dragonfly/Redis) para dados quentes e Locks. | **👉 [yggdrasil-cache](./yggdrasil-cache.md)**           |
| **Streamer (CDC)**    | **The Courier**: Motor de replicação que converte WAL em Eventos (Internal Bus).               | **👉 [yggdrasil-streamer](./yggdrasil-streamer.md)**     |
| **Controller**        | **The Brain**: Orquestrador que valida e registra novos Stamps e Shards.                       | **👉 [yggdrasil-controller](./yggdrasil-controller.md)** |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

1. **Global Topology, Local Execution:** A decisão de onde processar dados é global (Stamp‑MGMT), mas a execução
   da transação é sempre local ao Stamp onde os dados residem.
2. **Centralized Metadata, Distributed Data:** A topologia vive num único cluster global (Topology Store), enquanto
   os dados transacionais ficam distribuídos em múltiplos Stamps via Yggdrasil Sidecar.
3. **Kubernetes‑First:** Todo o stack (Operator, DB, API) roda em Kubernetes, com operadores declarativos, para
   evitar divergência entre ambientes de nuvem.
4. **Epoch‑Based Consistency:** Consumers (Heimdall, Vanir, Sindri, Sidecars) sempre operam com um `topology_epoch`
   explícito e recusam operar quando detectam drift significativo.

### 3.2 Visão C4 (Contexto)

```mermaid
C4Context
    title Diagrama de Contexto - Yggdrasil Topology Store

    Person(sre, "SRE / Platform Engineer", "Opera a malha de dados global")
    System_Ext(bifrost_core, "Bifrost Core", "Huginn + Sidecars")
    System_Ext(db_global, "YugabyteDB Shards Regionais", "Dados transacionais por Stamp")

    System_Boundary(cp, "Stamp‑MGMT (Control Plane Global)") {
        Component(store, "Topology Store", "YugabyteDB Global", "Mapeia Merchant -> Cell")
        Component(rabbit, "Internal Data Bus", "RabbitMQ Global", "Pipeline de Replicação (CDC)")
        System(vanir, "Vanir", "Master Data / Placement Rules")
        System(sindri, "Sindri", "Infra Provisioner (Stamps)")
        System(heimdall, "Heimdall", "Discovery Maps")
    }

    Rel(sre, store, "Consulta/Aplica mudanças de topologia", "CLI/gRPC")
    Rel(vanir, store, "Registra Placement Rules", "gRPC")
    Rel(sindri, store, "Registra novos Stamps e clusters", "gRPC")
    Rel(heimdall, store, "Lê mapa de Stamps/Home para construir Topology Maps", "gRPC")
    Rel(bifrost_core, store, "Consome metadados via Sidecar", "mTLS/gRPC")
    Rel(bifrost_core, db_global, "Read/Write de dados quentes", "YSQL (via Sidecar)")

    Rel(rabbit, bifrost_core, "Replicação de Dados (Fanout)", "AMQP/TLS")
```

### 3.3 Modelo de Replicação e Consistência (Data Fabric)

O Bifrost adota o modelo **"O Dado cuida do Dado"**. A camada de persistência é ativa e responsável pela distribuição.

#### 1. Single Source of Truth

- **Write Path:** O Vanir grava no **Global Store** via Sidecar.
- **Replication Streamer:** Um componente interno do Yggdrasil (baseado em CDC/Debezium) monitora o _Write Ahead Log (WAL)_ do banco global.
- **Internal Bus:** Mudanças são publicadas em um barramento interno (RabbitMQ) gerenciado pelo Yggdrasil.

#### 2. Fluxo de Materialização (CDC)

1.  **Capture:** O Streamer detecta `INSERT Merchant X (Scope: [A, B])`.
2.  **Route:** O Streamer publica evento no RabbitMQ com Routing Key direcionada aos Targets.
3.  **Apply:** O Sidecar no `Stamp A` e `Stamp B` consome o evento e atualiza o banco local.

> **Vantagem:** Elimina o "Dual Write". A aplicação (Vanir) não precisa coordenar Banco+Fila. Se o commit ocorre, o CDC garante que a replicação acontecerá.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Resolução de Topologia pelo Sidecar

O Sidecar detecta automaticamente onde cada tenant reside usando o **Topology Service**.

> **Para detalhes de implementação técnicos (Cache Headers, Polling, Retry), veja:**
> 👉 **[Deep Dive: Mecânica de Discovery](./yggdrasil-sidecar.md#32-mecanica-de-discovery-watcher)**

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "🐦 Huginn"
    participant Sidecar as "🧭 Yggdrasil Sidecar"
    participant TopoSVC as "🛡️ Topology Service"
    participant YB as "🐘 YB Shard"

    Note over Huginn,Sidecar: 1. Huginn envia comando de leitura/escrita
    Huginn->>Sidecar: Query(tenant_id, entity_id)

    alt Cache Hit (topologia local)
        Sidecar->>YB: Execução direta na shard conhecida
        YB-->>Sidecar: Resultado
    else Cache Miss / Epoch desatualizado
        Sidecar->>TopoSVC: GetShardForTenant(tenant_id) [gRPC]
        TopoSVC-->>Sidecar: shard_id, conn_info, topology_epoch
        Sidecar->>Sidecar: ResolveCell(MerchantID)
        Sidecar->>YB: Execução na nova shard
        YB-->>Sidecar: Resultado
    end

    Sidecar-->>Huginn: Resultado (latência escondida pelo cache)
```

> [!NOTE]
>
> ### Nota de Escalabilidade (The C10M Problem)
>
> Para suportar milhões de Sidecars, implementamos uma **"Layer Defence"** usando **Nginx** como Internal CDN.
>
> 1.  **Topology Service:** Gera o mapa e define o header `Cache-Control: public, max-age=600`.
> 2.  **Nginx (Internal CDN):** Cacheia essa resposta na memória (Reverse Proxy Cache).
> 3.  **Resultado:** 99.9% dos requests param no Nginx e não chegam no código Go do serviço.
>
> **Decisão Formal:** Veja **[ADR-YGGDRASIL-23: Internal CDN](./ADR/ADR-YGGDRASIL-23-Internal-CDN.md)**.
>
> ```mermaid
> sequenceDiagram
>     participant Sidecar as 🧭 Sidecar (Client)
>     participant Nginx as 🛡️ Nginx (Internal CDN)
>     participant Service as 🛡️ Topology Service
>
>     Note over Sidecar, Nginx: 1. Request Massivo (100k/s)
>     Sidecar->>Nginx: GET /topology/map (If-None-Match: "v100")
>
>     alt Cache HIT (Ram/Disk)
>         Nginx-->>Sidecar: 304 Not Modified (0ms)
>     else Cache MISS / Expired
>         Note over Nginx, Service: 2. Request Único (1/s)
>         Nginx->>Service: GET /topology/map
>         Service-->>Nginx: 200 OK + Header "Cache-Control: max-age=600"
>         Nginx-->>Sidecar: 200 OK (New Map)
>     end
> ```

### 4.2 Atualização de Topologia (Novo Stamp)

O registro de novos Stamps e provisionamento de Shards passa pelo **Controller** para garantir consistência e evitar conflitos.

> **Para detalhes de Leader Election e Validação, veja:**
> 👉 **[Deep Dive: Yggdrasil Controller](./yggdrasil-controller.md)**

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "🔥 Sindri"
    participant Controller as "🧠 Controller"
    participant Vanir as "👁 Vanir"
    participant Heimdall as "🦅 Heimdall"
    participant TopoSVC as "🛡️ Topology Service"

    Note over Sindri,Controller: Escrita (Write Path) via Controller
    Sindri->>Controller: RegisterStamp(stamp_id, region, capacity)
    Controller-->>Sindri: OK (epoch++)
    Vanir->>Controller: UpdatePlacementRules(tenant_segment -> stamp_id)
    Controller-->>Vanir: OK (epoch++)

    Note over Heimdall,TopoSVC: Leitura (Read Path) via Gateway
    Heimdall->>TopoSVC: GetTopologySnapshot()
    TopoSVC-->>Heimdall: Mapa + topology_epoch
    Heimdall-->>Heimdall: Publica novos Topology Maps para SDKs
```

---

## 9. Registros de Decisão Arquitetural (ADRs)

| ID                      | Título                                  | Decisão Resumida                                           |
| :---------------------- | :-------------------------------------- | :--------------------------------------------------------- |
| **ADR‑YGGDRASIL‑01**    | Data Mesh com Sidecar                   | Acesso a dados sempre mediado pelo Sidecar.                |
| **ADR‑YGGDRASIL‑20**    | **Tiered Caching (Otter+Dragonfly)**    | Estratégia de cache L1 (Local) e L2 (Regional).            |
| **ADR‑YGGDRASIL‑21**    | **Topology Service Gateway**            | Gateway de leitura para proteger o banco global.           |
| **ADR‑YGGDRASIL‑22**    | **Controller Pattern**                  | Centralização de escritas de topologia para consistência.  |
| **ADR‑YGGDRASIL‑23**    | **Internal CDN (Nginx)**                | Uso de Proxy Cache para escalabilidade massiva de leitura. |
| **ADR‑YGGDRASIL‑08**    | Operacionalização via Yugabyte Operator | Uso de K8s Operator para gestão de estado.                 |
| **Legado (Deprecated)** | ADRs 14-18 (Rust/PoS)                   | **Substituídos** pela arquitetura atual (Go/Data Mesh).    |

---

## Apêndice B – Metadados

Metadados de implantação do Yggdrasil Topology Store.

| Campo                   | Valor                                                                                                                                                                                                                                                                                                         |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Tech Stack**          | Go 1.22, YugabyteDB 2.20.x, **YugabyteDB Operator**, Kubernetes 1.29+, **Local PV**                                                                                                                                                                                                                           |
| **Deployment Topology** | **Stamp‑MGMT (Control Plane Global)** — cluster único de Topology Store Global em Kubernetes                                                                                                                                                                                                                  |
| **Data Residency**      | Metadados de topologia podem ser replicados para leitura em outras regiões, mas a escrita é sempre feita no Stamp‑MGMT.                                                                                                                                                                                       |
| **Backup Strategy**     | Snapshots incrementais em MinIO Global, com replicação opcional para Object Storage externo (S3) para compliance. A replicação de snapshots para S3 externo (quando utilizada) não é dependência de runtime; é mecanismo de DR/compliance, alinhado à política global de Bifrost sobre dependências externas. |
