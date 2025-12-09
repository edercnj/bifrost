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
> Yggdrasil 2.2.0 já incorpora o modelo de Stamp‑MGMT (ADR‑BIFROST‑07); a numeração 2.2.x se refere ao contrato da Topology API, que permanece estável entre Bifrost 2.2 e 2.4.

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

### 1.1 ADR‑YGGDRASIL‑02 — Topology Store Global no Stamp‑MGMT

[ADR‑YGGDRASIL‑02] estabelece que o **Topology Store Global do Yggdrasil vive exclusivamente no Stamp‑MGMT**, como
parte da stack do **Bifrost Global Meta**:

- O cluster global é um **YugabyteDB executado via Operator em Kubernetes**, usando **StatefulSets + Local PV**.
- Ele roda **dentro do Stamp‑MGMT**, ao lado de outros componentes globais como `bifrost-global-meta`, Vanir,
  Sindri, Heimdall e Svalinn.
- **Não há dependência de bancos gerenciados externos** (RDS, Cosmos, etc.): toda a topologia reside em
  Kubernetes, respeitando a estratégia "Everything on Kubernetes" descrita em [ADR‑BIFROST‑07].
- Os Stamps regionais conectam-se ao Topology Store Global via mTLS, consumindo snapshots/streams de metadados
  e registrando seu próprio estado (heartbeats, lag de replicação, capacidade).

Em termos práticos, isso significa que **o cérebro de topologia do Bifrost está centralizado no Stamp‑MGMT**, mas
exposto de forma segura e cacheada para todos os Data Planes.

---

## 2. Stack Tecnológico

O Yggdrasil combina uma camada de controle global (Topology Store + Controllers) com uma malha de Sidecars locais.

| Domínio           | Componente              | Nome Técnico              | Tecnologia / Padrão                           | Justificativa Arquitetural                                                                               |
| :---------------- | :---------------------- | :------------------------ | :-------------------------------------------- | :------------------------------------------------------------------------------------------------------- |
| **Core Logic**    | Topology Controller     | `yggdrasil-controller`    | Go 1.22 + gRPC                                | Mantém o catálogo de Stamps/Shards, valida Epochs e publica mudanças de topologia.                       |
| **Storage**       | Topology Store Global   | `yggdrasil-meta-db`       | YugabyteDB 2.20.x via **YugabyteDB Operator** | Metadados críticos de topologia em cluster distribuído, com replicação síncrona entre AZs no Stamp‑MGMT. |
| **Sidecar**       | Data Plane Agent        | `yggdrasil-sidecar`       | Go 1.22 + gRPC                                | Resolve roteamento local de queries, SiP, caching e governança de queries.                               |
| **Replication**   | Cross‑Stamp Replication | `yugabytedb xCluster`     | xCluster / CDC                                | Replica projeções e metadados selecionados entre Stamps regionais.                                       |
| **Orchestration** | DB Orchestration        | `yugabyte-operator`       | Kubernetes Operator + StatefulSets + Local PV | Garante automação de operações de banco (scale, failover, upgrade) dentro do Stamp‑MGMT.                 |
| **API**           | Topology API            | `yggdrasil-topology-api`  | gRPC / REST                                   | Exposição de consultas de topologia para Vanir, Heimdall e Sindri.                                       |
| **Observability** | Metrics / Traces / Logs | `yggdrasil-otel-exporter` | Prometheus, OTEL, Loki                        | Métricas de lag, erros de roteamento e consistência de Epochs; correlação com transações do Huginn.      |

> [!NOTE]  
> Em linha com [ADR‑BIFROST‑07], **tanto o Topology Store Global quanto os controladores rodam exclusivamente em
> Kubernetes**. Não há dependências obrigatórias de serviços gerenciados fora do Stamp‑MGMT.

### 2.1 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro da orquestração de topologia:

#### 1. Yggdrasil Controller (The Brain)

- **Nome Técnico:** `yggdrasil-controller`
- **Papel:** Orquestrador de Topologia.
- **Responsabilidade:** Mantém o catálogo de Stamps, Shards e Tenants. Valida a criação de novos Stamps via Sindri e publica mudanças de topologia (Epochs).
- **Por que existe:** Centraliza a lógica de escrita e validação da topologia global, garantindo que não existam conflitos de alocação.

#### 2. Yggdrasil Sidecar (The Agent)

- **Nome Técnico:** `yggdrasil-sidecar`
- **Papel:** Agente de Data Plane.
- **Responsabilidade:** Roda junto ao Huginn em cada Cell. Resolve o roteamento (qual Shard acessar) com base na topologia cacheada, realiza SiP (Stand-in Processing) e gerencia conexões.
- **Por que existe:** Abstrai a complexidade da topologia distribuída da aplicação (Huginn), permitindo que o core seja agnóstico à infraestrutura.

#### 3. Yggdrasil Topology Store (The Vault)

- **Nome Técnico:** `yggdrasil-meta-db`
- **Papel:** Persistência Global de Metadados (YugabyteDB).
- **Responsabilidade:** Armazena a verdade absoluta sobre a topologia do Bifrost (quem é dono de qual dado).
- **Por que existe:** Fornece uma fonte única de verdade durável e altamente disponível para metadados críticos.

#### 4. Yggdrasil Topology API (The Gateway)

- **Nome Técnico:** `yggdrasil-topology-api`
- **Papel:** Interface de Leitura.
- **Responsabilidade:** Expõe endpoints gRPC para que serviços globais (Heimdall, Vanir, Sindri) consultem a topologia atual.
- **Por que existe:** Desacopla os consumidores do banco de dados (Store), permitindo evolução do schema sem quebrar contratos.

### 2.2 Deep Dive: Yggdrasil Sidecar & Smart Routing

O **Yggdrasil Sidecar** atua como um **Smart Client** (Tablet Aware), eliminando saltos de rede (hops) desnecessários.

#### 2.2.1 Mecânica de Roteamento (Tablet Aware)

Baseado no [ADR-YGGDRASIL-06], o Sidecar otimiza a conexão com o YugabyteDB.

**Gestão do Mapa de Partições (Topology Map):**

1. **Fonte:** O Sidecar conecta-se aos mestres do YugabyteDB (`yb-master`).
2. **Periodicidade de Atualização:** Híbrida.
   - **Proativa (Background):** A cada **30 segundos**, o Sidecar faz um poll leve para atualizar o mapa.
   - **Reativa (On Error):** Se tentar acessar um nó e receber erro de _Not Leader_, o Sidecar força uma atualização **imediata** do mapa para corrigir sua visão do cluster.
3. **Eficiência:** O mapa armazena **Hash Ranges** (ex: `0x000-0x0FF -> Tablet A`), ocupando poucos KB de RAM, independente do número de Merchants.

**Diagrama de Atualização e Lookup:**

```mermaid
sequenceDiagram
    autonumber
    participant Ticker as "⏱️ Ticker (30s)"
    participant Sidecar as "🧭 Yggdrasil Sidecar"
    participant Master as "👑 YB Master"
    participant Huginn as "🐦 Huginn"

    Note over Ticker, Master: 1. Ciclo de Atualização (Proativo)
    Ticker->>Sidecar: Trigger Refresh
    Sidecar->>Master: GetPartitionMap()
    Master-->>Sidecar: { Range[0-100]: NodeA, Range[101-200]: NodeB }
    Sidecar->>Sidecar: Atualiza RAM (Heap)

    Note over Huginn, Sidecar: 2. Uso do Mapa (Lookup)
    Huginn->>Sidecar: INSERT (MerchantID="M123")
    Sidecar->>Sidecar: Hash("M123") = 50
    Sidecar->>Sidecar: Lookup(50) = NodeA
    Sidecar->>Master: (Conexão Direta TCP com NodeA)
```

#### 2.2.2 Fluxo de Placement de Merchant (Global → Local)

O roteamento depende de saber em qual _Stamp_ o Merchant vive (Catalog Placement), conforme [ADR-YGGDRASIL-10].

1. **Definição (CP):** Vanir grava no **Topology Store Global** que `M123` vive no `Stamp-BR-South`.
2. **Replicação (AP):** O banco global replica esse dado via xCluster para o Yugabyte Regional.
3. **Uso (Local):** O Sidecar consulta o banco regional (ou cache) para descobrir o Home Stamp.

**Diagrama de Placement e Roteamento:**

```mermaid
flowchart TD
    subgraph Global_CP ["🌍 Stamp-MGMT (Global)"]
        Vanir[One-Time Definition] -->|1. Define Home| GlobalDB[(Topologia Global)]
    end

    subgraph Regional_Stamp ["🏗️ Stamp Regional"]
        GlobalDB -.->|2. xCluster Repl Async| LocalDB[(Topologia Local)]

        Sidecar[🧭 Sidecar]
        Sidecar -->|3. Lê Home Stamp| LocalDB

        Note["Decisão: Merchant M123<br/>mora neste Stamp?"]:::decision
        Sidecar -.- Note
    end

    classDef decision fill:#e1f5fe,stroke:#01579b,color:#000
```

#### 2.2.3 Resumo Visual do Roteamento Físico

A conexão final de dados (após saber o Stamp e o Tablet) é direta.

```mermaid
flowchart TD
    subgraph Compute_Pod ["Pod da Aplicação"]
        Huginn["🐦 Huginn"] -->|gRPC| Sidecar["🧭 Sidecar"]
    end

    subgraph Data_Layer ["YugabyteDB Cluster"]
        Node1["🐘 Nó 1 Follower"]
        Node2["🐘 Nó 2 Follower"]
        Node3["🐘 Nó 3 Leader"]
    end

    Sidecar -. "❌ Evita Hop" .-> Node1
    Sidecar == "✅ Conexão Direta Tablet Aware" ==> Node3

    Note["Sidecar sabe: Hash(M123) -> Nó 3"]:::note
    Tserver["T-Server Routing Trafego Interno"]

    Node1 -.->|Evitado| Tserver -.-> Node3

    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000
```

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

Este fluxo corresponde ao passo "3. Consulta Topologia" descrito em **Bifrost §4.1 (Data Routing Path)**.

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "🐦 Huginn"
    participant Sidecar as "🧭 Yggdrasil Sidecar"
    participant YggStore as "🌳 Topology Store (Stamp‑MGMT)"
    participant YB as "🐘 YB Shard"

    Note over Huginn,Sidecar: 1. Huginn envia comando de leitura/escrita
    Huginn->>Sidecar: Query(tenant_id, entity_id)

    alt Cache Hit (topologia local)
        Sidecar->>YB: Execução direta na shard conhecida
        YB-->>Sidecar: Resultado
    else Cache Miss / Epoch desatualizado
        Sidecar->>YggStore: GetShardForTenant(tenant_id) [mTLS]
        YggStore-->>Sidecar: shard_id, conn_info, topology_epoch
        Sidecar->>Sidecar: ResolveCell(MerchantID)
        Sidecar->>YB: Execução na nova shard
        YB-->>Sidecar: Resultado
    end

    Sidecar-->>Huginn: Resultado (latência escondida pelo cache)
```

### 4.2 Atualização de Topologia (Novo Stamp)

Este fluxo corresponde ao passo "3. Consulta Topologia" descrito em **Bifrost §4.1 (Data Routing Path)**.

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "🔥 Sindri"
    participant YggStore as "🌳 Yggdrasil Topology Store"
    participant Vanir as "👁 Vanir"
    participant Heimdall as "🦅 Heimdall"

    Sindri->>YggStore: RegisterStamp(stamp_id, region, capacity)
    YggStore-->>Sindri: OK (epoch++)
    Vanir->>YggStore: UpdatePlacementRules(tenant_segment -> stamp_id)
    YggStore-->>Vanir: OK (epoch++)
    Heimdall->>YggStore: GetTopologySnapshot()
    YggStore-->>Heimdall: Mapa + topology_epoch
    Heimdall-->>Heimdall: Publica novos Topology Maps para SDKs
```

---

## 5. Resiliência e Continuidade

- **RPO Topologia:** 0 (o Topology Store é replicado síncronamente entre AZs dentro do Stamp‑MGMT).
- **RTO Topologia:** < 15 minutos (recriação de nós via Operator e rejoin automático ao cluster).
- **xCluster:** Replicação assíncrona (`xCluster`) é usada apenas para dados derivados (projeções), nunca para o
  catálogo de topologia em si.

### 5.1 Sidecar Self-Protection (Backpressure) ([ADR-YGGDRASIL-09])

Para garantir que o Sidecar não degrade o Pod inteiro (afetando o Huginn) em momentos de estresse, implementamos mecanismos robustos de Load Shedding:

1. **Memory Circuit Breaker:**

   - O Sidecar monitora seu consumo de Heap em tempo real.
   - Se `Usage > 85%` (Hard Limit), rejeita novas conexões gRPC com `503 Busy`.
   - Isso força o client (Huginn) a fazer _Fail Fast_ em vez de aguardar um Timeout ou causar OOM.

2. **Disk I/O Throttling (SiP Protection):**

   - Durante o SiP (modo offline), o Sidecar limita a taxa de escrita no disco (PVC) se a latência de I/O subir.
   - Prioriza a estabilidade do nó sobre a aceitação de novas transações.

---

## 6. Governança e Operação

- **Ownership:** Time de Platform Engineering é dono do Topology Store Global.
- **Change Management:** qualquer alteração de Placement Rules ou criação de Stamps deve passar por change request
  auditável, gerando novos `topology_epoch`.
- **Acesso:** somente serviços do Stamp‑MGMT podem escrever no Topology Store (Sindri, Vanir, Heimdall); Sidecars
  possuem acesso apenas de leitura.

---

## 7. Especificações de Interfaces (Contratos)

### 7.1 Topology API (gRPC)

```protobuf
syntax = "proto3";
package yggdrasil.topology.v1;

service TopologyService {
  rpc GetShardForTenant (GetShardForTenantRequest)
      returns (GetShardForTenantResponse);

  rpc GetStampForTenant (GetStampForTenantRequest)
      returns (GetStampForTenantResponse);
}

message GetShardForTenantRequest {
  string tenant_id = 1;
  string topology_epoch = 2; // Epoch local do consumidor
}

message GetShardForTenantResponse {
  string stamp_id = 1;
  string shard_id = 2;
  string conn_string = 3;
  string topology_epoch = 4;
}

message GetStampForTenantRequest {
  string tenant_id = 1;
}

message GetStampForTenantResponse {
  string stamp_id = 1;
  string topology_epoch = 2;
}
```

---

## 8. Dependências Explícitas

| Componente          | Dependência                   | Criticidade | Impacto da Falha                                                            | Mitigação                                                        |
| :------------------ | :---------------------------- | :---------- | :-------------------------------------------------------------------------- | :--------------------------------------------------------------- |
| **Yggdrasil Store** | **Kubernetes (Stamp‑MGMT)**   | **Crítica** | Sem cluster K8s, não há orquestração do Yugabyte Operator nem APIs.         | Clusters dedicados de gestão com HA e upgrades blue/green.       |
| **Yggdrasil Store** | **YugabyteDB Operator**       | **Alta**    | Sem operator, operações de manutenção/scale tornam-se manuais e arriscadas. | Versionamento controlado, canary, integração com ADR‑BIFROST‑07. |
| **Yggdrasil Store** | **Local PV / Storage Class**  | **Alta**    | Perda de volumes críticos de metadados de topologia.                        | Storage replicado em 3 AZs, backups frequentes em MinIO Global.  |
| **Yggdrasil Store** | **Network (mTLS com Stamps)** | **Média**   | Sidecars não conseguem atualizar topologia; operam com epoch antigo.        | Cache local + política de expiração segura; alertas de drift.    |

---

## 9. Registros de Decisão Arquitetural (ADRs)

| ID                   | Título                                  | Decisão Resumida                                                                                             |
| :------------------- | :-------------------------------------- | :----------------------------------------------------------------------------------------------------------- |
| **ADR‑YGGDRASIL‑01** | Data Mesh com Sidecar                   | Acesso a dados sempre mediado pelo Sidecar, nunca diretamente do código de domínio ao banco.                 |
| **ADR‑YGGDRASIL‑02** | Topology Store Global no Stamp‑MGMT     | O catálogo global de topologia vive em um cluster YugabyteDB operado dentro do Stamp‑MGMT em Kubernetes.     |
| **ADR‑YGGDRASIL‑03** | Epoch‑Based Topology Change             | Toda mudança de topologia incrementa um `topology_epoch`, usado por consumidores para garantir consistência. |
| **ADR‑YGGDRASIL‑08** | Operacionalização via Yugabyte Operator | O Topology Store Global e replicações xCluster são sempre geridos via Operator + StatefulSets.               |
| **ADR‑YGGDRASIL‑09** | Sidecar Load Shedding                   | Implementar proteção ativa de recursos (Backpressure) no Sidecar para evitar OOM e degradação do Pod.        |

---

## Apêndice B – Metadados

Metadados de implantação do Yggdrasil Topology Store.

| Campo                   | Valor                                                                                                                                                                                                                                                                                                         |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Tech Stack**          | Go 1.22, YugabyteDB 2.20.x, **YugabyteDB Operator**, Kubernetes 1.29+, **Local PV**                                                                                                                                                                                                                           |
| **Deployment Topology** | **Stamp‑MGMT (Control Plane Global)** — cluster único de Topology Store Global em Kubernetes                                                                                                                                                                                                                  |
| **Data Residency**      | Metadados de topologia podem ser replicados para leitura em outras regiões, mas a escrita é sempre feita no Stamp‑MGMT.                                                                                                                                                                                       |
| **Backup Strategy**     | Snapshots incrementais em MinIO Global, com replicação opcional para Object Storage externo (S3) para compliance. A replicação de snapshots para S3 externo (quando utilizada) não é dependência de runtime; é mecanismo de DR/compliance, alinhado à política global de Bifrost sobre dependências externas. |
