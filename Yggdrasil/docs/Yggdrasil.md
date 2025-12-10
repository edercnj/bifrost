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

**Tipo:** Topology Store Global / Data Mesh Orchestrator  
**Versão:** 2.2.0 (Audit-Remediation)  
**Escopo:** Global (Control Plane + Data Plane)  
**Responsabilidade:** Manter a visão única da topologia de dados (Stamps, Shards, Tabelas) e expô-la de forma segura
para os Sidecars e serviços do Bifrost.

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

| Termo                     | Definição                                                                                                                                                                                  |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Yggdrasil**             | A "Árvore da Vida". Componente que mantém a topologia global de dados (Stamps, Shards, Tabelas) e coordena o roteamento inteligente entre Compute (Huginn) e Storage (YugabyteDB).         |
| **Topology Store Global** | Cluster lógico de banco de dados que armazena metadados de topologia (placement de tenants, shards, réplicas e xCluster).                                                                  |
| **Yggdrasil Sidecar**     | Agente de dados que roda ao lado do Huginn em cada Célula (Cell). Faz cache local, SiP e resolve qual shard/stamp acessar com base na topologia obtida do Topology Store Global.           |
| **Stamp‑MGMT**            | Stamp especial de gestão (Control Plane Global) onde residem os serviços globais do Bifrost, incluindo `bifrost-global-meta`, Yggdrasil Topology Store, Vanir, Sindri, Heimdall e Svalinn. |
| **Epoch de Catálogo**     | Versão monotonicamente crescente da topologia (ex: v1023). Usada para detectar drift entre Stamps e o Topology Store Global.                                                               |
| **Shard**                 | Partição lógica do banco de dados (`yb-tablet`) associada a um conjunto de tenants ou regiões.                                                                                             |
| **Cell DB**               | O banco de dados YugabyteDB ou Redis _dentro_ de uma célula, contendo apenas dados daquela célula.                                                                                         |
| **xCluster**              | Modo de replicação assíncrona do YugabyteDB entre clusters distintos (ex: Stamp BR-South → Stamp BR-Southeast) utilizado para replicar projeções ou dados de leitura.                      |
| **Topology Lease**        | Registro leve no Topology Store que garante que apenas um controlador (por região) executa operações destrutivas/impactantes na topologia ao mesmo tempo.                                  |

---

## 1. Sumário Executivo

O **Yggdrasil** é a espinha dorsal de dados do Bifrost. Ele mantém a visão única de onde cada pedaço de dado
vive fisicamente e oferece essa visão de forma consistente para todos os componentes (Huginn, Vanir, Sindri,
Heimdall e Sidecars). Sem o Yggdrasil, o sistema perde a capacidade de responder de forma determinística às
perguntas:

- **"Onde este Tenant mora?"** (Home Stamp / Shard)
- **"Quais réplicas podem responder leitura?"**
- **"Qual cluster é dono deste conjunto de tabelas?"**

## 2. Componentes Principais

### 2.1 Diagrama Unificado de Relacionamento

```mermaid
graph TD
    subgraph Control_Plane ["🎮 Control Plane (Write/Meta)"]
        Sindri["Sindri (Infra Provisioning)"]
        Controller["🧠 Controller (Write)"]
        TopoStore[("📚 Topology Store (Metadata)")]
        TopoSVC["🛡️ Topology (Read Gateway)"]

        Sindri -->|1. Register Stamp| Controller
        Controller -->|2. Write Map| TopoStore
        TopoSVC -->|3. Read Map| TopoStore
    end

    subgraph Data_Plane ["⚡ Data Plane (Read/Write)"]
        App["📱 App (Huginn)"]
        Sidecar["🧭 Sidecar"]
        Cache[("🚀 Dragonfly (L2)")]
        TxStore[("🐘 YugabyteDB (Data)")]

        App -->|"gRPC (Local)"| Sidecar
        Sidecar -.->|"4. Poll Map (30s)"| TopoSVC
        Sidecar -->|"5. Cache Ops"| Cache
        Sidecar ==>|"6. Direct TCP"| TxStore
    end
```

O ecossistema é dividido em:
posto por quatro partes principais, cada uma documentada em detalhes separadamente:

| Componente            | Papel                                                                                            | Documentação Detalhada                                   |
| :-------------------- | :----------------------------------------------------------------------------------------------- | :------------------------------------------------------- |
| **Yggdrasil Sidecar** | **Data Plane Agent**<br>Roteamento inteligente (Smart Routing), Caching (Otter/Dragonfly) e SiP. | **👉 [yggdrasil-sidecar](./yggdrasil-sidecar.md)**       |
| **Topology Store**    | **The Vault**<br>Banco de Dados Global (YugabyteDB) que guarda a verdade sobre a topologia.      | **👉[yggdrasil-store](./yggdrasil-store.md)**            |
| **Topology**          | **The Gateway**<br>Interface gRPC de leitura para serviços globais (Heimdall, Vanir).            | **👉 [yggdrasil-topology](./yggdrasil-topology.md)**     |
| **Yggdrasil Cache**   | **The Accelerator**<br>Camada de cache distribuído (Dragonfly/Redis) para dados quentes e Locks. | **👉 [yggdrasil-cache](./yggdrasil-cache.md)**           |
| **Controller**        | **The Brain**<br>Orquestrador que valida e registra novos Stamps e Shards.                       | **👉 [yggdrasil-controller](./yggdrasil-controller.md)** |

### 2.2 Yggdrasil Sidecar (Data Plane)

O detalhamento completa da arquitetura do Sidecar (Smart Routing, Cache L1/L2/L3, CQRS e SiP) foi extraído para um documento dedicado, visando melhor organização dos componentes.

> **👉 [Ver Detalhamento Técnico: Yggdrasil Sidecar](./yggdrasil-sidecar.md)**

**Resumo de Responsabilidades:**

- **Smart Routing:** Conexão direta aos Tablets do YugabyteDB.
- **Tiered Caching:** L1 (Otter) e L2 (Dragonfly) para proteção de latência.
- **Resiliência (SiP):** Buffer local criptografado para operações offline.
- **CQRS:** Segregação clara entre fluxos de Leitura (Projeções) e Escrita (Journal).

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
```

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

| ID                      | Título                                  | Decisão Resumida                                          |
| :---------------------- | :-------------------------------------- | :-------------------------------------------------------- |
| **ADR‑YGGDRASIL‑01**    | Data Mesh com Sidecar                   | Acesso a dados sempre mediado pelo Sidecar.               |
| **ADR‑YGGDRASIL‑20**    | **Tiered Caching (Otter+Dragonfly)**    | Estratégia de cache L1 (Local) e L2 (Regional).           |
| **ADR‑YGGDRASIL‑21**    | **Topology Service Gateway**            | Gateway de leitura para proteger o banco global.          |
| **ADR‑YGGDRASIL‑22**    | **Controller Pattern**                  | Centralização de escritas de topologia para consistência. |
| **ADR‑YGGDRASIL‑08**    | Operacionalização via Yugabyte Operator | Uso de K8s Operator para gestão de estado.                |
| **Legado (Deprecated)** | ADRs 14-18 (Rust/PoS)                   | **Substituídos** pela arquitetura atual (Go/Data Mesh).   |

---

## Apêndice B – Metadados

Metadados de implantação do Yggdrasil Topology Store.

| Campo                   | Valor                                                                                                                                                                                                                                                                                                         |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Tech Stack**          | Go 1.22, YugabyteDB 2.20.x, **YugabyteDB Operator**, Kubernetes 1.29+, **Local PV**                                                                                                                                                                                                                           |
| **Deployment Topology** | **Stamp‑MGMT (Control Plane Global)** — cluster único de Topology Store Global em Kubernetes                                                                                                                                                                                                                  |
| **Data Residency**      | Metadados de topologia podem ser replicados para leitura em outras regiões, mas a escrita é sempre feita no Stamp‑MGMT.                                                                                                                                                                                       |
| **Backup Strategy**     | Snapshots incrementais em MinIO Global, com replicação opcional para Object Storage externo (S3) para compliance. A replicação de snapshots para S3 externo (quando utilizada) não é dependência de runtime; é mecanismo de DR/compliance, alinhado à política global de Bifrost sobre dependências externas. |
