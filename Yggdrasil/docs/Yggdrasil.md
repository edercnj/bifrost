---
id: yggdrasil-topology-store
title: Yggdrasil
type: Component-Architecture
version: 2.2.0 (Audit-Remediation)
compatibility: ["bifrost-v2.2", "vanir-v2.2", "sindri-v2.2"]
tech_stack:
  [
    "Go 1.22",
    "YugabyteDB 2.20.x (World State)",
    "immuDB (Authenticated Ledger)",
    "YugabyteDB Operator",
    "Kubernetes 1.29+",
    "Local PV",
    "gRPC",
  ]
domain: Data-Plane
owners: ["Bifrost Data Platform Team"]
status: Draft

# 🌳 Yggdrasil

**Tipo:** Unified Data Platform / Global Database & Topology
**Versão:** 2.2.0 (Unified Store)
**Escopo:** Global (Control Plane + Data Plane)
**Responsabilidade:** Ser a **Source of Truth Verificável** (Authenticated Ledger) para todos os dados persistentes do ecossistema Bifrost. Garante integridade matemática via **Merkle Trees** e disponibiliza estado consultável via **World State**.

> [!NOTE]
> Yggdrasil 2.2.0 já incorpora o modelo de Stamp‑MGMT (ADR‑BIFROST‑07); a numeração 2.2.x se refere ao contrato da Topology, que permanece estável entre Bifrost 2.2 e 2.4.

---

## Histórico de Versões

| Versão | Data       | Autor             | Descrição                                                                                          |
| ------ | ---------- | ----------------- | -------------------------------------------------------------------------------------------------- |
| 3.0.0  | 2026-01-08 | Antigravity       | Evolução para **Verifiable State Consensus**. Introdução do **immuDB** como Ledger e Merkle Trees. |
| 2.2.0  | 2025-11-28 | Bifrost Architect | Refatoração para Golden Template. Desacoplamento entre Topology Store Global e Sidecars regionais. |
| 2.1.0  | 2025-11-27 | Bifrost Architect | Introdução do conceito de Epoch de Catálogo e registro de Placement Rules no banco global.         |
| 1.0.0  | 2025-11-20 | Bifrost Architect | Versão inicial com xCluster entre Stamps regionais e Sidecar local acoplado ao Huginn.             |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                     | Definição                                                                                                                                                                       |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Yggdrasil Ledger**      | O "Coração Imutável". Banco de dados criptográfico (immuDB) que armazena o histórico auditável de todas as transações e a Raiz de Merkle Global.                                |
| **Yggdrasil World State** | A representação consultável do estado atual ("SQL View"). Implementado sobre o YugabyteDB, mas derivado matematicamente do Ledger.                                              |
| **Global Root Hash**      | O hash criptográfico (SHA-256) que representa a assinatura única do estado global do sistema em um dado momento. Substitui o conceito de "Epoch" para validação de integridade. |
| **Merkle Proof**          | Prova criptográfica que permite a um Sidecar verificar se um dado específico (ex: Tenant Placement) faz parte do Global Root Hash sem baixar o banco inteiro.                   |
| **Yggdrasil Sidecar**     | Agente de dados verificado. Além de roteamento e cache, agora valida **Merkle Proofs** antes de aceitar uma nova topologia como verdadeira.                                     |

---

## 1. Sumário Executivo

O **Yggdrasil** evoluiu de um "Banco de Dados Global" para uma **Plataforma de Consenso de Estado**. Ele garante que, embora os dados estejam fisicamente distribuídos, a sua integridade é matematicamente comprovável através de uma cadeia ininterrupta de hashes (Merkle Chain).

Yggdrasil agora separa a **Verdade** (Ledger) da **Visualização** (World State). Isso elimina a "Confiança Cega" na replicação de banco de dados e introduz a "Verificação Zero-Trust" na borda.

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

        subgraph Trust_Core ["🔐 Trust Core"]
            Ledger[("⛓️ immuDB (Ledger)")]
            WorldState[("🐘 YugabyteDB (World State)")]
        end

        TopoSVC["🛡️ Topology (Verifier/Gateway)"]

        %% New CDC Components
        Streamer["🌊 Streamer (Proof Generator)"]
        Rabbit["🐇 RabbitMQ (Internal Bus)"]

        Sindri -->|1. Register Stamp| Controller
        Controller -->|2. Commit Tx + Hash| Ledger
        Ledger -.->|3. Async Materialization| WorldState

        TopoSVC -->|4. Read State + Proof| WorldState
        TopoSVC -->|4. Verify Root| Ledger

        %% Replication Flow
        Ledger -.->|5. Merkle Tree Stream| Streamer
        Streamer -->|6. Publish Signed Event| Rabbit
    end

    subgraph Data_Plane ["⚡ Data Plane (Read/Write)"]
        App["📱 App (Huginn)"]
        Sidecar["🧭 Sidecar (Verifier)"]
        Cache[("🚀 Dragonfly (L2)")]
        TxStore[("🐘 YugabyteDB (Data)")]

        App -->|"gRPC (Local)"| Sidecar
        Sidecar -.->|"7. Poll Map + Verify Proof"| TopoSVC
        Sidecar -->|"8. Cache Ops"| Cache
        Sidecar ==>|"9. Direct TCP"| TxStore

        %% Event Consumption
        Rabbit -.->|"10. Sync Catalog"| Sidecar
    end
```

O ecossistema é dividido em:

| Componente            | Papel                                                                                               | Documentação Detalhada                                   |
| :-------------------- | :-------------------------------------------------------------------------------------------------- | :------------------------------------------------------- |
| **Yggdrasil Sidecar** | **Verifier Agent**: Roteamento, Caching e Validação de Provas Merkle na ponta.                      | **👉 [yggdrasil-sidecar](./yggdrasil-sidecar.md)**       |
| **Yggdrasil Ledger**  | **The Truth**: Banco Imutável (immuDB) que mantém a cadeia de custódia e integridade.               | _(documentação em construção)_                          |
| **World State**       | **The View**: Banco SQL (YugabyteDB) materializado a partir do Ledger para consultas complexas.     | **👉 [yggdrasil-store](./yggdrasil-store.md)**           |
| **Topology**          | **The Gateway**: Interface de leitura que serve mapas acompanhados de suas provas criptográficas.   | **👉 [yggdrasil-topology](./yggdrasil-topology.md)**     |
| **Yggdrasil Cache**   | **The Accelerator**: Camada de cache distribuído (Dragonfly/Redis) para dados quentes e Locks.      | **👉 [yggdrasil-cache](./yggdrasil-cache.md)**           |
| **Streamer**          | **The Prover**: Pipeline que gera provas de inclusão (Merkle Proofs) e distribui eventos assinados. | **👉 [yggdrasil-streamer](./yggdrasil-streamer.md)**     |
| **Controller**        | **The Brain**: Orquestrador que comita transações no Ledger e atualiza o World State.               | **👉 [yggdrasil-controller](./yggdrasil-controller.md)** |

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
        Component(ledger, "Yggdrasil Ledger", "immuDB", "Imutabilidade & Merkle Root")
        Component(world, "World State", "YugabyteDB", "Queries SQL & Relatórios")
        Component(rabbit, "Internal Data Bus", "RabbitMQ Global", "Eventos Assinados (Signed Events)")
        System(vanir, "Vanir", "Master Data / Placement Rules")
        System(sindri, "Sindri", "Infra Provisioner (Stamps)")
        System(heimdall, "Heimdall", "Discovery Maps")
    }

    Rel(sre, ledger, "Audita integridade / Histórico", "immoclient")
    Rel(vanir, world, "Lê dados de negócio", "SQL")
    Rel(sindri, ledger, "Comita nova infraestrutura", "gRPC")

    Rel(ledger, world, "Materializa estado", "Internal Sync")

    Rel(heimdall, world, "Lê mapas", "gRPC")
    Rel(bifrost_core, world, "Valida Provas", "mTLS/gRPC")

    Rel(rabbit, bifrost_core, "Replicação Verificável", "AMQP/TLS")
```

### 3.3 Modelo de Replicação e Consistência (Data Fabric)

O Bifrost adota o modelo **"O Dado cuida do Dado"**. A camada de persistência é ativa e responsável pela distribuição.

#### 1. Verifiable Source of Truth

- **Write Path:** Toda escrita crítica vai para o **Ledger** primeiro. O immuDB retorna um Hash e uma Prova de Inclusão.
- **Materialization:** O **World State** (SQL) é atualizado de forma consistente com o Ledger.
- **Replication:** O Streamer não apenas replica dados, ele anexa a **Merkle Proof** ao evento.

#### 2. Fluxo de "Trust-but-Verify"

1.  **Capture:** O Streamer detecta `INSERT Merchant X (Scope: [A, B])`.
2.  **Route:** O Streamer publica evento no RabbitMQ com Routing Key direcionada aos Targets.
3.  **Apply:** O Sidecar no `Stamp A` e `Stamp B` consome o evento, atualiza o banco local e verifica se o hash do evento bate com a Merkle Root global que ele conhece. Se falhar, o evento é rejeitado (Panic).

> **Vantagem:** O Sidecar não precisa "acreditar" no Streamer. Ele pode verificar matematicamente que o dado veio do Ledger inalterado.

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
> 1. **Topology Service:** Gera o mapa e define o header `Cache-Control: public, max-age=600`.
> 2. **Nginx (Internal CDN):** Cacheia essa resposta na memória (Reverse Proxy Cache).
> 3. **Resultado:** 99.9% dos requests param no Nginx e não chegam no código Go do serviço.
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

| Campo                   | Valor                                                                                                                                                                                                 |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Tech Stack**          | Go 1.22, **immuDB (Ledger)**, YugabyteDB 2.20.x, Kubernetes 1.29+, **Local PV**                                                                                                                       |
| **Deployment Topology** | **Stamp‑MGMT (Control Plane Global)** — Cluster immuDB (3 nós) + Cluster YugabyteDB (3 nós).                                                                                                          |
| **Data Residency**      | O Ledger é global e imutável. Cuidado extra com dados PII; preferir armazenar Hashes de PII no Ledger e o PII bruto no World State criptografado.                                                     |
| **Backup Strategy**     | **Ledger (immuDB):** snapshots periódicos + replicação contínua para Cold Storage (S3 Immutability), com cluster distribuído em múltiplas zonas de disponibilidade (multi‑AZ) e opção de réplica assíncrona em região de DR. Em caso de indisponibilidade total do Ledger, o sistema continua operando em **modo somente‑leitura** utilizando apenas o World State (sem registrar novos eventos no Ledger) até o failover/restore. O throughput de escrita esperado para o Ledger é igual ou superior ao da arquitetura anterior, pois o caminho de escrita é append‑only e desacoplado do consenso de validação. **World State (YugabyteDB):** snapshots convencionais e replicação nativa multi‑AZ; o estado pode ser sempre reconstruído ("replayed") a partir do Ledger. |
