---
id: yggdrasil-data-mesh
title: Yggdrasil
type: Data-Platform-Spec
version: 2.1.0 (Sidecar-Based)
compatibility: [ "huginn-v2.1", "muninn-v2.1" ]
tech_stack: [ "Kubernetes", "Go Sidecar", "YugabyteDB Operator", "Local PV" ]
domain: Global-Data-Plane
owners: [ "Bifrost Data Team" ]
status: Draft
---

# 🌳 Yggdrasil

**Tipo:** Documento de Infraestrutura de Dados  
**Versão:** 2.1.0 (Sidecar-Based)  
**Conceito:** "Centralized Control, Decentralized Access"  
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Data Mesh** | Plataforma de dados distribuída controlada centralmente e acessada localmente. |
| **Sidecar Data Plane** | Proxy local (Go) que executa cache, roteamento, TLS, SiP e pooling. |
| **Shard** | Banco físico/cluster que armazena subconjunto de tenants/merchants. |
| **Tablet Leader** | O nó físico do YugabyteDB responsável pelas escritas de um determinado dado. |
| **CDC** | *Change Data Capture*. Replicação assíncrona entre shards/regions. |
| **SiP Buffer** | Buffer em disco (PVC) usado no modo *Stand‑in Processing* (Offline). |
| **Master Data** | Dados de configuração (Merchant, Terminal, Chaves) com baixa frequência de alteração. Devem existir em todos os Stamps. |
| **Hot Data** | Dados transacionais (Journal, Eventos) com alta frequência. Residem apenas no Stamp "Dono" (Home Stamp). |
| **xCluster Rep** | *Cross-Cluster Replication*. Mecanismo do YugabyteDB para replicar tabelas específicas entre clusters diferentes de forma assíncrona. |
| **Infrastructure Stamp** | Unidade física isolada onde reside um cluster YugabyteDB dedicado. |
| **Stamp** | Unidade de dados virtual que abrange um ou mais Infrastructure Stamps. |

---

## 1. Sumário Executivo

O **Yggdrasil** não é um banco de dados monolítico, mas uma malha de dados (*Data Mesh*). Ele abstrai a complexidade física de armazenamento (Postgres, YugabyteDB, Redis) através de uma camada de virtualização baseada em **Sidecars**.

Usamos o conceito de **"Data Plane as a Sidecar"**. A aplicação de negócio (Huginn) nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local via `localhost`, que gerencia pool de conexões, roteamento inteligente, cache e criptografia, garantindo que a aplicação seja puramente *stateless*.

---

## 2. Stack Tecnológico

| Componente | Tecnologia | Função |
| :--- | :--- | :--- |
| **Sidecar Proxy** | **Go (Golang) 1.21** | Proxy de alta performance, baixo overhead de memória. |
| **Topology Store** | **YugabyteDB Global Stretched** | Metadados globais com replicação síncrona multi-região (RF>1). |
| **Distributed DB** | **YugabyteDB** | Armazenamento físico distribuído, shardeado e compatível com PostgreSQL. |
| **Orchestration** | **K8s Operator** | Gestão automatizada de clusters de banco e *Self-Healing*. |

---

## 3. Princípios Arquiteturais

### 3.1 Abstração de Topologia (Location Transparency)

**Decisão:** A aplicação desconhece IPs, Shards ou Senhas de banco.

- **Como funciona:** O Sidecar recebe atualizações de topologia (*Push*) do Control Plane. Ele sabe que o Tenant `T-001` está no `Shard-15` (AWS). Se o `Shard-15` migrar para Azure, o Control Plane avisa o Sidecar, e o roteamento muda instantaneamente sem restart da aplicação.

### 3.2 Read-Your-Own-Writes (Cache Consistency)

**Decisão:** O Sidecar atua como um "Projector" em tempo real.

- **Como funciona:** Ao receber um novo evento (`PublishEvent`), o Sidecar não apenas o grava no banco, mas também o aplica ao estado atual da transação residente na memória (L1 Cache).
- **Resultado:** Se o SDK pedir o status da transação 1ms depois, o Sidecar retorna o estado calculado direto da RAM, sem precisar ler o Journal no disco novamente (eliminando latência de *round-trip*).

### 3.3 Segurança Zero-Trust (mTLS)

**Decisão:** Credenciais de banco nunca são expostas à App. A conexão física é criptografada e autenticada mutuamente.

- **Implementação:** O Sidecar utiliza certificados de curta duração (SPIFFE/SPIRE)
- **Benefício:** A comunicação localhost (App ↔ Sidecar) é autenticada via Pod Service Token (JWT de curta duração injetado pelo K8s). O Sidecar rejeita comandos gRPC locais que não possuam um token válido do mesmo ServiceAccount, mitigando ataques de injeção mesmo em caso de RCE (Remote Code Execution) no container da aplicação.

### 3.4 Smart Routing (Tablet-Awareness)

**Decisão:** O Sidecar envia a query diretamente para o nó que detém o dado.

- **Como funciona:** O driver interno do Yugabyte no Sidecar mantém um mapa dos **Tablet Leaders**. Ao fazer um `INSERT WHERE id=X`, ele envia o pacote TCP direto para o Node K8s que hospeda a chave `X`, evitando saltos internos (hops) no cluster do banco.

### 3.5 Connection Pooling Inteligente

**Decisão:** Multiplexação de conexões para proteger o banco.

- **Problema:** Em arquiteturas de microsserviços, milhares de Pods podem abrir conexões simultâneas, exaurindo o banco.
- **Solução:** O Sidecar mantém um pool pequeno e fixo de conexões "quentes" com o YugabyteDB. Milhares de requisições do Huginn são multiplexadas sobre essas poucas conexões físicas, reduzindo o overhead de *handshake* TCP/TLS.

---

## 4. Implantação Física (Database on Kubernetes)

> **Nota de Arquitetura (Sindri-Aware):** O Yggdrasil é implantado seguindo o modelo de **Infrastructure Stamps**. Cada Cluster Kubernetes possui seu próprio cluster YugabyteDB dedicado. Isso isola falhas de dados: a corrupção de armazenamento em um Stamp não afeta vizinhos na mesma região.

O Yggdrasil adota uma arquitetura **Cloud-Native Database**. O YugabyteDB não roda em VMs isoladas, mas sim como containers orquestrados dentro do Kubernetes.

### 4.1 O Padrão Operator (DBA as Code)

Utilizamos o **YugabyteDB Operator** oficial para gestão do ciclo de vida.

| Componente | Responsabilidade |
| :--- | :--- |
| **CRD** | Estende a API do K8s (`kind: YBCluster`). |
| **Operator Controller** | Vigia o estado. Se um nó cair, provisiona outro. Gerencia Rolling Updates sem downtime. |
| **StatefulSet** | Garante identidade de rede estável e persistência de dados através de reboots. |

### 4.2 Armazenamento de Alta Performance (Local PV)

Rodar banco no K8s exige cuidado com I/O. Não utilizamos discos de rede padrão (EBS/Managed Disk).

1. **Local NVMe SSD:** Nós do Kubernetes dedicados ao banco possuem SSDs físicos.
2. **Local Persistent Volumes:** O K8s "pina" o Pod do banco ao nó que possui o disco físico, garantindo IOPS de "Bare Metal".

### 4.3 Diagrama Físico do Cluster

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
        
        Operator -.->|Watch & Heal| TServer_0
        Operator -.->|Watch & Heal| TServer_1
    end
```

## 5. Estratégia de Dados Multi-Stamp (Sindri-Aware)

Com a introdução de múltiplos *Infrastructure Stamps* por região, o Yggdrasil implementa uma estratégia de dados híbrida para garantir que o failover seja possível sem "Cold Start".

### 5.1 Classificação de Dados (Tiered Storage)

| Tipo de Dado | Exemplo | Estratégia de Replicação | Comportamento em Failover |
| :--- | :--- | :--- | :--- |
| **Tier 0: Master Data** | Configs de Merchant, Chaves de Criptografia, Cadastro de Terminais. | **Bynchronous Geo-Distribution (Stretched Cluster):** Replicado para *todos* os Stamps da região. | **Transparente.** O Stamp B já possui a configuração localmente. |
| **Tier 1: Hot Data** | Payment Journal, Idempotency Keys recentes. | **Local (Pinned):** Mantido apenas no Stamp de origem (Home). | **Blind/Fresh:** Stamp B inicia um novo histórico. Não vê o passado do Stamp A. |
| **Tier 2: Global Meta** | Mapa de Topologia (Onde está o Merchant?). | **Global Stretched (Source of Truth)** -> xCluster Async Broadcast (Local Cache) | Leitura Local (AP) sempre disponível. Escrita (CP) depende de quórum global. |

### 5.2 Replicação Assíncrona (xCluster)

Utilizamos a feature nativa **xCluster Replication** do YugabyteDB para sincronizar o *Master Data*.

1. **Escrita:** O Backoffice (Control Plane) escreve a alteração do Merchant no **Stamp Primário** (ou em um Cluster de Admin dedicado).
2. **Propagação:** O YugabyteDB envia o stream de WAL (Write Ahead Log) para os clusters YugabyteDB dos outros Stamps (A, B, C).
3. **Latência:** A replicação é sub-segundo dentro da mesma região.
4. **Consistência:** Eventual. Como dados cadastrais mudam pouco, o risco de inconsistência é mínimo.

### 5.3 Diagrama de Replicação Multi-Stamp

O diagrama abaixo ilustra como o `Merchant Config` (Master Data) está presente em ambos os Stamps, permitindo que o `Muninn SDK` faça failover suave.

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
    Admin -->|1. Update Config| YB_A
    
    %% 2. Replicação xCluster (Só Config)
    M_Data_A -.->|2. xCluster Rep Async| M_Data_B
    
    %% 3. Journal é Isolado
    J_Data_A x-.-x J_Data_B
    
    %% NOTA EXPLICATIVA
    Note["O Journal não se mistura.<br/>Mas a Configuração é espelhada.<br/>Se Stamp A cair, Stamp B conhece o Merchant."] 
    style Note fill:#ff9,stroke:#333
```

### 5.4 Mitigação de "Cold Cache" (Cache Warming)

Quando o Sindri cria um novo Stamp (Stamp C):

1. Ele configura o xCluster Replication apontando dos Stamps existentes para o Stamp C.
2. O Stamp C começa a "sugar" o Master Data histórico.
3. O Sindri monitora o lag de replicação. Apenas quando a sincronia inicial dos dados cadastrais estiver concluída, o Sindri autoriza o Brokkr a iniciar a publicação das Células no Heimdall.

### 5.5 Fluxo de Dados

A tabela sys_topology reside no Cluster Global (Stretched). Configuramos streams de replicação xCluster (Async) que 'descem' os dados do Global para cada Cluster Local. Isso garante que o Sidecar tenha leitura local (<1ms), enquanto o Control Plane tem consistência global.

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
        Leader_US <-->|Raft Sync Consensus| Follower_EU
        Leader_US <-->|Raft Sync Consensus| Follower_BR
        Follower_EU -.- Follower_BR
        
        %% Atores do Control Plane
        Sindri["🔥 Sindri (Provisioner)"] -->|Write Metadata Slow| Leader_US
        Heimdall["🦅 Heimdall Pub"] -->|Read Topology| Follower_EU
    end

    %% --- REPLICATION LAYER (The Bridge) ---
    %% O dado desce do Global para o Local via CDC (Assíncrono)
    %% Isso desacopla a latência de escrita global da leitura local
    Follower_BR ==================>|CDC / xCluster Async Broadcast| Local_YB_BR

    %% --- LOCAL DATA PLANE (Fast Access) ---
    %% Disponibilidade (AP): Leitura local garantida mesmo se Global cair
    subgraph Local_Stamp_BR ["🏗️ Local Stamp: SA-East (AP - Rápido)"]
        style Local_Stamp_BR fill:#fff3e0,stroke:#ff9800,color:#000
        
        Local_YB_BR[("🐘 YugabyteDB Local<br/>(Read-Only Copy of Meta)")]
        
        subgraph Pod_Compute ["📦 Application Pod"]
            direction TB
            Huginn["🐦 Huginn"]
            Sidecar["🧭 Sidecar"]
            
            Huginn -->|gRPC Local| Sidecar
        end
        
        %% O Caminho Crítico: Leitura em <1ms
        Sidecar <-->|SELECT * FROM topology<br/>Latency < 1ms| Local_YB_BR
    end

    %% Annotations para clareza
    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000
    Note_W["WRITE PATH (Control Plane):<br/>Síncrono & Global.<br/>Garante que não haja <br/>Split-Brain na definição <br/>da topologia."]:::note

    Note_R["READ PATH (Data Plane):<br/>Assíncrono & Local.<br/>Sidecar nunca acessa WAN<br/> para rotear uma transação."]:::note
    
    Sindri -.- Note_W
    Sidecar -.- Note_R
```

## 6. Stand-in Processing (SiP) - Detalhe Técnico

O SiP é o mecanismo de sobrevivência gerenciado pelo Sidecar para garantir disponibilidade (AP) em falha total do banco.

### 6.1 Máquina de Estados Normativa

A tabela abaixo define o comportamento estrito do Sidecar.

|Estado Atual|Gatilho|Próximo Estado|Ação do Sidecar|
|---|---|---|---|
|HEALTHY|db_error_count > 3|DEGRADED|Abrir Circuit Breaker. Ativar escrita em disco (PVC).|
|DEGRADED|Requisição de Escrita|DEGRADED|Serializar no buffer local. Retornar 202 Accepted.|
|DEGRADED|Requisição de Leitura|DEGRADED|Servir do Cache L1/L2. Se miss -> Erro.|
|DEGRADED|probe_success|DRAINING|Fechar Circuit Breaker. Iniciar Worker de Drenagem.|
|DRAINING|buffer_len > 0|DRAINING|Ler lote do disco -> Inserir no Banco (Rate Limited).|
|DRAINING|buffer_len == 0|HEALTHY|Desligar Worker. Retornar operação normal.|

## 6.2 Garantias de Implantação (StatefulSet)

Para que o SiP funcione, a camada de computação (Huginn + Sidecar) deve ser um StatefulSet:

1. Identidade Persistente: Se o Pod reiniciar, ele volta com o mesmo nome (huginn-0).
2. Sticky Storage: O novo Pod remonta o mesmo PVC do anterior, permitindo que o buffer não drenado seja recuperado após um crash.

## 6.3 Schema Físico (Event Sourcing)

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

## 7. Visão Dinâmica: Gestão de Dados

### 7.1 Fluxo de "Data Sharding" (Onboarding)

Como a inteligência de alocação (Control Plane) define onde os dados vão morar fisicamente.

```mermaid
sequenceDiagram
    autonumber
    participant Admin as "👤 Backoffice"
    participant Controller as "🎮 Yggdrasil Controller"
    participant Sidecar as "🧭 Sidecar (Stamp A)"
    participant Yugabyte as "🐘 YugabyteDB (Stamp A)"

    Admin->>Controller: Criar Merchant (Region=BR)
    
    Controller->>Controller: Aloca Shard "br-south-1"
    
    Note over Controller, Sidecar: Replicação de Metadados (xCluster/Broadcast)
    %% Controller grava na tabela de topologia, que será replicada
    Controller->>Yugabyte: INSERT INTO sys_topology (M-999 -> Stamp A)
    
    Note over Sidecar: Sidecar agora vê o novo Merchant localmente
    
    Admin->>Sidecar: CreateMerchant(M-999)
    Sidecar->>Yugabyte: INSERT INTO br-south-1 (Business Data)...
```

## X. Contratos (API Interna: Sidecar ↔ Shards)

O contrato define como o Huginn publica fatos e reconstrói estados via Sidecar.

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

## Y. Dependências Explícitas

- Storage: YugabyteDB (Dados e Metadados).
- Network: Conectividade L3 entre Sidecar e Nós do Banco.
- Volume: PVC SSD obrigatório para SiP.
