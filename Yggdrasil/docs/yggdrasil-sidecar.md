# Yggdrasil Sidecar (Data Plane)

**Nome Técnico:** `yggdrasil-sidecar`
**Tipo:** Data Plane Agent
**Tech Stack:** Go 1.22, Otter (L1), Dragonfly (L2), YugabyteDB (L3 Smart Client)

## 1. Visão Geral

O **Yggdrasil Sidecar** é o agente de dados que roda junto ao Pod da aplicação (Sidecar Pattern). Ele é a porta de entrada exclusiva para qualquer operação de dados no Bifrost, abstraindo a complexidade de sharding, caching e resiliência.

**Objetivo Principal:** Eliminar a necessidade de lógica de roteamento complexa no código de negócio (Huginn) e garantir que a aplicação continue funcionando (offline) mesmo se o banco de dados cair.

## 2. Responsabilidades

1. **Smart Routing (Tablet Aware):** Roteia queries diretamente para o nó líder do Tablet no YugabyteDB, evitando hops internos.
2. **Tiered Caching:** Gerencia cache L1 (Heap) e L2 (Local Redis) com políticas de eviction inteligentes.
3. **Stand-in Processing (SiP):** Detecta falhas de banco e chaveia automaticamente para armazenamento local (PVC), garantindo disponibilidade de escrita.
4. **Security & Governance:** Termina mTLS das aplicações e injeta credenciais de banco rotacionadas (Zero Trust).

## 3. Arquitetura Interna

O Sidecar é composto por módulos desacoplados de Roteamento, Cache e Persistência.

### 3.1 Mecânica de Roteamento

Baseado no [ADR-YGGDRASIL-06], o Sidecar mantém um mapa de topologia em memória.

**Gestão do Mapa de Partições:**

- **Fonte:** `yb-master` e Topology Store.
- **Refresh:** Proativo (30s) e Reativo (On Error).
- **Estrutura:** Hash Ranges (`0x000` a `0xFFF`) mapeados para IPs de Tablets.

### 3.2 Mecânica de Discovery (Watcher)

Para dev: O Sidecar **NÃO** deve usar um `time.Sleep(30 * time.Second)` hardcoded. Ele deve implementar um **Watcher Inteligente**.

1.  **Header-Driven Polling:** O intervalo de atualização é ditado pelo headear `Cache-Control` da resposta da API.

    - Se `Cache-Control: max-age=60`, o watcher dorme 60s.
    - Isso permite que o Control Plane ajuste a carga dinamicamente sem redeploy dos sidecars.

2.  **Stale-While-Revalidate (Resiliência):**

    - Se a API cair (500/Timeout), o Sidecar **DEVE** continuar usando o mapa antigo que está na memória.
    - **Algoritmo de Retry:** Em caso de erro, aplicar _Exponential Backoff_ (1s, 2s, 4s... até teto de 30s) para não inundar a API quando ela voltar.

3.  **Bootstorm Jitter:**
    - Ao iniciar, adicione um atraso aleatório (0-5s) na primeira chamada para evitar que 10.000 sidecars batam na API no exato mesmo milissegundo.

```mermaid
stateDiagram-v2
    [*] --> Start
    Start --> Jitter: Random Delay (0-5s)
    Jitter --> Fetch: GET /topology/map

    state FetchResult <<choice>>
    Fetch --> FetchResult

    FetchResult --> Success: 200 OK
    FetchResult --> Failure: 500/Timeout

    Success --> Sleep: Extract `Max-Age`
    Failure --> Backoff: Stale Mode (Use Old Map)

    Sleep --> Fetch: Wait `Max-Age`
    Backoff --> Fetch: Wait `Exponential`
```

## 4. Fluxos e Processos

### 4.1 Fluxo de Leitura e Escrita (Placement Global)

```mermaid
flowchart TD
    subgraph Global ["🌍 Stamp-MGMT (Global)"]
        Vanir[One-Time Definition] -->|1. Define Home| GlobalDB[(Topologia Global)]
    end
    subgraph Regional ["🏗️ Stamp Regional"]
        GlobalDB -.->|2. xCluster Repl| LocalDB[(Topologia Local)]
        Sidecar[🧭 Sidecar]
        Sidecar -->|3. Lê Home Stamp| LocalDB
    end
```

### 4.2 Fluxo de Leitura "Tiered Lookup" (Smart Cache)

O Sidecar implementa a estratégia de **Read-Through** com proteção em camadas.

```mermaid
flowchart TD
    Request(App pede 'Merchant 123') --> L1{Check L1<br/>Heap Otter}

    L1 -- Hit --> Return[Retorna Dado < 0.1ms]
    L1 -- Miss --> L2{Check L2<br/>Dragonfly}

    L2 -- Hit --> PopulateL1[Grava L1 TTL 60s]
    PopulateL1 --> Return

    L2 -- Miss --> L3{Check L3<br/>YugabyteDB}

    L3 -- Found --> PopulateL2[Grava L2 TTL 1h]
    PopulateL2 --> PopulateL1

    L3 -- Not Found --> 404[Retorna Erro]
```

1. **L1 (Otter):** Memória local do processo. Ultra-rápido, mas sem consistência distribuída. Usado para "Hot Loops".
2. **L2 (Dragonfly):** Cache distribuído regional. Compartilhado entre todas as réplicas do serviço. Evita ir ao banco.
3. **L3 (YugabyteDB):** Fonte da verdade. Se o dado mudou, a consistência eventual é garantida pelo TTL ou Invalidação explícita no L2.

### 4.3 Fluxo de Escrita "Write-Invalidate"

Quando um dado é alterado (ex: Update Merchant), garantimos consistência via invalidação.

```mermaid
sequenceDiagram
    participant App
    participant Sidecar
    participant DB as YugabyteDB
    participant Cache as Dragonfly

    App->>Sidecar: UPDATE Merchant Set Status=SUSPENDED
    Sidecar->>DB: COMMIT Transaction
    DB-->>Sidecar: OK

    par Invalidate L2
        Sidecar->>Cache: DEL vanir:merchant:123
    and Invalidate L1
        Sidecar->>Sidecar: Otter.Delete('vanir:merchant:123')
    end

    Sidecar-->>App: 200 OK
```

> **Nota:** Não fazemos "Write-Through" (gravar no cache) na escrita para evitar _Race Conditions_. Simplesmente apagamos (DEL) e deixamos o próximo Read repopular (Lazy Loading).

### 4.3 Fluxo de Comando e SiP (Write Path)

Decisão dinâmica entre modo Online e modo Offline (SiP).

```mermaid
flowchart TD
    subgraph Compute ["Pod (Compute)"]
        Huginn["🐦 Huginn"] -- "Command" --> Sidecar["🧭 Sidecar"]
    end
    subgraph SiP ["Armazenamento Local"]
        PVC[("💾 Encrypted PVC")]
    end
    subgraph DB ["YugabyteDB"]
        YB[("🐘 Tablet Leader")]
    end

    Sidecar -- "Tenta Escrita" --> YB
    YB -.->|"❌ Falha"| Err{Erro Rede?}
    Err -- "Sim" --> PVC
    PVC -- "Buffered" --> Sidecar
    YB -- "Sucesso" --> Sidecar
    Sidecar -- "ACK (Read-Your-Own-writes)" --> Huginn
```

### 4.4 Arquitetura Dual-Path (Control vs Data)

É crucial entender que o Sidecar mantém dois "canais" de comunicação distintos:

1.  **Control Plane Path (Lento/Periódico):** Fala com a **Topology** para entender o mapa.
2.  **Data Plane Path (Rápido/Contínuo):** Fala direto com o **YugabyteDB (T-Servers)** para operar.

```mermaid
flowchart TD
    subgraph CP ["🎮 Control Plane (O Mapa)"]
        API[("Topology")]
        Controller[("Yggdrasil Controller")]
    end

    subgraph DP ["⚡ Data Plane (O Território)"]
        Shard1[("Shard 1 (SP)")]
        Shard2[("Shard 2 (RJ)")]
    end

    Sidecar[("🧭 Sidecar")]

    %% Fluxo de Controle
    Sidecar -.->|"1. GET /map (a cada 30s)"| API
    API -.->|"2. Leitura (Metadata)"| Controller

    %% Fluxo de Dados
    Sidecar ==>|"3. INSERT (Direct TCP)"| Shard1
```

> **Regra de Ouro:** O Sidecar **NUNCA** passa dados de negócio (Cartão/Saldo) pela Topology. O serviço serve apenas para dizer "Onde conectar".

## 5. Especificação de Interfaces

O Sidecar não expõe API pública, apenas gRPC local em _loopback_ para o container da aplicação.

### 5.1 Internal gRPC (Socket Local)

- **Porta:** `localhost:50051`
- **Protocolo:** gRPC (sem TLS no loopback)
- **Métodos:**
  - `ExecuteTransaction(TxPayload)`
  - `GetEntityState(EntityID)`

## 6. Persistência e Modelo de Dados (Caching)

O Sidecar não possui banco próprio, mas gerencia camadas de cache agressivas.

| Camada | Tecnologia     | Escopo de Dados                      | TTL & Eviction                     |
| :----- | :------------- | :----------------------------------- | :--------------------------------- |
| **L1** | **Otter (Go)** | Hot State (Topologia, Feature Flags) | **60s**. Hard Limit 50MB. S3-FIFO. |
| **L2** | **Dragonfly**  | Warm State (Sessões)                 | **1h**. LRU Global.                |
| **L3** | **YugabyteDB** | Cold State (Histórico)               | **Permanente**.                    |

### 6.1 Proteção de Memória L1

- **Bounded Cache:** Uso estrito do Otter para evitar OOM no Pod.
- **TTL Agressivo:** 60s para forçar revalidação frequente de topologia.

## 7. Resiliência e Continuidade

- **Circuit Breaker de Memória:** Rejeita novas conexões se Heap > 85%.
- **SiP (Stand-in Processing):**
  - Ativação imediata em falha de rede ou timeout do DB.
  - Garante RPO=0 para a _aplicação_ (dado aceito e salvo em disco local), mesmo que o RPO para o _banco_ seja > 0.
  - Worker de _Background Drain_ reenvia dados quando o banco volta.

## 8. Observabilidade

O Sidecar emite métricas cruciais para a monitoria da saúde do Data Plane.

| Métrica                        | Tipo    | Descrição                                             |
| :----------------------------- | :------ | :---------------------------------------------------- |
| `ygg_sidecar_requests_total`   | Counter | Total de requests recebidos (label: status).          |
| `ygg_sidecar_cache_hit_ratio`  | Gauge   | Eficiência do L1 e L2. Meta > 95% para L1.            |
| `ygg_sidecar_sip_active`       | Gauge   | 1 se estiver em modo SiP (Offline), 0 caso contrário. |
| `ygg_sidecar_topology_version` | Gauge   | Epoch atual da topologia conhecida pelo Sidecar.      |

## 9. Dependências Explícitas

- **Upstream:** Huginn (consome o Sidecar via cliente gRPC).
- **Downstream:**
  - **YugabyteDB (T-Servers):** Para dados de negócio.
  - **YugabyteDB (Masters):** Para mapa de partições.
  - **Topology:** Para resolução de Tenant/Stamp desconhecido.

## 10. Governança e Operação

- **Sidecar Injection:** Injetado automaticamente pelo _Brokkr_ (Operator) via Mutating Webhook.
- **Lifecycle:** O ciclo de vida é atrelado ao Pod da aplicação (Pattern Sidecar).
- **Upgrade:** Rolling update do Deployment da aplicação atualiza a versão do Sidecar.
