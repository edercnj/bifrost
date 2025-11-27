---
id: yggdrasil-data-mesh
title: Yggdrasil
type: Data-Platform-Spec
version: 2.1.0 (Sidecar-Based)
compatibility: ["huginn-v2.1", "muninn-v2.1"]
tech_stack: ["Kubernetes", "Go Sidecar", "YugabyteDB Operator", "Local PV"]
domain: Global-Data-Plane
owners: ["Bifrost Data Team"]
status: Draft
---

## Histórico de Versões

| Versão | Data       | Autor            | Descrição                                                                                                                     |
| ------ | ---------- | ---------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| 2.1.0  | 2025-11-27 | Senior Architect | Refatoração para Golden Template. Adição de ADRs 01-13. Inclusão de analogia mitológica. Reorganização de diagramas e seções. |

# 🌳 Yggdrasil

**Tipo:** Documento de Infraestrutura de Dados
**Versão:** 2.1.0 (Sidecar-Based)
**Conceito:** "Centralized Control, Decentralized Access"
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                    | Definição                                                                                                                             |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------- |
| **Data Mesh**            | Plataforma de dados distribuída controlada centralmente e acessada localmente.                                                        |
| **Sidecar Data Plane**   | Proxy local (Go) que executa cache, roteamento, TLS, SiP e pooling.                                                                   |
| **Shard**                | Banco físico/cluster que armazena subconjunto de tenants/merchants.                                                                   |
| **Tablet Leader**        | O nó físico do YugabyteDB responsável pelas escritas de um determinado dado.                                                          |
| **CDC**                  | _Change Data Capture_. Replicação assíncrona entre shards/regions.                                                                    |
| **SiP Buffer**           | Buffer em disco (PVC) usado no modo _Stand‑in Processing_ (Offline).                                                                  |
| **Master Data**          | Dados de configuração (Merchant, Terminal, Chaves) com baixa frequência de alteração. Devem existir em todos os Stamps.               |
| **Hot Data**             | Dados transacionais (Journal, Eventos) com alta frequência. Residem apenas no Stamp "Dono" (Home Stamp).                              |
| **xCluster Rep**         | _Cross-Cluster Replication_. Mecanismo do YugabyteDB para replicar tabelas específicas entre clusters diferentes de forma assíncrona. |
| **Infrastructure Stamp** | Unidade física isolada onde reside um cluster YugabyteDB dedicado.                                                                    |
| **Stamp**                | Unidade de dados virtual que abrange um ou mais Infrastructure Stamps.                                                                |

---

## 1. Sumário Executivo

O **Yggdrasil** não é um banco de dados monolítico, mas uma malha de dados (_Data Mesh_). Ele abstrai a complexidade física de armazenamento (Postgres, YugabyteDB, Redis) através de uma camada de virtualização baseada em **Sidecars**.

> **Nota Mitológica:** Na mitologia nórdica, Yggdrasil é a Árvore da Vida, o eixo que conecta e sustenta os nove mundos. Analogamente, este componente é a espinha dorsal de dados que conecta todas as regiões e stamps do Bifrost, servindo como o substrato vital onde a informação flui e persiste, independentemente de onde o processamento (Huginn) ocorra.

Usamos o conceito de **"Data Plane as a Sidecar"**. A aplicação de negócio (Huginn) nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local via `localhost`, que gerencia pool de conexões, roteamento inteligente, cache e criptografia, garantindo que a aplicação seja puramente _stateless_.

---

## 2. Stack Tecnológico

| Componente         | Tecnologia                      | Função                                                                   |
| :----------------- | :------------------------------ | :----------------------------------------------------------------------- |
| **Sidecar Proxy**  | **Go (Golang) 1.21**            | Proxy de alta performance, baixo overhead de memória.                    |
| **Topology Store** | **YugabyteDB Global Stretched** | Metadados globais com replicação síncrona multi-região (RF>1).           |
| **Distributed DB** | **YugabyteDB**                  | Armazenamento físico distribuído, shardeado e compatível com PostgreSQL. |
| **Orchestration**  | **K8s Operator**                | Gestão automatizada de clusters de banco e _Self-Healing_.               |
| **Storage**        | **Local NVMe SSD**              | Persistência de alta performance com Local Persistent Volumes.           |

---

## 3. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a filosofia de design e a organização estrutural dos componentes, focando na abstração e segurança do acesso aos dados.

### 3.1 Drivers Arquiteturais

A arquitetura do Yggdrasil é guiada por decisões que priorizam a transparência de localização e a resiliência:

1.  **Abstração de Topologia (Location Transparency):** A aplicação desconhece IPs, Shards ou Senhas de banco. O Sidecar recebe atualizações de topologia (_Push_) do Control Plane e roteia dinamicamente.
2.  **Read-Your-Own-Writes (Cache Consistency):** O Sidecar atua como um "Projector" em tempo real. Ao receber um novo evento, ele o aplica ao estado atual na memória (L1 Cache), permitindo leitura imediata sem _round-trip_ ao disco.
3.  **Segurança Zero-Trust (mTLS):** Credenciais de banco nunca são expostas à App. O Sidecar utiliza certificados de curta duração (SPIFFE/SPIRE) e valida o token da aplicação local.
4.  **Smart Routing (Tablet-Awareness):** O Sidecar envia a query diretamente para o nó que detém o dado (Tablet Leader), evitando saltos internos (hops) no cluster do banco.
5.  **Connection Pooling Inteligente:** O Sidecar mantém um pool pequeno e fixo de conexões "quentes" com o YugabyteDB, multiplexando milhares de requisições do Huginn.

### 3.2 Topologia de Infraestrutura Física

O Yggdrasil é implantado seguindo o modelo de **Infrastructure Stamps**. Cada Cluster Kubernetes possui seu próprio cluster YugabyteDB dedicado. Isso isola falhas de dados: a corrupção de armazenamento em um Stamp não afeta vizinhos na mesma região.

#### Diagrama Físico do Cluster

```mermaid
graph TB
    subgraph K8s_Cluster ["Kubernetes Cluster - Region: sa-east-1"]
        style K8s_Cluster fill:#fcfcfc,stroke:#666,color:#000

        %% Camada de Gestão
        subgraph Management_Layer ["Namespace: yugabyte-operator"]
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

### 3.3 Estratégia de Dados Multi-Stamp (Sindri-Aware)

Com a introdução de múltiplos _Infrastructure Stamps_ por região, o Yggdrasil implementa uma estratégia de dados híbrida para garantir que o failover seja possível sem "Cold Start".

#### Diagrama de Replicação Multi-Stamp

```mermaid
graph TB
    subgraph Control_Plane ["🌍 Control Plane"]
        Admin["👤 Backoffice / API"]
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
    Admin -- "1. Update Config" --> YB_A

    %% 2. Replicação xCluster (Só Config)
    M_Data_A -. "2. xCluster Rep Async" .-> M_Data_B

    %% 3. Journal é Isolado
    J_Data_A x-.-x J_Data_B

    %% NOTA EXPLICATIVA
    Note["O Journal não se mistura.<br/>Mas a Configuração é espelhada.<br/>Se Stamp A cair, Stamp B conhece o Merchant."]
    style Note fill:#ff9,stroke:#333
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Fluxo de Dados Global vs Local

A tabela `sys_topology` reside no Cluster Global (Stretched). Configuramos streams de replicação xCluster (Async) que 'descem' os dados do Global para cada Cluster Local. Isso garante que o Sidecar tenha leitura local (<1ms), enquanto o Control Plane tem consistência global.

```mermaid
graph TD
    %% --- GLOBAL CONTROL PLANE (Source of Truth) ---
    %% Consistência Forte (CP): Escritas dependem de quórum global (3 Regiões)
    subgraph Global_Layer ["🌍 Global Stretched Cluster (CP - Forte/Seguro)"]
        style Global_Layer fill:#e8f5e9,stroke:#4caf50, color:#000

        %% Raft Group - Mínimo 3 nós para Quorum
        Leader_US[("🐘 YB Global Leader<br/>(US-East)")]
        Follower_EU[("🐘 YB Global Follower<br/>(EU-West)")]
        Follower_BR[("🐘 YB Global Follower<br/>(SA-East)")]

        %% Links de Consenso Síncrono
        Leader_US <-->|"Raft Sync Consensus"| Follower_EU
        Leader_US <-->|"Raft Sync Consensus"| Follower_BR
        Follower_EU -.- Follower_BR

        %% Atores do Control Plane
        Sindri["🔥 Sindri (Provisioner)"] -- "Write Metadata Slow" --> Leader_US
        Heimdall["🦅 Heimdall Pub"] -- "Read Topology" --> Follower_EU
    end

    %% --- REPLICATION LAYER (The Bridge) ---
    %% O dado desce do Global para o Local via CDC (Assíncrono)
    %% Isso desacopla a latência de escrita global da leitura local
    Follower_BR == "CDC / xCluster Async Broadcast" ==> Local_YB_BR

    %% --- LOCAL DATA PLANE (Fast Access) ---
    %% Disponibilidade (AP): Leitura local garantida mesmo se Global cair
    subgraph Local_Stamp_BR ["🏗️ Local Stamp: SA-East (AP - Rápido)"]
        style Local_Stamp_BR fill:#fff3e0,stroke:#ff9800,color:#000

        Local_YB_BR[("🐘 YugabyteDB Local<br/>(Read-Only Copy of Meta)")]

        subgraph Pod_Compute ["📦 Application Pod"]
            direction TB
            Huginn["🐦 Huginn"]
            Sidecar["🧭 Sidecar"]

            Huginn -- "gRPC Local" --> Sidecar
        end

        %% O Caminho Crítico: Leitura em <1ms
        Sidecar -- "SELECT * FROM topology<br/>Latency < 1ms" <--> Local_YB_BR
    end

    %% Annotations para clareza
    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000
    Note_W["WRITE PATH (Control Plane):<br/>Síncrono & Global.<br/>Garante que não haja <br/>Split-Brain na definição <br/>da topologia."]:::note

    Note_R["READ PATH (Data Plane):<br/>Assíncrono & Local.<br/>Sidecar nunca acessa WAN<br/> para rotear uma transação."]:::note

    Sindri -.- Note_W
    Sidecar -.- Note_R
```

### 4.2 Fluxo de "Data Sharding" (Onboarding)

Como a inteligência de alocação (Control Plane) define onde os dados vão morar fisicamente.

```mermaid
sequenceDiagram
    autonumber
    participant Admin as 👤 Backoffice
    participant Controller as 🎮 Yggdrasil Controller
    participant Sidecar as 🧭 Sidecar (Stamp A)
    participant Yugabyte as 🐘 YugabyteDB (Stamp A)

    Admin->>Controller: Criar Merchant (Region=BR)

    Controller->>Controller: Aloca Shard "br-south-1"

    Note over Controller, Sidecar: Replicação de Metadados (xCluster/Broadcast)
    %% Controller grava na tabela de topologia, que será replicada
    Controller->>Yugabyte: INSERT INTO sys_topology (M-999 -> Stamp A)

    Note over Sidecar: Sidecar agora vê o novo Merchant localmente

    Admin->>Sidecar: CreateMerchant(M-999)
    Sidecar->>Yugabyte: INSERT INTO br-south-1 (Business Data)...
```

---

## 5. Resiliência e Continuidade

### 5.1 Stand-in Processing (SiP)

O SiP é o mecanismo de sobrevivência gerenciado pelo Sidecar para garantir disponibilidade (AP) em falha total do banco.

#### Máquina de Estados Normativa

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

### 6.2 Schema Físico (Event Sourcing)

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

---

## 8. Especificações de Interfaces (Contratos)

O contrato define como o Huginn publica fatos e reconstrói estados via Sidecar.

### X.1 API Interna: Sidecar ↔ Shards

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
  int32  expected_version = 4; // Controle de Concorrência Otimista (0 para novo)
  bytes  payload_json = 5;    // O dado do negócio (Request + Response)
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

---

## 9. Dependências Explícitas

| Componente    | Dependência        | Criticidade | Impacto da Falha              | Mitigação                              |
| :------------ | :----------------- | :---------- | :---------------------------- | :------------------------------------- |
| **Yggdrasil** | **YugabyteDB**     | **Crítica** | Perda de consistência global. | **SiP Mode:** Buffer em disco local.   |
| **Yggdrasil** | **Network L3**     | **Crítica** | Isolamento do Sidecar.        | **SiP Mode:** Operação offline.        |
| **Yggdrasil** | **Local PV (SSD)** | **Alta**    | Falha no buffer SiP.          | **Crash:** Pod reinicia em outro Node. |

---

## 10. Registros de Decisão Arquitetural (ADRs)

| ID           | Título                                                                            | Status   |
| :----------- | :-------------------------------------------------------------------------------- | :------- |
| **[ADR-01]** | **Yggdrasil como Data Mesh Global baseado em Sidecar Data Plane**                 | Accepted |
| **[ADR-02]** | **Adoção de YugabyteDB como Banco Distribuído e Topology Store Global**           | Accepted |
| **[ADR-03]** | **Location Transparency através de Topologia gerenciada e Sidecar-Aware**         | Accepted |
| **[ADR-04]** | **Read-Your-Own-Writes via Sidecar Projector e L1 Cache em Memória**              | Accepted |
| **[ADR-05]** | **Segurança Zero-Trust no Data Plane com mTLS e Autenticação de Pod**             | Accepted |
| **[ADR-06]** | **Smart Routing com Consciência de Tablet Leaders no YugabyteDB**                 | Accepted |
| **[ADR-07]** | **Connection Pooling Inteligente no Sidecar para Proteger o Banco**               | Accepted |
| **[ADR-08]** | **Banco em Kubernetes com YugabyteDB Operator e Local Persistent Volumes (NVMe)** | Accepted |
| **[ADR-09]** | **Estratégia Multi-Stamp com Classificação de Dados e xCluster Replication**      | Accepted |
| **[ADR-10]** | **Modelo CP/AP com Topologia Global Forte e Cópias Locais Assíncronas**           | Accepted |
| **[ADR-11]** | **Stand-in Processing (SiP) com Buffer em Disco e StatefulSet para Resiliência**  | Accepted |
| **[ADR-12]** | **Modelagem de Tabela de Journal com Chave Composta para Localidade de Dados**    | Accepted |
| **[ADR-13]** | **Contratos gRPC Internos (EventStore e ContextLoader) entre Huginn e Sidecar**   | Accepted |

---

## Apêndice: Recomendações de Remoção

_Nenhuma seção foi removida. Todo o conteúdo original foi integrado à nova estrutura._
