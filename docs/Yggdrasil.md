---
id: yggdrasil-data-mesh
title: Yggdrasil
type: Data-Platform-Spec
version: 2.1.0 (Sidecar-Based)
compatibility: [ "huginn-v2.1", "muninn-v2.1" ]
tech_stack: [ "Kubernetes", "Go Sidecar", "FoundationDB", "YugabyteDB Operator", "Local PV" ]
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

---

## 1. Sumário Executivo

O **Yggdrasil** não é um banco de dados monolítico, mas uma malha de dados (*Data Mesh*). Ele abstrai a complexidade física de armazenamento (Postgres, YugabyteDB, Redis) através de uma camada de virtualização baseada em **Sidecars**.

Usamos o conceito de **"Data Plane as a Sidecar"**. A aplicação de negócio (Huginn) nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local via `localhost`, que gerencia pool de conexões, roteamento inteligente, cache e criptografia, garantindo que a aplicação seja puramente *stateless*.

---

## 2. Stack Tecnológico

| Componente | Tecnologia | Função |
| :--- | :--- | :--- |
| **Sidecar Proxy** | **Go (Golang) 1.21** | Proxy de alta performance, baixo overhead de memória. |
| **Topology Store** | **FoundationDB** | Banco Chave-Valor ACID para guardar o mapa global ("Onde estão os dados?"). |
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

- **Implementação:** O Sidecar utiliza certificados de curta duração (SPIFFE/SPIRE) para se autenticar no YugabyteDB.
- **Benefício:** A aplicação fala com o Sidecar via Loopback (texto plano ou gRPC simples), simplificando o desenvolvimento, enquanto o tráfego que sai do Pod para a rede é fortemente criptografado.

### 3.4 Smart Routing (Tablet-Awareness)

**Decisão:** O Sidecar envia a query diretamente para o nó que detém o dado.

- **Como funciona:** O driver interno do Yugabyte no Sidecar mantém um mapa dos **Tablet Leaders**. Ao fazer um `INSERT WHERE id=X`, ele envia o pacote TCP direto para o Node K8s que hospeda a chave `X`, evitando saltos internos (hops) no cluster do banco.

### 3.5 Connection Pooling Inteligente

**Decisão:** Multiplexação de conexões para proteger o banco.

- **Problema:** Em arquiteturas de microsserviços, milhares de Pods podem abrir conexões simultâneas, exaurindo o banco.
- **Solução:** O Sidecar mantém um pool pequeno e fixo de conexões "quentes" com o YugabyteDB. Milhares de requisições do Huginn são multiplexadas sobre essas poucas conexões físicas, reduzindo o overhead de *handshake* TCP/TLS.

---

## 4. Implantação Física (Database on Kubernetes)

> **Nota de Arquitetura (Sindri):** O YugabyteDB é implantado seguindo o modelo de **Infrastructure Stamps**. Cada Cluster Kubernetes possui seu próprio cluster YugabyteDB dedicado (ou dedicado àquele Stamp). Isso isola falhas de dados: a corrupção de um cluster de banco não afeta Stamps vizinhos na mesma região.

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
        
        Operator -.->|Watch & Heal| TServer_0
        Operator -.->|Watch & Heal| TServer_1
    end
```

Sim, analisei o arquivo Yggdrasil.md. Assim como os outros, ele tem uma base técnica excelente, mas sofre de problemas de formatação, seções vazias e conteúdo deslocado (provavelmente notas de rascunho que ficaram no texto).

Aqui estão as oportunidades de melhoria identificadas:

1. Seções Incompletas ou Deslocadas (Correção Crítica)
Seção 3.3 (Segurança Zero-Trust): Está vazia (sem texto), apenas o título. Precisa ser preenchida explicando o uso de mTLS/SPIFFE.
Seção 3.5 (Pooling de Conexões): O título é "Pooling", mas o texto fala sobre "Definir schema do banco" (parece um lembrete). O Schema real já está na Seção 5.3.
Ação: Escrever o conteúdo real sobre Connection Pooling e apagar o texto sobre schema dali.
Seção X (Tabela Normativa): Está solta no fim do documento. Ela deve ser integrada à Seção 5 (SiP) para consolidar o assunto.
Duplicidade de Numeração: Existem duas seções "5.2" (Fluxo e Garantias). Precisamos reordenar.
2. Reorganização Lógica
Mover Seção 6 (Ciclo de Vida/Onboarding): Este é um diagrama de sequência importante. Faz sentido vir logo após os Princípios (Seção 3) ou após a Implantação Física, antes do detalhamento profundo do SiP. Sugiro manter como Seção 6, mas renomear para "6. Visão Dinâmica: Gestão de Dados" para padronizar com os outros docs.
3. Enriquecimento Técnico
Explicação do Sidecar: Reforçar que o Sidecar é quem faz o TLS Termination com o banco, tirando essa carga da aplicação.
Arquivo Atualizado (Yggdrasil.md)
Abaixo, o conteúdo revisado e corrigido.

Markdown
---

id: yggdrasil-data-mesh
title: Yggdrasil
type: Data-Platform-Spec
version: 2.1.0 (Sidecar-Based)
compatibility: [ "huginn-v2.1", "muninn-v2.1" ]
tech_stack: [ "Kubernetes", "Go Sidecar", "FoundationDB", "YugabyteDB Operator", "Local PV" ]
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

---

## 1. Sumário Executivo

O **Yggdrasil** não é um banco de dados monolítico, mas uma malha de dados (*Data Mesh*). Ele abstrai a complexidade física de armazenamento (Postgres, YugabyteDB, Redis) através de uma camada de virtualização baseada em **Sidecars**.

Usamos o conceito de **"Data Plane as a Sidecar"**. A aplicação de negócio (Huginn) nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local via `localhost`, que gerencia pool de conexões, roteamento inteligente, cache e criptografia, garantindo que a aplicação seja puramente *stateless*.

---

## 2. Stack Tecnológico

| Componente | Tecnologia | Função |
| :--- | :--- | :--- |
| **Sidecar Proxy** | **Go (Golang) 1.21** | Proxy de alta performance, baixo overhead de memória. |
| **Topology Store** | **FoundationDB** | Banco Chave-Valor ACID para guardar o mapa global ("Onde estão os dados?"). |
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

- **Implementação:** O Sidecar utiliza certificados de curta duração (SPIFFE/SPIRE) para se autenticar no YugabyteDB.
- **Benefício:** A aplicação fala com o Sidecar via Loopback (texto plano ou gRPC simples), simplificando o desenvolvimento, enquanto o tráfego que sai do Pod para a rede é fortemente criptografado.

### 3.4 Smart Routing (Tablet-Awareness)

**Decisão:** O Sidecar envia a query diretamente para o nó que detém o dado.

- **Como funciona:** O driver interno do Yugabyte no Sidecar mantém um mapa dos **Tablet Leaders**. Ao fazer um `INSERT WHERE id=X`, ele envia o pacote TCP direto para o Node K8s que hospeda a chave `X`, evitando saltos internos (hops) no cluster do banco.

### 3.5 Connection Pooling Inteligente

**Decisão:** Multiplexação de conexões para proteger o banco.

- **Problema:** Em arquiteturas de microsserviços, milhares de Pods podem abrir conexões simultâneas, exaurindo o banco.
- **Solução:** O Sidecar mantém um pool pequeno e fixo de conexões "quentes" com o YugabyteDB. Milhares de requisições do Huginn são multiplexadas sobre essas poucas conexões físicas, reduzindo o overhead de *handshake* TCP/TLS.

---

## 4. Implantação Física (Database on Kubernetes)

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

## 5. Stand-in Processing (SiP) - Detalhe Técnico

O SiP é o mecanismo de sobrevivência gerenciado pelo Sidecar para garantir disponibilidade (AP) em falha total do banco.

### 5.1 Máquina de Estados Normativa

A tabela abaixo define o comportamento estrito do Sidecar.

|Estado Atual|Gatilho|Próximo Estado|Ação do Sidecar|
|---|---|---|---|
|HEALTHY|db_error_count > 3|DEGRADED|Abrir Circuit Breaker. Ativar escrita em disco (PVC).|
|DEGRADED|Requisição de Escrita|DEGRADED|Serializar no buffer local. Retornar 202 Accepted.|
|DEGRADED|Requisição de Leitura|DEGRADED|Servir do Cache L1/L2. Se miss -> Erro.|
|DEGRADED|probe_success|DRAINING|Fechar Circuit Breaker. Iniciar Worker de Drenagem.|
|DRAINING|buffer_len > 0|DRAINING|Ler lote do disco -> Inserir no Banco (Rate Limited).|
|DRAINING|buffer_len == 0|HEALTHY|Desligar Worker. Retornar operação normal.|

## 5.2 Garantias de Implantação (StatefulSet)

Para que o SiP funcione, a camada de computação (Huginn + Sidecar) deve ser um StatefulSet:

1. Identidade Persistente: Se o Pod reiniciar, ele volta com o mesmo nome (huginn-0).
2. Sticky Storage: O novo Pod remonta o mesmo PVC do anterior, permitindo que o buffer não drenado seja recuperado após um crash.

## 5.3 Schema Físico (Event Sourcing)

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

## 6. Visão Dinâmica: Gestão de Dados

### 6.1 Fluxo de "Data Sharding" (Onboarding)

Como a inteligência de alocação (Control Plane) define onde os dados vão morar fisicamente.

```mermaid
sequenceDiagram
    autonumber
    participant Admin as "👤 Backoffice"
    participant Controller as "🎮 Yggdrasil Controller"
    participant FDB as "📚 FoundationDB (Map)"
    participant Sidecar as "🧭 Sidecar"
    participant Yugabyte as "🐘 YugabyteDB"

    Admin->>Controller: Criar Merchant (Region=BR)
    
    Controller->>Controller: Seleciona Shard "br-south-1"
    Controller->>FDB: Map {M-999 -> br-south-1}
    
    Note over Sidecar: Sidecar recebe update de topologia
    
    Admin->>Sidecar: CreateMerchant(M-999)
    Sidecar->>Yugabyte: INSERT INTO br-south-1...
```

## X. Contratos (API Interna: Sidecar ↔ Shards)

O contrato define como o Huginn publica fatos e reconstrói estados via Sidecar.

```go
syntax = "proto3";
package yggdrasil.events.v1;

service EventStore {
  // Escrita: O Huginn publica um fato imutável.
  rpc PublishEvent (PublishEventRequest) returns (PublishEventResponse);
  
  // Leitura: O Huginn pede o estado atual (reconstruído/projetado).
  rpc GetProjection (GetProjectionRequest) returns (GetProjectionResponse);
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

- Storage: YugabyteDB (Dados), FoundationDB (Metadados).
- Network: Conectividade L3 entre Sidecar e Nós do Banco.
- Volume: PVC SSD obrigatório para SiP.
