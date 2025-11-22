---
id: yggdrasil-data-mesh
title: Yggdrasil Data Mesh (Storage Layer)
type: Data-Platform-Spec
version: 3.1.0
compatibility: [ "huginn-v3.2", "bifrost-sdk-v1.1" ]
tech_stack: [ "Kubernetes", "Rust Sidecar", "Go Control Plane", "FoundationDB", "CDC", "Memcached (L2 optional)", "YugabyteDB"]
domain: Global-Data-Plane
owners: [ "Bifrost Data Team" ]
status: Draft
---
# 🌳 Yggdrasil Data Mesh (Storage Layer)

**Tipo:** Documento de Infraestrutura de Dados  
**Versão:** 3.0 (Sidecar-Based)  
**Conceito:** "Centralized Control, Decentralized Access"  

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Data Mesh**                   | Plataforma de dados distribuída controlada centralmente e acessada localmente.  |
| **Sidecar Data Plane**          | Proxy local (Rust) que executa cache, roteamento, TLS, SiP e pooling.           |
| **Shard**                       | Banco físico/cluster que armazena subconjunto de tenants/merchants.             |
| **Tablet Leader / Home Region** | Primário responsável por escritas do shard.                                     |
| **CDC**                         | Change Data Capture para replicação assíncrona entre shards/regions.            |
| **SiP Buffer**                  | Buffer em PV usado no modo Stand‑in Processing.                                 |

---

## 1. Sumário Executivo

O **Yggdrasil** não é um banco de dados monolítico, mas uma malha de dados (_Data Mesh_). Ele abstrai a complexidade física de armazenamento (Postgres, YugabyteDB, Redis) através de uma camada de virtualização baseada em **Sidecars**.

A V3 introduz o conceito de **"Data Plane as a Sidecar"**. A aplicação de negócio nunca abre uma conexão TCP direta com o banco de dados. Ela fala com o Yggdrasil local, que gerencia pool de conexões, roteamento inteligente, cache e criptografia.

---

## 2. Stack Tecnológico

| Componente         | Tecnologia             | Função                                                                        |
| :----------------- | :--------------------- | :---------------------------------------------------------------------------- |
| **Sidecar Proxy**  | Rust / Go              | Proxy de alta performance, baixo overhead de memória.                         |
| **Topology Store** | FoundationDB           | Banco Chave-Valor ultra-rápido para guardar o mapa de "Onde estão os dados?". |
| **Distributed DB** | YugabyteDB             | Armazenamento físico distribuído, shardeado e geo-distribuído.                |
| **Cache L2**       | Redis Cluster          | Cache compartilhado entre Pods da mesma zona (AZ).                            |

---

## 3. Princípios Arquiteturais

### 3.1 Abstração de Topologia

**Decisão:** A aplicação desconhece IPs, Shards ou Senhas de banco.

- **Como funciona:** O Sidecar recebe atualizações de topologia (_Push_) do Control Plane. Ele sabe que o Tenant `T-001` está no `Shard-15` (AWS). Se o `Shard-15` migrar para Azure, o Control Plane avisa o Sidecar, e o roteamento muda instantaneamente sem restart da aplicação.

### 3.2 Read-Your-Own-Writes (Cache Consistency)

**Decisão:** Atualização imediata do cache local após escrita.

- **Problema:** Em sistemas distribuídos com réplicas assíncronas, o usuário paga e logo em seguida vê o saldo antigo (Consistência Eventual ruim para UX).
- **Solução:** Quando o Sidecar realiza uma escrita (`INSERT/UPDATE`), ele atualiza imediatamente seu Cache L1 (RAM) e o Cache L2 (Redis) com o novo valor, garantindo que a leitura subsequente do mesmo usuário seja consistente.

### 3.3 Segurança Zero-Trust

### 3.4 Smart Routing por Tablet Leader (Locality-Aware)

**Decisão:** O Sidecar resolve a locality consultando metadados do YugabyteDB para identificar o **Tablet Leader** do Merchant/Tenant e preferir esse nó para o caminho síncrono.

- **Como funciona:** o Control Plane mantém no FoundationDB o mapeamento `tenant/merchant -> shard/region`. Dentro do shard Yugabyte, o Sidecar usa as visões `yb_servers()` e metadados de tablets para detectar o líder Raft vigente.
- **Fallback:** em caso de troca de líder, o driver/Sidecar re-resolve a rota sem impacto para o Huginn.

**Decisão:** Credenciais de banco nunca são expostas à App.

- **Implementação:** O Sidecar usa certificados mTLS de curta duração (SPIFFE/SPIRE) para se autenticar no banco de dados. A aplicação fala com o Sidecar via Loopback sem criptografia pesada, simplificando o desenvolvimento.

---

## 4. Implantação Física (K8s View)

Como o Yggdrasil é implantado no cluster Kubernetes para garantir resiliência e a mecânica do SiP.

```mermaid
graph TD
    subgraph cluster_k8s [Kubernetes Cluster - Region: us-east-1]
        style cluster_k8s fill:#f9f9f9,stroke:#333

        subgraph pod_huginn [Pod: Compute Unit]
            style pod_huginn fill:#fff,stroke:#333

            container_app(<b>App Container</b><br/>Business Logic)
            container_sidecar(<b>Sidecar Container</b><br/>Yggdrasil Data Plane)
            volume_sip[(<b>PV: SiP Buffer</b><br/>Local SSD)]

            container_app <-->|localhost| container_sidecar
            container_sidecar -->|Write/Drain| volume_sip
        end

        subgraph db_layer [Physical Data Layer]
            style db_layer fill:#e3f2fd,stroke:#1565c0
            db_primary[(<b>Shard DB</b><br/>Tenant Tablet Leader)]
        end

        container_sidecar ==>|mTLS / SQL| db_primary
    end
````

## 5. Stand-in Processing (SiP) - Detalhe Técnico

O SiP é o mecanismo de sobrevivência gerenciado pelo Yggdrasil Sidecar para garantir disponibilidade mesmo em falha total do banco.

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

### 5.2 Garantias

Durabilidade: O uso de Persistent Volumes (PV) no K8s garante que, mesmo se o Pod reiniciar, os dados do buffer não são perdidos.

Ordem: O buffer é processado em ordem FIFO (First-In, First-Out) por Tenant para manter a integridade temporal das transações.

## X. Máquina de Estados SiP (Tabela Normativa)

| Estado Atual | Evento gatilho | Próximo Estado | Ação normativa do código |
|---|---|---|---|
| **HEALTHY** | `db_error_count > 3` ou `probe_fail` | **DEGRADED** | `write_to_disk=true`; retornar **HTTP 202** para Commands; Queries servem cache. |
| **DEGRADED** | `probe_success` | **DRAINING** | Iniciar worker de reconciliação; novas escritas vão direto ao DB; manter leitura com fallback. |
| **DRAINING** | `buffer_len == 0` | **HEALTHY** | Desligar worker; `write_to_disk=false`; logar **Recovery Complete**. |

> Esta tabela substitui qualquer interpretação narrativa sobre SiP.

---

## Y. Contratos Sidecar ↔ Shards (Contract‑First)

```protobuf
syntax = "proto3";
package yggdrasil.v1;

service ShardDataPlane {
  rpc Query (ShardQueryRequest) returns (ShardQueryResponse);
  rpc Command (ShardCommandRequest) returns (ShardCommandResponse);
}

message ShardQueryRequest {
  string tenant_id = 1;
  string domain = 2;      // merchant|device|payment|routing|...
  string key = 3;         // id / key composto
  string correlation_id = 4;
}

message ShardQueryResponse {
  bytes payload_json = 1; // DTO serialized
  bool cache_hit = 2;
}

message ShardCommandRequest {
  string tenant_id = 1;
  string domain = 2;
  bytes payload_json = 3;
  string idempotency_key = 4;
  string correlation_id = 5;
}

message ShardCommandResponse {
  string status = 1; // CREATED|UPDATED|DELETED|DUPLICATE|REJECTED
  bytes payload_json = 2;
}
```

---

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
    participant Admin as 👤 Backoffice / API
    participant Onboarding as 📦 Huginn Onboarding
    participant Controller as 🎮 Yggdrasil Controller
    participant FDB as 📚 FoundationDB (Map)
    
    %% O componente que faltava:
    participant Sidecar as 🧭 Yggdrasil Sidecar
    
    participant Yugabyte as 🐘 YugabyteDB (Cluster)

    Note over Admin, Onboarding: Início do Cadastro
    Admin->>Onboarding: POST /merchants (Dados, Endereço: BR)
    
    Note over Onboarding, Controller: Decisão de Placement
    Onboarding->>Controller: RequestAllocation(Region=BR, Tier=Standard)
    
    activate Controller
    Controller->>Controller: Algoritmo de Carga & Latência
    Note right of Controller: Seleciona "Region: sa-east-1"<br/>Define "Geo-Partition Key: br-south"
    
    Controller->>FDB: REGISTER Tenant {ID: "M-999", Home: "sa-east-1", Key: "br-south"}
    FDB-->>Controller: ACK (Committed)
    
    Controller-->>Onboarding: AllocationSuccess {ShardKey="br-south"}
    deactivate Controller

    Note over Onboarding, Yugabyte: Persistência Física via Sidecar
    
    %% CORREÇÃO AQUI: O Onboarding fala com o Sidecar, não com o DB
    Onboarding->>Sidecar: Command(CreateMerchant, Payload)
    
    Note right of Sidecar: Sidecar anexa mTLS e<br/>roteia para o Shard correto
    Sidecar->>Yugabyte: INSERT INTO Merchants ... VALUES (..., "br-south")
    
    Yugabyte-->>Sidecar: Success
    Sidecar-->>Onboarding: Success
    
    Onboarding-->>Admin: HTTP 201 Created (Ready)
```
