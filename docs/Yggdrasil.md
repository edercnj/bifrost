---
id: yggdrasil-data-mesh
title: Yggdrasil
type: Data-Platform-Spec
version: 2.1.0
compatibility: [ "huginn-v2.1", "muninn-v2.1" ]
tech_stack: [ "Kubernetes", "Go Sidecar", "Go Control Plane", "FoundationDB", "CDC", "Memcached (L2 optional)", "YugabyteDB"]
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
| **Data Mesh**                   | Plataforma de dados distribuída controlada centralmente e acessada localmente.  |
| **Sidecar Data Plane**          | Proxy local (Go) que executa cache, roteamento, TLS, SiP e pooling.           |
| **Shard**                       | Banco físico/cluster que armazena subconjunto de tenants/merchants.             |
| **Tablet Leader / Home Region** | Primário responsável por escritas do shard.                                     |
| **CDC**                         | Change Data Capture para replicação assíncrona entre shards/regions.            |
| **SiP Buffer**                  | Buffer em PV usado no modo Stand‑in Processing.                                 |

---

## 1. Sumário Executivo

O **Yggdrasil** não é um banco de dados monolítico, mas uma malha de dados (_Data Mesh_). Ele abstrai a complexidade física de armazenamento (Postgres, YugabyteDB, Redis) através de uma camada de virtualização baseada em **Sidecars**.

Usamos o conceito de **"Data Plane as a Sidecar"**. A aplicação de negócio nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local, que gerencia pool de conexões, roteamento inteligente, cache e criptografia.

---

## 2. Stack Tecnológico

| Componente         | Tecnologia             | Função                                                                        |
| :----------------- | :--------------------- | :---------------------------------------------------------------------------- |
| **Sidecar Proxy**  | Go (Golang) 1.21       | Proxy de alta performance, baixo overhead de memória.                         |
| **Topology Store** | FoundationDB           | Banco Chave-Valor ultra-rápido para guardar o mapa de "Onde estão os dados?". |
| **Distributed DB** | YugabyteDB             | Armazenamento físico distribuído, shardeado e geo-distribuído.                |
| **Cache L2**       | Redis Cluster          | Cache compartilhado entre Pods da mesma zona (AZ).                            |

---

## 3. Princípios Arquiteturais

### 3.1 Abstração de Topologia

**Decisão:** A aplicação desconhece IPs, Shards ou Senhas de banco.

- **Como funciona:** O Sidecar recebe atualizações de topologia (_Push_) do Control Plane. Ele sabe que o Tenant `T-001` está no `Shard-15` (AWS). Se o `Shard-15` migrar para Azure, o Control Plane avisa o Sidecar, e o roteamento muda instantaneamente sem restart da aplicação.

### 3.2 Read-Your-Own-Writes (Cache Consistency)

**Decisão:** O Sidecar atua como um "Projector" em tempo real.

- **Como funciona:** Ao receber um novo evento (PublishEvent), o Sidecar não apenas o grava no banco, mas também o aplica ao estado atual da transação residente na memória (L1 Cache).

- **Resultado:** Se o SDK pedir o status da transação 1ms depois, o Sidecar retorna o estado calculado (Soma dos Eventos) direto da RAM, sem precisar ler o Journal no disco novamente.

### 3.3 Segurança Zero-Trust

### 3.4 Smart Routing por Tablet Leader (Locality-Aware)

**Decisão:** O Sidecar resolve a locality consultando metadados do YugabyteDB para identificar o **Tablet Leader** do Merchant/Tenant e preferir esse nó para o caminho síncrono.

- **Como funciona:** o Control Plane mantém no FoundationDB o mapeamento `tenant/merchant -> shard/region`. Dentro do shard Yugabyte, o Sidecar usa as visões `yb_servers()` e metadados de tablets para detectar o líder Raft vigente.
- **Fallback:** em caso de troca de líder, o driver/Sidecar re-resolve a rota sem impacto para o Huginn.

**Decisão:** Credenciais de banco nunca são expostas à App.

- **Implementação:** O Sidecar usa certificados mTLS de curta duração (SPIFFE/SPIRE) para se autenticar no banco de dados. A aplicação fala com o Sidecar via Loopback sem criptografia pesada, simplificando o desenvolvimento.

### 3.5 Pooling de Conexões

- Schema do Banco (Nova Seção): Definir a tabela payment_journal (como discutido anteriormente) usando chaves compostas ((tenant_id, payment_id), sequence_id) para garantir que eventos da mesma transação fiquem no mesmo Shard do Yugabyte (Data Locality).

---

## 4. Implantação Física (Database on Kubernetes)

O Yggdrasil adota uma arquitetura **Cloud-Native Database**. O YugabyteDB não roda em VMs isoladas (EC2/Droplets), mas sim como containers orquestrados dentro do Kubernetes.

### 4.1 O Padrão Operator (DBA as Code)

Não gerenciamos Pods de banco manualmente. Utilizamos o **YugabyteDB Operator** oficial.

| Componente | Responsabilidade |
| :--- | :--- |
| **CRD (Custom Resource Definition)** | Estende a API do K8s. Permite declarar `kind: YBCluster` no manifesto. |
| **Operator Controller** | O "Robô" que vigia o estado. Se um nó cair, ele provisiona outro. Ele gerencia Upgrades (Rolling Updates) sem downtime e rebalanceamento de dados. |
| **StatefulSet** | O recurso nativo do K8s que garante identidade de rede estável (`yb-tserver-0`, `yb-tserver-1`) e persistência de dados através de reboots. |

### 4.2 Armazenamento de Alta Performance (Local PV)

Rodar banco no K8s exige cuidado com I/O. Não utilizamos discos de rede padrão (ex: EBS gp2, Azure Disk Standard) devido à latência variável.

**Estratégia de Storage:**

1. **Local NVMe SSD:** Os nós do Kubernetes (Node Pools) dedicados ao Yggdrasil devem possuir discos SSD fisicamente acoplados à máquina (Instance Store / Ephemeral Storage).
2. **Local Persistent Volumes:** O Kubernetes "pina" o Pod do banco ao nó que possui o disco físico.
   - _Vantagem:_ Performance de "Bare Metal" (milhões de IOPS).
   - _Trade-off:_ Se o nó físico morrer permanentemente, o dado daquele nó é reconstruído em outro nó via replicação do Yugabyte (Raft), não via montagem de disco.

### 4.3 Diagrama Físico do Cluster (K8s View)

Este diagrama ilustra como o **Operador**, os **Nós de Dados** e os **Discos Locais** interagem dentro do cluster regional.

```mermaid
graph TB
    subgraph K8s_Cluster ["Kubernetes Cluster - Region: sa-east-1"]
        style K8s_Cluster fill:#fcfcfc,stroke:#666,color:#000

        %% Camada de Gestão (Control Plane do DB)
        subgraph Management_Layer ["Namespace: yugabyte-operator"]
            style Management_Layer fill:#e0f7fa,stroke:#006064,color:#000
            Operator["🤖 Yugabyte Operator<br/>(Controller Loop)"]
        end

        %% Camada de Dados (Onde os dados vivem)
        subgraph Data_Layer ["Namespace: yugabyte-db"]
            style Data_Layer fill:#e8eaf6,stroke:#1a237e,color:#000
            
            %% Nó 1
            subgraph K8s_Node_1 ["Node Físico A (NVMe)"]
                style K8s_Node_1 fill:#fff,stroke:#333,color:#000
                TServer_0["🐘 Pod: yb-tserver-0"]
                SSD_1[("💾 Local PV<br/>NVMe SSD")]
                TServer_0 <--> SSD_1
            end

            %% Nó 2
            subgraph K8s_Node_2 ["Node Físico B (NVMe)"]
                style K8s_Node_2 fill:#fff,stroke:#333,color:#000
                TServer_1["🐘 Pod: yb-tserver-1"]
                SSD_2[("💾 Local PV<br/>NVMe SSD")]
                TServer_1 <--> SSD_2
            end

            %% Nó 3
            subgraph K8s_Node_3 ["Node Físico C (NVMe)"]
                style K8s_Node_3 fill:#fff,stroke:#333,color:#000
                TServer_2["🐘 Pod: yb-tserver-2"]
                SSD_3[("💾 Local PV<br/>NVMe SSD")]
                TServer_2 <--> SSD_3
            end
        end

        %% Camada de Aplicação (Consumidor)
        subgraph App_Layer ["Namespace: ubc-01"]
            Sidecar["🧭 Yggdrasil Sidecar"]
        end
    end

    %% Relacionamentos
    Operator -.->|1. Watch & Heal| TServer_0
    Operator -.->|1. Watch & Heal| TServer_1
    Operator -.->|1. Watch & Heal| TServer_2

    Sidecar ==>|"2. SQL / mTLS (ClusterIP)"| TServer_0
    
    %% Replicação Interna
    TServer_0 -.->|"3. Raft Consensus"| TServer_1
    TServer_1 -.->|"3. Raft Consensus"| TServer_2
```

## 5. Stand-in Processing (SiP) - Detalhe Técnico

O SiP é o mecanismo de sobrevivência gerenciado pelo Yggdrasil Sidecar para garantir disponibilidade mesmo em falha total do banco.

O buffer do SiP agora armazena uma fila de eventos sequenciais.

A reconciliação (Drain) é apenas um Replay desses eventos no banco principal. Isso simplifica muito o SiP, pois não há risco de sobrescrever um estado mais novo com um velho (conflito de update).

### 5.1 Máquina de Estados do SiP

State: HEALTHY: Conexão com BD ativa. Requests passam direto. Buffer vazio.

Event: NETWORK_ERROR (x3): Circuit Breaker abre.

State: DEGRADED (Offline):

Leituras: Servidas apenas do Cache (RAM/Redis). Se não estiver no Cache -> Erro.

Escritas: Serializadas no SiP Buffer (Disco/PVC). Retorno 202 Accepted.

Event: PROBE_SUCCESS: Conexão com BD restabelecida.

State: DRAINING:

Novos requests passam direto para o BD.

Background Worker lê do Disco e insere no BD (Reconciliação).

Event: BUFFER_EMPTY: Retorna ao estado HEALTHY.

### 5.2 Fluxo de Reconciliação SiP (Drain) - State Machine

Detalhe técnico para o time de SRE/Engenharia entender o comportamento exato do Sidecar durante falhas e recuperação.

```mermaid
stateDiagram-v2
    direction LR

    state "HEALTHY (Normal)" as HEALTHY {
        [*] --> SyncMode
        SyncMode: Read/Write Direto no Yugabyte
        SyncMode --> CheckErrors : Monitoramento
    }

    state "DEGRADED (Buffering)" as DEGRADED {
        StoreOnDisk: Grava no PVC (SSD)
        Reply202: Retorna HTTP 202 "Accepted"
        BgProbe: Ping Yugabyte (Health Check)
        
        StoreOnDisk --> Reply202
        Reply202 --> BgProbe
    }

    state "DRAINING (Reconciling)" as DRAINING {
        ForkTraffic: Novos Requests -> Yugabyte
        DrainWorker: Lê do Disco -> Yugabyte
        
        ForkTraffic --> DrainWorker
    }

    %% Transições
    HEALTHY --> DEGRADED : Errors > Threshold (Circuit Breaker OPEN)
    DEGRADED --> DRAINING : Probe Success (DB Recovered)
    DRAINING --> HEALTHY : Buffer Size == 0 (Queue Empty)
    
    note right of DEGRADED
        Perda de "Read-Your-Own-Writes".
        Apenas Vendas (Commands) funcionam.
        Consultas (Queries) falham ou usam Cache.
    end note
```

### 5.2 Garantias e Requisitos de Implantação (StatefulSet)

Para que o mecanismo de SiP funcione, a implementação física no Kubernetes deve obedecer estritamente aos requisitos abaixo.

- **Mandatório: Uso de StatefulSets**
    A camada de computação (Huginn + Sidecar) **deve** ser implantada como um **StatefulSet** (e não um Deployment comum).
  - **Identidade Persistente:** O StatefulSet garante que, se o Pod `huginn-0` morrer (crash) ou for reiniciado para uma atualização de versão (rollout), o novo Pod herdará a mesma identidade de rede e storage.
  - **Reconexão ao Volume (Sticky Storage):** O Kubernetes garante que a nova instância reconecte automaticamente ao **mesmo Persistent Volume Claim (PVC)** da instância anterior. Isso é crítico para garantir que os dados "bufferizados" pela versão antiga (ou falhada) estejam disponíveis para serem drenados pela nova versão.

- **Durabilidade**
    O uso de Persistent Volumes (PV) desacopla o ciclo de vida do dado do ciclo de vida do processo. Mesmo em caso de falha total do container, os eventos gravados no disco permanecem seguros até que o processo de recuperação (Draining) entre em ação.

- **Ordem (FIFO)**
    O buffer é processado estritamente em ordem FIFO (First-In, First-Out) por Tenant para manter a integridade temporal e sequencial das transações financeiras.

### 5.3 Schema Físico (YugabyteDB)

Para suportar alta ingestão e leituras rápidas por transação, utilizamos uma chave primária composta que garante **Data Locality** (todos os eventos de uma venda ficam no mesmo Tablet/Shard).

```sql
CREATE TABLE payment_journal (
    tenant_id           UUID NOT NULL,
    payment_id          UUID NOT NULL, -- Stream ID
    sequence_id         INT NOT NULL,  -- Ordenação Cronológica
    event_type          VARCHAR(50) NOT NULL,
    
    -- Payload JSONB permite evolução do schema sem ALTER TABLE
    payload             JSONB NOT NULL,
    metadata            JSONB,
    
    created_at          TIMESTAMPTZ DEFAULT NOW(),

    -- PRIMARY KEY COMPOSTA (Clusterização):
    -- (tenant_id, payment_id) -> HASH (Partition Key): Distribui carga entre nós.
    -- sequence_id -> ASC (Clustering Key): Ordena eventos no disco para leitura rápida.
    PRIMARY KEY ((tenant_id, payment_id) HASH, sequence_id ASC)
);

-- Índice para buscas rápidas por idempotência (evitar duplicidade)
CREATE INDEX idx_journal_idempotency 
ON payment_journal ((metadata->>'idempotency_key')) 
WHERE sequence_id = 1; -- Apenas no evento de criação
```

## X. Máquina de Estados SiP (Tabela Normativa)

| Estado Atual | Evento gatilho | Próximo Estado | Ação normativa do código |
|---|---|---|---|
| **HEALTHY** | `db_error_count > 3` ou `probe_fail` | **DEGRADED** | `write_to_disk=true`; retornar **HTTP 202** para Commands; Queries servem cache. |
| **DEGRADED** | `probe_success` | **DRAINING** | Iniciar worker de reconciliação; novas escritas vão direto ao DB; manter leitura com fallback. |
| **DRAINING** | `buffer_len == 0` | **HEALTHY** | Desligar worker; `write_to_disk=false`; logar **Recovery Complete**. |

> Esta tabela substitui qualquer interpretação narrativa sobre SiP.

---

## Y. Contratos Sidecar ↔ Shards (Event Sourcing Contract)

O contrato interno deixa de ser orientado a "Salvar Estado" e passa a ser orientado a "Publicar Fatos" e "Projetar Estados".

```protobuf
syntax = "proto3";
package yggdrasil.events.v1;

service EventStore {
  // Escrita: O Huginn publica um fato imutável.
  rpc PublishEvent (PublishEventRequest) returns (PublishEventResponse);
  
  // Leitura: O Huginn pede o estado atual (reconstruído/projetado).
  rpc GetProjection (GetProjectionRequest) returns (GetProjectionResponse);
}

message PublishEventRequest {
  string tenant_id = 1;
  string stream_id = 2;       // O ID da Transação (PaymentID)
  string event_type = 3;      // AUTHORIZED, CAPTURED, REVERSED
  int32  expected_version = 4; // Concorrência Otimista (0 para novo)
  bytes  payload_json = 5;    // O dado do negócio (Request + Response)
  map<string, string> metadata = 6; // TraceID, UserID, OriginIP
}

message PublishEventResponse {
  bool success = 1;
  int32 current_version = 2; // A nova versão após inserção
  string error_reason = 3;
}

message GetProjectionRequest {
  string tenant_id = 1;
  string stream_id = 2;
}

message GetProjectionResponse {
  string stream_id = 1;
  int32 last_version = 2;
  bytes state_snapshot_json = 3; // O objeto "Payment" consolidado
  bool is_archived = 4;
}
```

## Z. Dependências Explícitas

- Huginn depende do Sidecar local para acesso a dados.
- Sidecar depende de FoundationDB para resolver localização.
- CDC depende de tópicos/filas by-tenant.
- SiP depende de PV por Pod e enfileiramento FIFO por tenant.

## 6 Ciclo de Vida do Tenant

### 6.1 Fluxo de "Data Sharding" (Onboarding de Novo Tenant)

Este diagrama ilustra como a inteligência de alocação (onde os dados vão morar) é desacoplada da persistência física.

```mermaid
sequenceDiagram
    autonumber
    %% Adicione aspas nas descrições para evitar erros de parse com Emojis e Espaços
    participant Admin as "👤 Backoffice / API"
    participant Onboarding as "📦 Huginn Onboarding"
    participant Controller as "🎮 Yggdrasil Controller"
    participant FDB as "📚 FoundationDB (Map)"
    
    participant Sidecar as "🧭 Yggdrasil Sidecar"
    
    participant Yugabyte as "🐘 YugabyteDB (Cluster)"

    Note over Admin, Onboarding: Início do Cadastro
    Admin->>Onboarding: POST /merchants (Dados, Endereço: BR)
    
    %% Remova o espaço após a vírgula no Note over para compatibilidade máxima
    Note over Onboarding,Controller: Decisão de Placement
    Onboarding->>Controller: RequestAllocation(Region=BR, Tier=Standard)
    
    activate Controller
    Controller->>Controller: Algoritmo de Carga & Latência
    Note right of Controller: Seleciona "Region: sa-east-1"<br/>Define "Geo-Partition Key: br-south"
    
    Controller->>FDB: REGISTER Tenant {ID: "M-999", Home: "sa-east-1", Key: "br-south"}
    FDB-->>Controller: ACK (Committed)
    
    Controller-->>Onboarding: AllocationSuccess {ShardKey="br-south"}
    deactivate Controller

    Note over Onboarding,Yugabyte: Persistência Física via Sidecar
    
    Onboarding->>Sidecar: Command(CreateMerchant, Payload)
    
    Note right of Sidecar: Sidecar anexa mTLS e<br/>roteia para o Shard correto
    Sidecar->>Yugabyte: INSERT INTO Merchants ... VALUES (..., "br-south")
    
    Yugabyte-->>Sidecar: Success
    Sidecar-->>Onboarding: Success
    
    Onboarding-->>Admin: HTTP 201 Created (Ready)
```
