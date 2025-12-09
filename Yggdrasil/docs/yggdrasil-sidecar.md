# Yggdrasil Sidecar (Data Plane)

**Tech Stack:** Go, Otter (L1), Dragonfly (L2), YugabyteDB (L3).

## 1. Visão Geral

O **Yggdrasil Sidecar** é o componente de _Data Plane_ da arquitetura Bifrost. Ele roda como um container auxiliar no Pod da aplicação (ex: Huginn) e atua como um **Smart Client** (Tablet Aware), eliminando saltos de rede desnecessários e abstraindo a complexidade de sharding.

## 2. Arquitetura Detalhada

### 2.1 Mecânica de Roteamento (Tablet Aware)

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

### 2.2 Fluxo de Placement de Merchant (Global → Local)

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

### 2.3 Resumo Visual do Roteamento Físico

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

### 2.4 Hierarquia de Consulta de Dados (Query Path - Read Side)

Implementamos uma estratégia de **Tiered Storage** para otimizar leituras e garantir proteção de memória.

| Camada | Tecnologia         | Escopo de Dados                                                  | TTL & Eviction                                                                                       | Latência |
| :----- | :----------------- | :--------------------------------------------------------------- | :--------------------------------------------------------------------------------------------------- | :------- |
| **L1** | **Otter (Go Lib)** | **Hot State:** Topologia (Shards), Chaves Ativas, Feature Flags. | **TTL:** 60s (Padrão).<br>**Policy:** TinyLFU (S3-FIFO).<br>**Limit:** 50MB (Hard Limit).            | ~100ns   |
| **L2** | **Dragonfly**      | **Warm State:** Sessões (1h), Projeções de Saldo (24h).          | **TTL:** Híbrido (ver escopo).<br>**Policy:** LRU (Global).<br>**Limit:** 1GB (Eviction Automática). | < 1ms    |
| **L3** | **YugabyteDB**     | **Cold State:** Histórico Completo.                              | **TTL:** Permanente / Policy de Retenção (5 anos).                                                   | 2-10ms   |

#### 2.4.1 Proteção de Memória L1 (Sidecar Safety)

Para evitar que o uso de memória do L1 impacte o Garbage Collector (GC) do Go ou cause OOM (Out Of Memory):

1. **Bounded Cache com Otter:** O L1 utiliza a biblioteca **Otter**, que oferece alta performance (lock-free reads) e algoritmo **S3-FIFO/TinyLFU** para manter apenas os itens mais relevantes no Heap.
2. **Hard Limit:** O cache é configurado com um teto rígido (ex: `MaxCost: 50MB`). Ao atingir o limite, itens com menor "hit ratio" são descartados.
3. **TTL Agressivo:** Definimos o TTL padrão em **60 segundos**. Isso força o Sidecar a revalidar dados com o L2/L3 frequentemente, garantindo que o estado local nunca fique obsoleto por mais de 1 minuto em caso de partição de eventos.

### 2.5 Fluxo de Comando e SiP (Command Path - Write Side)

O Bifrost segue o padrão **CQRS** (Command Query Responsibility Segregation). O Sidecar atua como o **Write Master** local, responsável por garantir durabilidade mesmo sem rede.

**Mecânica de Escrita (Online vs Offline/SiP):**

1. **Validação:** O Sidecar valida o comando contra o estado atual (lendo do L1/L2).
2. **Tentativa de Escrita (Online):** Tenta gravar o Evento no _Journal_ do YugabyteDB (L3) via conexão direta.
3. **Fallback para SiP (Offline):**
   - Se o YugabyteDB estiver indisponível (Timeout/Unreachable), o Sidecar ativa o modo **SiP (Stand-in Processing)**.
   - O evento é serializado e gravado em um **Buffer Criptografado em Disco (Local PVC)**.
   - O Sidecar retorna `ACK` para a aplicação, marcando a transação como "Pendente de Sincronização".
4. **Read-Your-Own-Writes:** Independente ser Online ou SiP, o Sidecar aplica o evento imediatamente no L1 e L2 para que a próxima leitura reflita a mudança.

**Diagrama de Fluxo de Comando (CQRS + SiP):**

```mermaid
flowchart TD
    subgraph Compute_Pod ["Pod (Compute)"]
        Huginn["🐦 Huginn"] -- "1. Command (Authorize)" --> Sidecar["🧭 Sidecar"]
    end

    subgraph Storage_SiP ["Armazenamento Local (SiP)"]
        PVC[("💾 Local Disk Buffer<br/>(Encrypted PVC)")]
    end

    subgraph Storage_Global ["Armazenamento Distribuído"]
        YB_Leader[("🐘 YB Tablet Leader")]
    end

    Sidecar -- "2. Tenta Escrita Online" --> YB_Leader

    YB_Leader -.->|"❌ Falha (Offline)"| ErrorHandler{Erro de Rede?}
    ErrorHandler -- "Sim: Ativar SiP" --> PVC

    PVC -- "3. Grava Localmente" --> Sidecar
    YB_Leader -- "3. Sucesso" --> Sidecar

    Sidecar -- "4. Atualiza L1/L2<br/>(Read-Your-Own-Writes)" --> Sidecar
    Sidecar -- "5. Return 200 OK" --> Huginn

    PVC -.- Recovery["🔁 Background Drain<br/>(Quando Online)"] -.-> YB_Leader

    classDef sip fill:#ffebee,stroke:#c62828,color:#000
    class PVC sip
```
