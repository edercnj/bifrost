---
id: yggdrasil-data-mesh
title: Yggdrasil
type: Data-Platform-Spec
version: 2.2.0 (Audit-Remediation)
compatibility: ["huginn-v2.2", "muninn-v2.2", "vanir-v2.1"]
tech_stack:
  [
    "Go 1.22+ (Sidecar)",
    "YugabyteDB 2.20.x (Distributed SQL)",
    "Rust 1.75+ (Core Node) [FUTURE]",
    "RocksDB v8.1+ (Ledger Storage) [FUTURE]",
    "libp2p v0.53+ (Gossip) [FUTURE]",
  ]
domain: Global-Data-Plane
owners: ["Bifrost Data Team"]Quero que você atualize o documento do Bifrost seguindo exatamente o mesmo padrão dos demais componentes do ecossistema (como Brokkr, Sindri e Vanir), adicionando:

## 1) Nova subseção: “Origem do Nome — Stamp”
Crie a subseção logo após a definição principal de Stamp ou logo após a primeira menção formal. O conteúdo deve ser escrito de forma clara, objetiva e alinhada com o estilo mitológico usado no projeto. Use o seguinte texto como base, adaptando apenas a formatação para o arquivo:

**Origem do Nome — Stamp**  
O termo *Stamp* vem do conceito de "carimbo geográfico". Um Stamp representa um selo físico padronizado (Cluster Kubernetes + Cluster de Dados + VPC) que é colocado no mapa de infraestrutura para indicar presença regional. A metáfora reforça que cada Stamp é uma unidade isolada, replicável e com blast radius controlado, usada para expansão e rotação de capacidade nas regiões. É o “carimbo” que define onde parte do Bifrost existe fisicamente.

## 2) Inserção de nova entrada no Glossário
No Glossário do documento (ou no apêndice onde o glossário vive), adicione a nova entrada:

**Stamp**  
Unidade física padrão composta por 1 Cluster Kubernetes, 1 Cluster de Dados e 1 VPC, localizada em uma região específica. Representa o bloco fundamental de infraestrutura no Bifrost, definindo isolamento físico, blast radius e limites de escala horizontal. Cada região pode conter múltiplos Stamps.

## 3) Regras que você deve seguir
- Preserve toda a estrutura existente do documento.  
- Não reescreva nada além do necessário para inserir a nota e o item do glossário.  
- Garanta que a nova entrada siga as convenções de formatação, estilo e vocabulário dos demais itens já existentes.  
- Não altere números de versão, compatibilidade ou metadados.  
- Não invente variações do termo: use sempre **Stamp**, no singular, capitalizado.  
- Caso já exista uma descrição parecida, harmonize as duas para evitar redundância.

Quando terminar, me retorne o documento revisado integralmente, validando que não há quebras de Markdown.
status: Draft
---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                                                                                                      |
| ------ | ---------- | --------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2.2.0  | 2025-11-28 | Technical Writer (AI) | Correção de inconsistências arquiteturais (Audit V2). Remoção de lógica de alocação (delegada ao Vanir). Limpeza de glossário duplicado. Padronização de ADRs. |
| 2.1.0  | 2025-11-27 | Senior Architect      | Refatoração para Golden Template. Adição de ADRs 01-13. Inclusão de analogia mitológica. Reorganização de diagramas e seções.                                  |

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                    | Definição                                                                                                                                                                                                                                                                                                  |
| ------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **CDC**                  | _Change Data Capture_. Replicação assíncrona entre shards/regions.                                                                                                                                                                                                                                         |
| **Core Node (DLT)**      | **[FUTURE]** Nó da rede blockchain (Rust) responsável pelo consenso global e manutenção da topologia. No MVP, toda topologia é gerenciada pelo Heimdall e Vanir.                                                                                                                                           |
| **Data Mesh**            | Plataforma de dados distribuída controlada centralmente e acessada localmente.                                                                                                                                                                                                                             |
| **Epoch**                | Período de tempo fixo (ex: 1 hora) onde um conjunto de validadores é eleito.                                                                                                                                                                                                                               |
| **Gossipsub**            | Protocolo de rede P2P (PubSub) usado para propagação eficiente de blocos e transações.                                                                                                                                                                                                                     |
| **Hot Data**             | Dados transacionais (Journal, Eventos) com alta frequência. Residem apenas no Stamp "Dono" (Home Stamp).                                                                                                                                                                                                   |
| **Infrastructure Stamp** | Unidade física isolada onde reside um cluster YugabyteDB dedicado.                                                                                                                                                                                                                                         |
| **L2 Cache**             | Cache distribuído (**Dragonfly**) usado pelo Projector Service para materializar projeções globais acessíveis por múltiplos Sidecars.                                                                                                                                                                      |
| **Master Data**          | Dados de configuração (Merchant, Terminal, Chaves) com baixa frequência de alteração. Devem existir em todos os Stamps.                                                                                                                                                                                    |
| **Merkle Patricia Trie** | Estrutura de dados usada para armazenar o estado global de forma criptograficamente verificável.                                                                                                                                                                                                           |
| **Proposer**             | Validador eleito deterministicamente para criar o bloco em um Slot específico.                                                                                                                                                                                                                             |
| **Sidecar Data Plane**   | Proxy local (Go) que executa cache, roteamento, TLS, SiP e pooling.                                                                                                                                                                                                                                        |
| **SiP Buffer**           | Buffer em disco (PVC) usado no modo _Stand‑in Processing_ (Offline).                                                                                                                                                                                                                                       |
| **Slot**                 | Unidade atômica de tempo (ex: 2s) dentro de uma Epoch, onde um bloco pode ser proposto.                                                                                                                                                                                                                    |
| **Stamp**                | Unidade física padrão composta por 1 Cluster Kubernetes, 1 Cluster de Dados e 1 VPC, localizada em uma região específica. Representa o bloco fundamental de infraestrutura no Bifrost, definindo isolamento físico, blast radius e limites de escala horizontal. Cada região pode conter múltiplos Stamps. |
| **Validator**            | Nó que participa do consenso, votando na validade dos blocos propostos.                                                                                                                                                                                                                                    |
| **xCluster Rep**         | _Cross-Cluster Replication_. Mecanismo do YugabyteDB para replicar tabelas específicas entre clusters diferentes de forma assíncrona.                                                                                                                                                                      |

---

## 1. Sumário Executivo

O **Yggdrasil** é o tecido conectivo de dados do Bifrost. Ele não é apenas um banco de dados, mas uma **Data Mesh** inteligente que abstrai a localização e a consistência dos dados.

> [!IMPORTANT] > **Arquitetura do Data Plane (MVP):** O Yggdrasil no MVP utiliza **YugabyteDB (SQL)** via Sidecar para todas as operações de dados, incluindo transações de pagamento (< 50ms) e metadados de configuração.
>
> **[FUTURE] Evolução para Dualidade (Control Plane + Data Plane):**
>
> - **Transactional Plane (Hot Path):** YugabyteDB via Sidecar (já implementado)
> - **Control Plane (Topology & Meta):** Core Node (Rust/DLT) com consenso Proof-of-Stake para garantir consistência global imutável de configurações, topologia e chaves. Esta camada será adicionada em fases futuras para auditoria criptográfica de metadados críticos.

Ele implementa o conceito de **Sidecar Data Plane**, onde cada serviço de negócio (como o Huginn) possui um acompanhante local que gerencia todas as interações de dados, cache e resiliência.

> **Nota Mitológica:** Na mitologia nórdica, Yggdrasil é a Árvore da Vida, o eixo que conecta e sustenta os nove mundos. Analogamente, este componente é a espinha dorsal de dados que conecta todas as regiões e stamps do Bifrost, servindo como o substrato vital onde a informação flui e persiste, independentemente de onde o processamento (Huginn) ocorra.

Usamos o conceito de **"Data Plane as a Sidecar"** ([ADR-YGGDRASIL-01]). A aplicação de negócio (Huginn) nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local via `localhost`, que gerencia pool de conexões, roteamento inteligente, cache e criptografia, garantindo que a aplicação seja puramente _stateless_.

---

## 2. Stack Tecnológico

| Componente            | Nome Técnico                  | Stack                          | Função                                                                                                                            | Origem / ADR       |
| :-------------------- | :---------------------------- | :----------------------------- | :-------------------------------------------------------------------------------------------------------------------------------- | :----------------- |
| **Sidecar Proxy**     | `yggdrasil-sidecar`           | **Go 1.22+**                   | Yggdrasil Sidecar: Proxy de acesso local (Data Plane). Baixo overhead. Cache L1 (Ristretto) + roteamento inteligente.             | `ADR-YGGDRASIL-01` |
| **Controller**        | `yggdrasil-controller`        | **Go 1.22+**                   | API de Gestão (Backoffice) para criar Tenants/Merchants e orquestrar alocação de Shards.                                          | `ADR-YGGDRASIL-03` |
| **Core Node**         | `yggdrasil-core-node`         | **Rust 1.75+ / libp2p v0.53+** | **[FUTURE]** Nó de consenso e topologia global ([ADR-YGGDRASIL-14], [ADR-YGGDRASIL-16]). Alta performance e segurança de memória. | `ADR-YGGDRASIL-14` |
| **Consensus**         | N/A                           | **Proof-of-Stake (PoS)**       | **[FUTURE]** Algoritmo de consenso determinístico com finalidade rápida (~2s) ([ADR-YGGDRASIL-17]).                               | `ADR-YGGDRASIL-17` |
| **Storage Engine**    | `yggdrasil-ledger` (Embedded) | **RocksDB v8.1+**              | **[FUTURE]** Storage local embutido no Core Node para o Ledger e State Trie ([ADR-YGGDRASIL-15]).                                 | `ADR-YGGDRASIL-15` |
| **Distributed DB**    | `yb-tserver`                  | **YugabyteDB 2.20.x**          | Armazenamento físico de dados de negócio (Off-Chain) nos Stamps ([ADR-YGGDRASIL-02]).                                             | `ADR-YGGDRASIL-02` |
| **Orchestration**     | `yugabyte-operator`           | **K8s Operator**               | Gestão automatizada de clusters de banco e _Self-Healing_.                                                                        | `ADR-YGGDRASIL-08` |
| **Topology Operator** | `yggdrasil-topology-operator` | **K8s Operator**               | Reconcilia a intenção de localização de dados (Tenants) com a configuração real do Yugabyte.                                      | -                  |

### 2.1 Bibliotecas e SDKs Internos

| Nome da Lib           | Linguagem | Propósito                                                                  | Origem             |
| :-------------------- | :-------- | :------------------------------------------------------------------------- | :----------------- |
| `yggdrasil-go-client` | Go        | Stubs gRPC gerados para `EventStore` e `ContextLoader`. Usado pelo Huginn. | `ADR-YGGDRASIL-13` |
| `yggdrasil-proto`     | Protobuf  | Repositório central de contratos `.proto` (API interna e Consenso).        | `ADR-YGGDRASIL-13` |

---

## 3. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a filosofia de design e a organização estrutural dos componentes, focando na abstração e segurança do acesso aos dados.

### 3.1 Drivers Arquiteturais

A arquitetura do Yggdrasil é guiada por decisões que priorizam a transparência de localização e a resiliência:

1.  **Abstração de Topologia (Location Transparency) ([ADR-YGGDRASIL-03]):** A aplicação desconhece IPs, Shards ou Senhas de banco. O Sidecar recebe atualizações de topologia (_Push_) do Control Plane e roteia dinamicamente.
2.  **Read-Your-Own-Writes (Cache Consistency) ([ADR-YGGDRASIL-04]):** O Sidecar atua como um "Projector" em tempo real. Ao receber um novo evento, ele o aplica ao estado atual na memória (L1 Cache), permitindo leitura imediata sem _round-trip_ ao disco.
3.  **Segurança Zero-Trust (mTLS) ([ADR-YGGDRASIL-05]):** Credenciais de banco nunca são expostas à App. O Sidecar utiliza certificados de curta duração (SPIFFE/SPIRE) e valida o token da aplicação local.
4.  **Smart Routing (Tablet-Awareness) ([ADR-YGGDRASIL-06]):** O Sidecar envia a query diretamente para o nó que detém o dado (Tablet Leader), evitando saltos internos (hops) no cluster do banco.
5.  **Connection Pooling Inteligente ([ADR-YGGDRASIL-07]):** O Sidecar mantém um pool pequeno e fixo de conexões "quentes" com o YugabyteDB, multiplexando milhares de requisições do Huginn.

### 3.2 Componentes e Serviços

A arquitetura é materializada nos seguintes componentes deployáveis:

| Nome Técnico                  | Tipo                      | Responsabilidade                                                                                                               |
| :---------------------------- | :------------------------ | :----------------------------------------------------------------------------------------------------------------------------- |
| `yggdrasil-core-node`         | **Service** (StatefulSet) | **[FUTURE]** Nó de consenso global (Control Plane). Mantém a topologia, chaves e metadados. Executa protocolo Gossipsub e PoS. |
| `yggdrasil-sidecar`           | **Sidecar** (Container)   | Yggdrasil Sidecar: Proxy de dados local (Data Plane). Gerencia pool de conexões Yugabyte, Cache L1, SiP (Offline) e mTLS.      |
| `yggdrasil-controller`        | **Service** (Deployment)  | API de Gestão (Backoffice) para criar Tenants/Merchants e orquestrar alocação de Shards.                                       |
| `yugabyte-operator`           | **Operator**              | Gerencia o ciclo de vida dos clusters YugabyteDB (Provisionamento, Scaling, Upgrades, Backups).                                |
| `yggdrasil-topology-operator` | **Operator**              | Reconcilia a intenção de localização de dados (ex: "Tenant A deve estar no Brasil") com a configuração real.                   |

### 3.2 Arquitetura de Containers (C4 Level 2)

O Yggdrasil opera com o **Sidecar** (Go) provendo acesso rápido local ao YugabyteDB. **[FUTURE]** O **Core Node** (Rust) será adicionado para manter consenso global de metadados críticos.

```mermaid
graph TB
    subgraph Pod_Yggdrasil ["📦 Yggdrasil Node Pod"]
        style Pod_Yggdrasil fill:#f5f5f5,stroke:#333

        subgraph Core_Container ["🦀 yggdrasil-core-node (Rust)"]
            style Core_Container fill:#e3f2fd,stroke:#2196f3
            Net["🌐 Networking<br/>(libp2p)"]
            Consensus["⚖️ Consensus<br/>(PoS/HotStuff)"]
            Mempool["📥 Mempool"]
            Storage["💾 Storage Engine<br/>(RocksDB)"]

            Net -- "Gossip" --> Mempool
            Mempool -- "Batch" --> Consensus
            Consensus -- "Commit" --> Storage
        end

        subgraph Sidecar_Container ["🐹 yggdrasil-sidecar (Go)"]
            style Sidecar_Container fill:#e8f5e9,stroke:#4caf50
            API["🔌 gRPC API<br/>(Data Plane)"]
            Cache["⚡ L1 Cache<br/>(Ristretto)"]
            SiP["🛡️ SiP Engine<br/>(Offline Mode)"]

            API -- "Read" --> Cache
            API -- "Write (Fail)" --> SiP
        end
    end

    %% Interações
    Sidecar_Container -- "gRPC (Localhost)" --> Core_Container
    Net -- "P2P (TCP/QUIC)" --> External_Peers["🌍 Other Peers"]
```

### 3.3 Topologia de Rede P2P

A rede é estruturada em camadas para garantir escalabilidade e baixa latência na propagação de blocos.

```mermaid
graph TB
    subgraph Global_Network ["🌍 Global P2P Network"]
        style Global_Network fill:#eceff1,stroke:#607d8b

        Seed1["🌱 Seed Node (US)"]
        Seed2["🌱 Seed Node (EU)"]
        Seed3["🌱 Seed Node (BR)"]

        subgraph Mesh_US ["Region: US-East"]
            Val1["🛡️ Validator 1"]
            Val2["🛡️ Validator 2"]
            Node1["👤 Full Node"]
        end

        subgraph Mesh_BR ["Region: SA-East"]
            Val3["🛡️ Validator 3"]
            Node2["👤 Full Node"]
            Node3["👤 Full Node"]
        end

        %% Conexões
        Seed1 --- Seed2
        Seed2 --- Seed3
        Seed3 --- Seed1

        Seed1 -. "Discovery" .-> Val1
        Seed3 -. "Discovery" .-> Val3

        Val1 <-->|"Gossipsub (Mesh)"| Val2
        Val3 <-->|"Gossipsub (Mesh)"| Node2
        Val1 <-->|"Gossipsub (Bridge)"| Val3
    end
```

### 3.4 Topologia de Infraestrutura Física (Data Sharding) ([ADR-YGGDRASIL-08])

O Yggdrasil é implantado seguindo o modelo de **Infrastructure Stamps**. Cada Cluster Kubernetes possui seu próprio cluster YugabyteDB dedicado. Isso isola falhas de dados: a corrupção de armazenamento em um Stamp não afeta vizinhos na mesma região.

### Origem do Nome — Stamp

O termo _Stamp_ vem do conceito de "carimbo geográfico". Um Stamp representa um selo físico padronizado (Cluster Kubernetes + Cluster de Dados + VPC) que é colocado no mapa de infraestrutura para indicar presença regional. A metáfora reforça que cada Stamp é uma unidade isolada, replicável e com blast radius controlado, usada para expansão e rotação de capacidade nas regiões. É o “carimbo” que define onde parte do Bifrost existe fisicamente.

```mermaid
graph TB
    subgraph K8s_Cluster ["Kubernetes Cluster - Region: sa-east-1"]
        style K8s_Cluster fill:#fcfcfc,stroke:#666,color:#000

        %% Camada de Gestão
        subgraph Management_Layer ["Namespace: </br>yugabyte-operator"]
            style Management_Layer fill:#e0f7fa,stroke:#006064,color:#000
            Operator["🤖 Yugabyte Operator<br/>(Controller Loop)"]
        end

        %% Camada de Dados
        subgraph Data_Layer ["Namespace: yugabyte-db"]
            style Data_Layer fill:#e8eaf6,stroke:#1a237e,color:#000

            subgraph K8s_Node_1 ["Node Físico A (NVMe)"]
                style K8s_Node_1 fill:#fff,stroke:#333,color:#000
                TServer_0["🐘 Pod: yb-tserver-0"]
                SSD_1[("💾 Local PV<br/>NVMe SSD")]
                TServer_0 <--> SSD_1
            end

            subgraph K8s_Node_2 ["Node Físico B (NVMe)"]
                style K8s_Node_2 fill:#fff,stroke:#333,color:#000
                TServer_1["🐘 Pod: yb-tserver-1"]
                SSD_2[("💾 Local PV<br/>NVMe SSD")]
                TServer_1 <--> SSD_2
            end
        end

        Operator -. "Watch & Heal" .-> TServer_0
        Operator -. "Watch & Heal" .-> TServer_1
    end
```

### 3.5 Estratégia de Dados Multi-Stamp (Sindri-Aware) ([ADR-YGGDRASIL-09])

Com a introdução de múltiplos _Infrastructure Stamps_ por região, o Yggdrasil implementa uma estratégia de dados híbrida para garantir que o failover seja possível sem "Cold Start".

```mermaid
graph TB
    subgraph Control_Plane ["🌍 Control Plane"]
        Vanir["👁 Vanir (Master Data)"]
    end

    subgraph AWS_Region ["☁️ Região: us-east-1"]

        %% STAMP A
        subgraph Stamp_A ["Stamp A (Primary)"]
            style Stamp_A fill:#fff,stroke:#333
            YB_A[("🐘 Yugabyte A")]

            subgraph Data_A ["Dados"]
                M_Data_A[("🗂️ Merchant Config")]
                J_Data_A[("⚡ Journal (Hot)")]
            end
        end

        %% STAMP B
        subgraph Stamp_B ["Stamp B (Failover)"]
            style Stamp_B fill:#f9f9f9,stroke:#333
            YB_B[("🐘 Yugabyte B")]

            subgraph Data_B ["Dados"]
                M_Data_B[("🗂️ Merchant Config")]
                J_Data_B[("⚡ Journal (Hot)")]
            end
        end
    end

    %% FLUXOS DE DADOS

    %% 1. Cadastro
    Vanir -- "1. Publish Event" --> YB_A

    %% 2. Replicação xCluster (Só Config)
    M_Data_A -. "2. xCluster Rep Async" .-> M_Data_B

    %% 3. Journal é Isolado
    J_Data_A x-.-x J_Data_B

    %% NOTA EXPLICATIVA
    Note["O Journal não se mistura.<br/>Mas a Configuração<br/> é espelhada.<br/>Se Stamp A cair, Stamp B <br/>conhece o Merchant."]
    style Note fill:#ff9,stroke:#333
```

#### Fluxo de Replicação xCluster (Master Data)

```mermaid
flowchart LR
    Vanir["Vanir (Master Data)"]
    YB_A["Yugabyte Stamp A"]
    YB_B["Yugabyte Stamp B"]

    Vanir -- "Write-Through" --> YB_A
    YB_A -- "CDC xCluster (Config)" --> YB_B
    YB_B -. "Hot Data não replicado" .- YB_A
    YB_B -- "Read Local Config" --> YB_B
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Fluxo de Propagação de Blocos

Como um novo bloco de transações viaja da criação até a finalização na rede.

```mermaid
sequenceDiagram
    autonumber
    participant Proposer as "👑 Proposer (Leader)"
    participant Gossip as "📢 Gossipsub Network"
    participant Validator as "🛡️ Validator"
    participant Storage as "💾 Local Storage"

    Note over Proposer: 1. Block Creation
    Proposer->>Proposer: Pack Transactions
    Proposer->>Proposer: Sign Block (BLS)

    Note over Proposer, Gossip: 2. Propagation
    Proposer->>Gossip: Publish(Topic="/block/v1", Block)
    Gossip->>Validator: Receive(Block)

    Note over Validator: 3. Validation
    Validator->>Validator: Verify Signature
    Validator->>Validator: Execute State Transition

    alt Block Valid
        Validator->>Gossip: Broadcast Vote (Attestation)
        Validator->>Storage: Persist Block (Unfinalized)
    else Block Invalid
        Validator--xGossip: Drop & Ban Peer
    end
```

### 4.2 Fluxo de Consenso (Control Plane vs Data Plane)

Este diagrama ilustra a separação crítica entre o fluxo de **Pagamento (Rápido)** e o fluxo de **Topologia (Consenso Global)**.

```mermaid
sequenceDiagram
    participant Huginn
    participant Sidecar as Yggdrasil Sidecar (Go)
    participant YB as YugabyteDB (SQL)
    participant Core as Yggdrasil Core Node (Rust/DLT)

    Note over Huginn, YB: Caminho Crítico (Data Plane)
    Huginn->>Sidecar: 1. Write(PaymentEvent)
    Sidecar->>YB: 2. INSERT INTO Journal (SQL)
    YB-->>Sidecar: 3. ACK
    Sidecar-->>Huginn: 4. 202 Accepted

    Note over Sidecar, Core: Caminho de Controle (Topology)
    Sidecar->>Core: 5. Propose(NewTopology)
    Core->>Core: 6. Gossip & PoS Consensus
    Core-->>Sidecar: 7. Block Finalized
```

### 4.3 Fluxo de Consenso (Votação) ([ADR-YGGDRASIL-18])

O processo de decisão para atingir finalidade em um bloco.

> **Nota sobre Seleção de Proposer:** O Proposer de cada slot é escolhido deterministicamente usando uma função VRF (Verifiable Random Function) baseada no stake do validador. Isso evita ataques de previsão de líder.
>
> **Nota sobre Forks:** Em caso de bifurcação, a rede utiliza a regra **LMD-GHOST** (Latest Message Driven GHOST) para escolher a cadeia canônica com maior peso de atestações.

```mermaid
flowchart TD
    Start("Início do Slot") --> Select{"Sou o Proposer?"}

    Select -- "Sim" --> Create["Criar Bloco"]
    Create --> Broadcast["Propagar Bloco"]

    Select -- "Não" --> Wait["Aguardar Bloco"]
    Wait --> Receive{"Bloco Recebido?"}

    Receive -- "Sim" --> Validate{"Válido?"}
    Receive -- "Não (Timeout)" --> VoteNil["Votar NIL (Skip)"]

    Validate -- "Sim" --> Vote["Emitir Voto (Attestation)"]
    Validate -- "Não" --> Slashing["Reportar Malícia"]

    Broadcast --> Finalize
    Vote --> Finalize
    VoteNil --> Finalize

    Finalize{"Quorum > 2/3?"}
    Finalize -- "Sim" --> Commit["Commit & Finalize"]
    Finalize -- "Não" --> Fork["Fork Choice Rule (LMD-GHOST)"]

    style Commit fill:#c8e6c9,stroke:#2e7d32
    style Slashing fill:#ffcdd2,stroke:#c62828
```

#### Consenso (Parâmetros)

```mermaid
flowchart LR
    Proposer["Proposer"]
    Validators["Validators (≥2/3 quorum)"]
    Slot["Slot = 2s"]
    Finality["Finality ~2 slots"]
    ForkChoice["Regra LMD-GHOST"]

    Proposer -- "Propõe bloco" --> Validators
    Validators -- "Votam" --> Finality
    Finality -- "Alcança" --> ForkChoice
    ForkChoice -- "Resolve forks" --> Proposer
    Slot -- "Marca tempo" --> Proposer
```

### 4.4 Fluxo de Materialização de Topologia (Placement)

O Yggdrasil não decide onde os dados residem; ele apenas executa a decisão do Vanir.

```mermaid
sequenceDiagram
   autonumber
   participant Vanir as 👁 Vanir (Placement Hub)
   participant Controller as 🎮 Yggdrasil Controller
   participant Sidecar as 🧭 Yggdrasil Sidecar (Stamp A)
   participant Yugabyte as 🐘 YugabyteDB (Stamp A)

   Note over Vanir: Decisão de Placement Tomada
   Vanir->>Controller: PublishTopology(Merchant-999 -> Stamp A)

   Controller->>Controller: Update Global State Trie
   Controller->>Yugabyte: INSERT INTO sys_topology (M-999 -> Stamp A)

   Note over Sidecar: Sidecar recebe atualização via Gossip/CDC
   Sidecar->>Sidecar: Invalidate Cache (M-999)

   Note over Sidecar: Pronto para receber tráfego
```

### 4.5 Ciclo de Vida do Nó

```mermaid
stateDiagram-v2
    [*] --> Bootstrap : Startup

    Bootstrap --> Syncing : Connect to Peers
    Syncing --> Syncing : Download Blocks

    Syncing --> Active : Synced (Head)

    Active --> Validating : Staked > Min
    Validating --> Active : Unstaked

    Active --> Error : Panic/Corruption
    Validating --> Slashing : Malicious Act

    Slashing --> [*] : Banned
    Error --> Bootstrap : Restart
```

---

## 5. Resiliência e Continuidade ([ADR-YGGDRASIL-10])

### 5.1 Stand-in Processing (SiP) ([ADR-YGGDRASIL-11])

O SiP é o mecanismo de sobrevivência gerenciado pelo Sidecar para garantir disponibilidade (AP) em falha total do banco.

```mermaid
stateDiagram-v2
    [*] --> Healthy

    Healthy --> Degraded : DB Error > 3
    Degraded --> Degraded : Write Request (Buffer)
    Degraded --> Degraded : Read Request (Cache)

    Degraded --> Draining : Probe Success
    Draining --> Draining : Buffer > 0 (Flush)

    Draining --> Healthy : Buffer Empty
    Healthy --> [*]
```

| Estado Atual | Gatilho               | Próximo Estado | Ação do Sidecar                                       |
| ------------ | --------------------- | -------------- | ----------------------------------------------------- |
| **HEALTHY**  | `db_error_count > 3`  | **DEGRADED**   | Abrir Circuit Breaker. Ativar escrita em disco (PVC). |
| **DEGRADED** | Requisição de Escrita | **DEGRADED**   | Serializar no buffer local. Retornar `202 Accepted`.  |
| **DEGRADED** | Requisição de Leitura | **DEGRADED**   | Servir do Cache L1/L2. Se miss -> Erro.               |
| **DEGRADED** | `probe_success`       | **DRAINING**   | Fechar Circuit Breaker. Iniciar Worker de Drenagem.   |
| **DRAINING** | `buffer_len > 0`      | **DRAINING**   | Ler lote do disco -> Inserir no Banco (Rate Limited). |
| **DRAINING** | `buffer_len == 0`     | **HEALTHY**    | Desligar Worker. Retornar operação normal.            |

#### Sequência: Escrita/Leitura com SiP

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "Huginn"
    participant Sidecar as "Yggdrasil Sidecar"
    participant YB as "YugabyteDB"
    participant PVC as "SiP PVC"

    Huginn->>Sidecar: PublishEvent
    Sidecar->>YB: INSERT Journal
    alt DB lento/erro
        Sidecar--xYB: Falha (>3 ou P99>500ms)
        Sidecar->>PVC: Bufferiza evento (SiP)
        Sidecar-->>Huginn: 202 Accepted
    else DB saudável
        YB-->>Sidecar: OK
        Sidecar-->>Huginn: 200 OK
    end
    Note over Sidecar: Em DRAINING, lê do PVC e reenvia ao YB com rate limit.
```

### 5.2 Garantias de Implantação (StatefulSet)

Para que o SiP funcione, a camada de computação (Huginn + Sidecar) deve ser um **StatefulSet**:

1.  **Identidade Persistente:** Se o Pod reiniciar, ele volta com o mesmo nome (`huginn-0`).
2.  **Sticky Storage:** O novo Pod remonta o mesmo PVC do anterior, permitindo que o buffer não drenado seja recuperado após um crash.

### 5.3 Mitigação de "Cold Cache" (Cache Warming)

Quando o Sindri cria um novo Stamp (Stamp C):

1.  Ele configura o **xCluster Replication** apontando dos Stamps existentes para o Stamp C.
2.  O Stamp C começa a "sugar" o Master Data histórico.
3.  O Sindri monitora o lag de replicação. Apenas quando a sincronia inicial dos dados cadastrais estiver concluída, o Sindri autoriza o Brokkr a iniciar a publicação das Células no Heimdall.

---

## 6. Governança e Operação

### 6.1 Classificação de Dados (Tiered Storage)

| Tipo de Dado            | Exemplo                                                             | Estratégia de Replicação                                                                          | Comportamento em Failover                                                       |
| :---------------------- | :------------------------------------------------------------------ | :------------------------------------------------------------------------------------------------ | :------------------------------------------------------------------------------ |
| **Tier 0: Master Data** | Configs de Merchant, Chaves de Criptografia, Cadastro de Terminais. | **Bynchronous Geo-Distribution (Stretched Cluster):** Replicado para _todos_ os Stamps da região. | **Transparente.** O Stamp B já possui a configuração localmente.                |
| **Tier 1: Hot Data**    | Payment Journal, Idempotency Keys recentes.                         | **Local (Pinned):** Mantido apenas no Stamp de origem (Home).                                     | **Blind/Fresh:** Stamp B inicia um novo histórico. Não vê o passado do Stamp A. |
| **Tier 2: Global Meta** | Mapa de Topologia (Onde está o Merchant?).                          | **Global Stretched (Source of Truth)** -> xCluster Async Broadcast (Local Cache)                  | Leitura Local (AP) sempre disponível. Escrita (CP) depende de quórum global.    |

> [!NOTE] > Em failover, a Spare Cell opera com Journal local (Tier 1 fresh). O Home não é acessado enquanto indisponível; a reconciliação ocorre via CDC/compensação quando o Home volta.

### 6.2 Schema Físico (Event Sourcing) ([ADR-YGGDRASIL-12])

Utilizamos uma chave primária composta para garantir Data Locality.

```sql
CREATE TABLE payment_journal (
    tenant_id           UUID NOT NULL,
    payment_id          UUID NOT NULL, -- Stream ID
    sequence_id         INT NOT NULL,  -- Ordenação
    event_type          VARCHAR(50) NOT NULL,
    payload             JSONB NOT NULL,
    created_at          TIMESTAMPTZ DEFAULT NOW(),

    -- Partition Key: (tenant_id, payment_id) -> Mesmo Shard
    -- Clustering Key: sequence_id -> Ordenado no disco
    PRIMARY KEY ((tenant_id, payment_id) HASH, sequence_id ASC)
);
```

---

## 7. Observabilidade e Telemetria

O Yggdrasil é a espinha dorsal de dados. Sua observabilidade foca na latência do Sidecar e na saúde do mecanismo de SiP.

### 7.1 Métricas do Sidecar

| Métrica                           | Tipo      | Descrição                                         | Labels                   |
| :-------------------------------- | :-------- | :------------------------------------------------ | :----------------------- |
| `yggdrasil_sidecar_query_latency` | Histogram | Tempo de execução da query (incluindo pool wait). | `query_type`, `shard_id` |
| `yggdrasil_connection_pool_usage` | Gauge     | Número de conexões ativas com o YugabyteDB.       | `state` (idle/active)    |

### 7.2 Métricas do SiP (Stand-in Processing)

| Métrica                               | Tipo    | Descrição                                           | Labels      |
| :------------------------------------ | :------ | :-------------------------------------------------- | :---------- |
| `yggdrasil_sip_buffer_usage_bytes`    | Gauge   | Tamanho atual do buffer em disco (PVC).             | `pvc_name`  |
| `yggdrasil_sip_events_buffered_total` | Counter | Total de eventos desviados para o buffer (Offline). | `tenant_id` |

### 7.3 Logs Estruturados

```json
{
  "level": "warn",
  "ts": "2023-10-27T10:00:00Z",
  "component": "yggdrasil-sidecar",
  "event": "slow_query",
  "duration_ms": 500,
  "query_hash": "a1b2c3d4...",
  "shard_id": "br-south-1",
  "rows_returned": 1500
}
```

### 7.4 SLIs/SLAs do Data Plane

| Indicador                      | Meta / Threshold | Observação                                              |
| :----------------------------- | :--------------- | :------------------------------------------------------ |
| **Latência P99 (Write)**       | < 50 ms          | Inclui pool do Sidecar; se > 500 ms → ativa SiP.        |
| **Latência P99 (Read)**        | < 30 ms          | Cache L1/L2 ativo; cache miss pode ser maior.           |
| **Cache Hit L1/L2**            | > 90%            | Abaixo disso dispara prefetch/warming.                  |
| **Lag xCluster (Master Data)** | < 5 s            | Monitora replicação entre Stamps.                       |
| **Erro gRPC (Publish/Get)**    | < 0.1%           | Se > 0.5% por 5 min → gatilho de investigação/failover. |
| **Uso de Pool (Max Active)**   | < 80%            | Evita saturação de conexões para YugabyteDB.            |

---

## 8. Especificações de Interfaces (Contratos) ([ADR-YGGDRASIL-13])

O contrato define como o Huginn publica fatos e reconstrói estados via Sidecar.

### 8.1 API Interna: Sidecar ↔ Shards (Data Plane)

```protobuf
syntax = "proto3";
package yggdrasil.events.v1;

service EventStore {
  // Escrita: O Huginn publica um fato imutável.
  rpc PublishEvent (PublishEventRequest) returns (PublishEventResponse);

  // Leitura: O Huginn pede o estado atual (reconstruído/projetado).
  rpc GetProjection (GetProjectionRequest) returns (GetProjectionResponse);
}

service ContextLoader {
  // Chamado pelo Huginn no início da transação para carregar tudo que precisa
  // sem fazer N+1 queries. O Sidecar resolve Shards e Cache.
  rpc GetPaymentContext (GetContextRequest) returns (GetContextResponse);
}

message GetContextRequest {
  string merchant_id = 1;
  string device_id = 2;
}

message GetContextResponse {
  MerchantConfig merchant = 1; // Taxas, Regras, Home Shard
  TerminalConfig device = 2;   // Chaves, Capabilities
  bool is_offline_mode = 3;    // Flag se o Sidecar está operando em SiP
}

// --- Mensagens de Escrita ---

message PublishEventRequest {
  string tenant_id = 1;
  string stream_id = 2;       // O ID da Transação (PaymentID)
  string event_type = 3;      // Ex: AUTHORIZED, CAPTURED, REVERSED
  int32 expected_version = 4; // Controle de Concorrência Otimista (0 para novo)
  bytes payload_json = 5;     // O dado do negócio (Request + Response)
  map<string, string> metadata = 6; // TraceID, UserID, OriginIP
}

message PublishEventResponse {
  bool success = 1;
  int32 current_version = 2; // A nova versão após inserção
  string error_reason = 3;   // Preenchido se success = false
}

// --- Mensagens de Leitura ---

message GetProjectionRequest {
  string tenant_id = 1;
  string stream_id = 2;
  bool consistent_read = 3; // Se true, força leitura do Leader (mais lento)
}

message GetProjectionResponse {
  string stream_id = 1;
  int32 last_version = 2;      // A versão mais recente aplicada
  bytes state_snapshot_json = 3; // O objeto "Payment" consolidado (Reduce)
  bool is_archived = 4;
}
```

### 8.2 API de Consenso: Core Node (Control Plane)

```protobuf
syntax = "proto3";
package yggdrasil.consensus.v1;

service ConsensusService {
  // Submete uma transação assinada para o Mempool global
  rpc SubmitTransaction (SubmitTransactionRequest) returns (SubmitTransactionResponse);

  // Consulta o estado de um bloco ou transação
  rpc GetBlock (GetBlockRequest) returns (GetBlockResponse);
}

message SubmitTransactionRequest {
  bytes signed_transaction = 1; // Payload serializado e assinado (BLS/Ed25519)
}

message SubmitTransactionResponse {
  string tx_hash = 1;
  bool accepted_in_mempool = 2;
  string error_message = 3;
}

message GetBlockRequest {
  uint64 slot = 1;
}

message GetBlockResponse {
  bytes block_header = 1;
  repeated bytes transactions = 2;
  bool is_finalized = 3;
}
```

### 8.3 Matriz de Interfaces e Timeouts

| Interface/Serviço                     | Protocolo/Porta                     | Segurança               | Timeout / Retry                         | Observações                                           |
| :------------------------------------ | :---------------------------------- | :---------------------- | :-------------------------------------- | :---------------------------------------------------- |
| Huginn ↔ Sidecar (EventStore/Context) | gRPC v1 @ localhost:7443 [INFERIDO] | mTLS (SPIFFE) + JWT opc | 200 ms; 3 retries (backoff exponencial) | `PublishEvent`, `GetProjection`, `GetPaymentContext`. |
| Sidecar ↔ YugabyteDB (YSQL)           | PostgreSQL wire @ 5433              | mTLS (SPIFFE)           | 100 ms; retries via driver              | Smart Routing para Tablet Leader (ADR-YGGDRASIL-06).  |
| Sidecar ↔ xCluster Replication        | CDC (Yugabyte) @ 5433               | mTLS                    | Lag alvo < 5 s; alerta se > 10 s        | Apenas Master Data replicado; Hot Data é pinned.      |
| Sidecar ↔ Cache L2 (Dragonfly)        | RESP @ 6379                         | mTLS                    | 50 ms; 2 retries                        | Warming se hit-ratio < 90%.                           |
| Control Plane (Core Node) ↔ Peers     | libp2p/Gossipsub + PoS              | TLS/Noise               | Slot time 2s; quorum > 2/3              | Mantém topologia/chaves; não carrega Hot Data.        |

---

## 9. Dependências Explícitas

| Componente    | Dependência        | Criticidade | Impacto da Falha              | Mitigação                              | Origem             |
| :------------ | :----------------- | :---------- | :---------------------------- | :------------------------------------- | :----------------- |
| **Yggdrasil** | **YugabyteDB**     | **Crítica** | Perda de consistência global. | **SiP Mode:** Buffer em disco local.   | `ADR-YGGDRASIL-02` |
| **Yggdrasil** | **Network L3**     | **Crítica** | Isolamento do Sidecar.        | **SiP Mode:** Operação offline.        | -                  |
| **Yggdrasil** | **Local PV (SSD)** | **Alta**    | Falha na buffer SiP.          | **Crash:** Pod reinicia em outro Node. | `ADR-YGGDRASIL-11` |

---

## 10. Registros de Decisão Arquitetural (ADRs)

| ID                     | Título                                                                            | Contexto                                                           | Decisão                                                  |
| :--------------------- | :-------------------------------------------------------------------------------- | :----------------------------------------------------------------- | :------------------------------------------------------- |
| **[ADR-YGGDRASIL-01]** | **Yggdrasil como Data Mesh Global baseado em Sidecar Data Plane**                 | Necessidade de abstração de dados distribuídos.                    | Accepted                                                 |
| **[ADR-YGGDRASIL-02]** | **Adoção de YugabyteDB como Banco Distribuído e Topology Store Global**           | Necessidade de consistência geo-distribuída.                       | Accepted                                                 |
| **[ADR-YGGDRASIL-03]** | **Location Transparency através de Topologia gerenciada e Sidecar-Aware**         | Complexidade de roteamento em sharding dinâmico.                   | Accepted                                                 |
| **[ADR-YGGDRASIL-04]** | **Read-Your-Own-Writes via Sidecar Projector e L1 Cache em Memória**              | Latência de rede em leituras pós-escrita.                          | Accepted                                                 |
| **[ADR-YGGDRASIL-05]** | **Segurança Zero-Trust no Data Plane com mTLS e Autenticação de Pod**             | Risco de exposição de credenciais de banco.                        | Accepted                                                 |
| **[ADR-YGGDRASIL-06]** | **Smart Routing com Consciência de Tablet Leaders no YugabyteDB**                 | Overhead de saltos extras (hops) no cluster DB.                    | Accepted                                                 |
| **[ADR-YGGDRASIL-07]** | **Connection Pooling Inteligente no Sidecar para Proteger o Banco**               | Sobrecarga de conexões em arquitetura serverless/microservices.    | Accepted                                                 |
| **[ADR-YGGDRASIL-08]** | **Banco em Kubernetes com YugabyteDB Operator e Local Persistent Volumes (NVMe)** | Necessidade de automação e performance de I/O.                     | Accepted                                                 |
| **[ADR-YGGDRASIL-09]** | **Estratégia Multi-Stamp com Classificação de Dados e xCluster Replication**      | Requisito de isolamento de falhas e DR.                            | Accepted                                                 |
| **[ADR-YGGDRASIL-10]** | **Modelo CP/AP com Topologia Global Forte e Cópias Locais Assíncronas**           | Teorema CAP: Escolha entre consistência e disponibilidade.         | Accepted                                                 |
| **[ADR-YGGDRASIL-11]** | **Stand-in Processing (SiP) com Buffer em Disco e StatefulSet para Resiliência**  | Requisito de disponibilidade 99.999% mesmo sem DB.                 | Accepted                                                 |
| **[ADR-YGGDRASIL-12]** | **Modelagem de Tabela de Journal com Chave Composta para Localidade de Dados**    | Otimização de queries por Tenant.                                  | Accepted                                                 |
| **[ADR-YGGDRASIL-13]** | **Contratos gRPC Internos (EventStore e ContextLoader) entre Huginn e Sidecar**   | Desacoplamento entre App e DB.                                     | Accepted                                                 |
| **[ADR-YGGDRASIL-14]** | **Adoção de Rust para Core Node**                                                 | Necessidade de segurança de memória e performance sem GC.          | Utilizar Rust para o nó de consenso.                     |
| **[ADR-YGGDRASIL-15]** | **Uso de RocksDB como Storage Engine**                                            | Necessidade de storage embutido de alta performance para o Ledger. | Utilizar RocksDB via JNI/FFI no Core Node.               |
| **[ADR-YGGDRASIL-16]** | **libp2p para Networking**                                                        | Requisito de stack P2P modular e agnóstica de transporte.          | Utilizar libp2p para gossip e discovery.                 |
| **[ADR-YGGDRASIL-17]** | **Consenso Proof-of-Stake (PoS)**                                                 | Necessidade de finalidade rápida e eficiência energética.          | Adotar PoS com finalidade determinística (ex: HotStuff). |
| **[ADR-YGGDRASIL-18]** | **Regra de Fork Choice LMD-GHOST**                                                | Resolução de bifurcações em rede assíncrona.                       | Adotar LMD-GHOST para escolher a cadeia canônica.        |

---

## Apêndice B: Metadados do Documento

| Campo             | Valor                                                                          |
| :---------------- | :----------------------------------------------------------------------------- |
| **ID**            | `yggdrasil-data-mesh`                                                          |
| **Title**         | `Yggdrasil`                                                                    |
| **Type**          | `Data-Platform-Spec`                                                           |
| **Version**       | `2.2.0 (Audit-Remediation)`                                                    |
| **Compatibility** | `["huginn-v2.2", "muninn-v2.2", "vanir-v2.1"]`                                 |
| **Tech Stack**    | `Rust 1.75+`, `libp2p v0.53+`, `Go Sidecar`, `YugabyteDB Operator`, `Local PV` |
| **Domain**        | `Global-Data-Plane`                                                            |
| **Owners**        | `["Bifrost Data Team"]`                                                        |
| **Status**        | `Draft`                                                                        |
