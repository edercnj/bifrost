---
id: yggdrasil-data-platform
title: Yggdrasil
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Consensus)
compatibility: ["bifrost-v3.0", "vanir-v3.0", "sindri-v3.0", "svalinn-v3.0"]
tech_stack:
  [
    "Java 21 (LTS)",
    "Quarkus 3.17.2",
    "YugabyteDB 2.20.2 (World State)",
    "immuDB 1.5.0 (Authenticated Ledger)",
    "DragonflyDB 1.21.1 (Cache L2, RESP3 Protocol)",
    "Caffeine 3.1.8 (Cache L1)",
    "Yugabyte Operator 2.20.2",
    "Kubernetes 1.29+",
    "gRPC (HTTP/2, Protobuf v3)",
    "RabbitMQ 3.13.6 (AMQP 0.9.1)",
  ]
protocols:
  [
    "RESP3 (Redis Serialization Protocol v3)",
    "gRPC over HTTP/2 (RFC 7540)",
    "Protobuf v3 (proto3 syntax)",
    "mTLS (TLS 1.3, RFC 8446)",
    "AMQP 0.9.1 (RabbitMQ)",
  ]
domain: Data-Plane
owners: ["Bifrost Data Platform Team"]
status: Final
---

## 🌳 Yggdrasil

**Tipo:** Unified Data Platform / Verifiable State Consensus
**Versão:** 3.0.0 (Bifrost Chain)
**Escopo:** Global (Control Plane + Data Plane)
**Responsabilidade:** Ser a **Source of Truth Verificável** (Authenticated
Ledger) para todos os dados persistentes do ecossistema Bifrost. Garante
integridade matemática via **Merkle Trees** e disponibiliza estado consultável
via **World State**.

> [!NOTE]
> Yggdrasil 3.0.0 incorpora o modelo de Bifrost Chain com Micro-Blocos e Merkle
> Proofs. O immuDB é usado como Authenticated Ledger e o YugabyteDB como World
> State materializado.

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
| **Yggdrasil Ledger**      | O "Coração Imutável". Banco de dados criptográfico (immuDB) que armazena o histórico auditável de `BlockHeaders` (ver Seção 8.1) e a Raiz de Merkle Global.                     |
| **Yggdrasil World State** | A representação consultável do estado atual ("SQL View"). Implementado sobre o YugabyteDB, mas derivado matematicamente do Ledger.                                              |
| **Global Root Hash**      | O hash criptográfico (SHA-256) que representa a assinatura única do estado global do sistema em um dado momento. Substitui o conceito de "Epoch" para validação de integridade. |
| **Merkle Proof**          | Prova criptográfica que permite a um Sidecar verificar se um dado específico (ex: Tenant Placement) faz parte do Global Root Hash sem baixar o banco inteiro.                   |
| **Yggdrasil Sidecar**     | Agente de dados verificado. Além de roteamento e cache, agora valida **Merkle Proofs** antes de aceitar uma nova topologia como verdadeira.                                     |
| **Svalinn**               | Autoridade de Certificação e Consenso. Emite as identidades criptográficas (Validator IDs) que permitem a um Sidecar assinar blocos válidos.                                    |

---

## 1. Sumário Executivo

O **Yggdrasil** evoluiu de um "Banco de Dados Global" para uma **Plataforma de
Consenso de Estado Distribuiída**. Em vez de apenas replicar linhas de banco de
dados, ele sela transações em **Micro-Blocos** criptografados na borda (Stamp),
garantindo que a integridade dos dados seja verificável matematicamente.

Yggdrasil agora separa a **Verdade** (Global Ledger of Headers) da **Produção**
(Local Stamp Ledgers). Isso elimina a "Confiança Cega" na replicação e introduz
a "Prova de Existência" (Proof-of-Existence) para cada transação e evento no
sistema, incluindo **Regras de Roteamento (JSON)**.

Esta arquitetura responde de forma determinística a:

- **"Quem é o cliente?"** (Master Data / Vanir)
- **"Onde ele mora?"** (Topology / Sindri)
- **"Quanto ele gastou?"** (Transactional / Huginn)

## 2. Componentes Principais

### 2.1 Diagrama Unificado de Relacionamento (Bifrost Chain)

```mermaid
graph TD
    subgraph Global_Control_Plane ["🪐 Global Control Plane (The Chain)"]
        GlobalLedger[("⛓️ Global Ledger (Block Headers)")]
        GlobalState[("🐘 World State (Query View)")]
        Vanir["👁 Vanir (Oracle)"]

        GlobalLedger -.->|Sync| GlobalState
        Vanir -->|Inject Real World Data| GlobalLedger
    end

    subgraph Stamp_Region ["🏙️ Stamp Region (Producers)"]
        Huginn["🐦 Huginn (Executor)"]

        subgraph Yggdrasil_Local ["🌳 Yggdrasil Local"]
            Sidecar["🧭 Sidecar (Sealer)"]
            LocalTx[("🐘 Local DB (Raw Data)")]
            MemPool["📦 MemPool (Micro-Blocks)"]
        end

        Huginn -->|1. Submit Tx| Sidecar
        Sidecar -->|2. Buffer| MemPool
        Sidecar -->|3. Execute & Write| LocalTx

        %% Sealing Process
        MemPool -->|"4. Seal Block (Merkle Root)"| Sidecar
        Sidecar -->|5. Publish Header + Sig| GlobalLedger
    end

    subgraph Cross_Stamp ["🌉 Cross-Stamp Verification"]
        OtherStamp["🏙️ Other Stamp"]

        OtherStamp -.->|6. Request Proof| GlobalLedger
        OtherStamp -.->|7. Verify Tx| Sidecar
    end
```

O ecossistema é dividido em:

| Componente               | Papel                                                                                               | Documentação Detalhada                                              |
| :----------------------- | :-------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------ |
| **Yggdrasil Sidecar**    | **Verifier Agent**: Roteamento, Caching e Validação de Provas Merkle na ponta.                      | **👉 [yggdrasil-sidecar](./yggdrasil-sidecar.md)**                  |
| **Yggdrasil Ledger**     | **The Truth**: Banco Imutável (immuDB) que mantém a cadeia de custódia e integridade.               | **👉 [yggdrasil-ledger](./yggdrasil-ledger.md)**                    |
| **World State**          | **The View**: Banco SQL (YugabyteDB) materializado a partir do Ledger para consultas complexas.     | **👉 [yggdrasil-store](./yggdrasil-store.md)**                      |
| **Topology**             | **The Gateway**: Interface de leitura que serve mapas acompanhados de suas provas criptográficas.   | **👉 [yggdrasil-topology](./yggdrasil-topology.md)**                |
| **Yggdrasil Cache**      | **The Accelerator**: Camada de cache distribuído (Dragonfly/Redis) para dados quentes e Locks.      | **👉 [yggdrasil-cache](./yggdrasil-cache.md)**                      |
| **Yggdrasil Calculator** | **The Prover**: Pipeline que gera provas de inclusão (Merkle Proofs) e distribui eventos assinados. | **👉 [yggdrasil-streamer](./components/yggdrasil-streamer.md)**     |
| **Yggdrasil Controller** | **The Brain**: Orquestrador que comita transações no Ledger e atualiza o World State.               | **👉 [yggdrasil-controller](./components/yggdrasil-controller.md)** |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

1. **Block-Based Consistency:** A consistência não é mais baseada em tempo
   (Epoch), mas em altura de bloco (Block Height). Cada transação pertence a um
   bloco específico.
2. **Trustless Verification:** Um Stamp não confia em outro. Ele confia na
   **Merkle Proof** que o outro Stamp apresenta, validando-a contra o Global
   Ledger.
3. **Local Execution, Global Verification:** Execução de regras e armazenamento
   de dados brutos são locais para performance. Apenas o "Resumo Criptográfico"
   (Header) é global.
4. **Immutability by Default:** Uma vez selado em um bloco e aceito pelo Global
   Ledger, o histórico não pode ser reescrito sem quebrar a cadeia de hashes.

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

### 3.3 Estrutura de Dados (The Chain)

O Yggdrasil abandona o modelo de "Stream Contínuo" em favor de **Micro-Blocos**.

#### Micro-Block Structure (Local Stamp)

Produzido a cada **1 segundo** ou **100 transações** pelo Sidecar.

| Campo               | Descrição                                                                                           |
| :------------------ | :-------------------------------------------------------------------------------------------------- |
| `BlockHeight`       | Número sequencial do bloco neste Stamp.                                                             |
| `PreviousHash`      | Hash do header do bloco anterior (elo da cadeia).                                                   |
| `MerkleRoot`        | Raiz da árvore de Merkle de todas as transações neste bloco.                                        |
| `Timestamp`         | Hora do selamento.                                                                                  |
| `ProposerSignature` | Assinatura digital do Sidecar (gerada via [Svalinn](../Svalinn/docs/Svalinn.md)) validando o bloco. |

#### Global Ledger (Control Plane)

Armazena apenas a cadeia de headers.

- **Stamp A Chain:** `Head: #1052` -> `Header(#1052)` -> `Header(#1051)`...
- **Stamp B Chain:** `Head: #500` -> `Header(#500)` -> ...

### 3.4 Modelo de Replicação: "Data follows Proof"

1. **Seal:** O Sidecar acumula transações e sela o Bloco #N.
2. **Publish:** O Sidecar envia o **Header** do Bloco #N para o Global Ledger.
3. **Archive:** O Sidecar guarda o bloco completo (com transações) no Object
   Storage local (ou DB).
4. **Prove:** Quando alguém precisa de um dado, o Sidecar entrega: `Dado +
Merkle Proof`. O receptor verifica se a prova bate com o `RootHash` que está
   no Global Ledger.

```mermaid
sequenceDiagram
    autonumber
    participant TX as "Transactions"
    participant SC as "Sidecar (Sealer)"
    participant MP as "MemPool"
    participant LDB as "Local DB/Storage"
    participant GL as "Global Ledger (immuDB)"
    participant CL as "Client (Verifier)"

    Note over TX, SC: 1. SEAL - Acumular e Selar
    TX->>SC: Submit Transaction
    SC->>MP: Buffer Transaction
    MP->>SC: Batch Ready (100 tx OR 1s)
    SC->>SC: Build Merkle Tree
    SC->>SC: Sign Header (Ed25519)

    Note over SC, GL: 2. PUBLISH - Enviar Header
    SC->>GL: PublishHeader(BlockHeight, MerkleRoot, Signature)
    GL-->>SC: ACK (Header Committed)

    Note over SC, LDB: 3. ARCHIVE - Armazenar Bloco Completo
    SC->>LDB: Store(Block + Transactions)
    LDB-->>SC: Stored OK

    Note over CL, GL: 4. PROVE - Verificação Trustless
    CL->>SC: Get(Key="merchant:123")
    SC->>LDB: Fetch Data + Construct Proof
    LDB-->>SC: Data + Sibling Hashes
    SC-->>CL: Response(Value, MerkleProof, BlockHeader)
    CL->>GL: GetHeader(BlockHeight)
    GL-->>CL: Trusted BlockHeader
    CL->>CL: Verify: Hash(Value) + Proof == MerkleRoot
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Selagem de Bloco e Publicação

O Sidecar detecta automaticamente onde cada tenant reside usando o **Topology
Service**.

> **Para detalhes de implementação técnicos (Cache Headers, Polling, Retry),
> veja:**
> 👉 **[Deep Dive: Mecânica de
> Discovery](./yggdrasil-sidecar.md#32-mecanica-de-discovery-watcher)**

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
> Para suportar milhões de Sidecars, implementamos uma **"Layer Defence"**
> usando **Nginx** como Internal CDN.
>
> 1. **Topology Service:** Gera o mapa e define o header `Cache-Control: public,
max-age=600`.
> 2. **Nginx (Internal CDN):** Cacheia essa resposta na memória (Reverse Proxy
>    Cache).
> 3. **Resultado:** 99.9% dos requests param no Nginx e não chegam no código do
>    serviço.
>
> **Decisão Formal:** Veja **ADR-DATA-023 (Internal CDN)** na seção de ADRs.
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

O registro de novos Stamps e provisionamento de Shards passa pelo **Controller**
para garantir consistência e evitar conflitos.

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

### 4.3 Leitura Verificável (Verifiable Read)

Diferente de bancos de dados tradicionais, no Bifrost Chain o cliente (SDK no
Huginn) pode verificar matematicamente se o dado recebido é autêntico.

```mermaid
sequenceDiagram
    autonumber
    participant Client as "🐦 Huginn SDK"
    participant Sidecar as "🧭 Sidecar"
    participant Ledger as "⛓️ Global Ledger"

    Note over Client, Sidecar: 1. Request de Dados
    Client->>Sidecar: Get(Key="merchant:123")

    Note over Sidecar: 2. Local Lookup + Prova
    Sidecar->>Sidecar: Fetch Value + Construct Merkle Proof
    Sidecar-->>Client: Response { Value, Proof, BlockHeader }

    Note over Client: 3. Trustless Verification
    Client->>Client: CalcHash(Value) + Proof -> RootHash
    Client->>Ledger: GetHeader(BlockHeight) [Cacheable]
    Ledger-->>Client: Trusted BlockHeader

    alt RootHash Matches?
        Client->>Client: ✅ Accept Data
    else Mismatch
        Client->>Client: ❌ Reject Data (Tampering Detected)
    end
```

---

## 5. Resiliência e Continuidade

### 5.1 Stand-in Processing (SiP)

Quando o Global Ledger está indisponível, o Sidecar entra em modo SiP:

1. **Buffer Local:** Transações são armazenadas em disco local (WAL)
2. **Operação Continua:** Huginn continua processando normalmente
3. **Sync Posterior:** Quando conectividade é restaurada, blocos são enviados ao
   Ledger
4. **Validação:** Blocos são aceitos apenas se a cadeia de hashes for válida

```mermaid
stateDiagram-v2
    [*] --> Online: Ledger Available
    Online --> Buffering: Connection Lost
    Buffering --> Syncing: Connection Restored
    Syncing --> Online: Sync Complete
    Syncing --> Buffering: Sync Failed

    note right of Buffering
        Transações armazenadas
        em disco local (WAL)
    end note
```

### 5.2 Estratégia de Cache <!-- ENRICHED -->

| Camada | Tecnologia                                              | TTL    | Latência (P99) | Throughput | Propósito                                    |
| :----- | :------------------------------------------------------ | :----- | :------------- | :--------- | :------------------------------------------- |
| **L1** | [Caffeine 3.1.8](https://github.com/ben-manes/caffeine) | 5 min  | < 1ms          | 10M ops/s  | Cache in-memory no pod, ultra baixa latência |
| **L2** | [DragonflyDB 1.21.1](https://www.dragonflydb.io/docs)   | 1 hora | < 5ms          | 4M ops/s   | Cache distribuído, sobrevive a restarts      |

### 5.3 Controle de Backpressure

Proteção contra sobrecarga do Sidecar usando filas limitadas e rejeição
acelerada.

```mermaid
flowchart TD
    Req["New Request"] --> Queue{"Queue Size < 10k?"}

    Queue -- "No (Full)" --> Drop["Reject immediately (503)"]
    Queue -- "Yes" --> Enqueue["Add to Queue"]

    Enqueue --> Worker{"Worker Available?"}
    Worker -- "Yes" --> Process["Execute Query"]
    Worker -- "No" --> Wait["Wait"]

    Process --> Latency{"Latency > SLA?"}
    Latency -- "Yes" --> Degradation["Enable Graceful Degradation"]
    Latency -- "No" --> Response["Return Result"]
```

## 6. Governança de Dados

### 6.1 Política de Retenção de Dados (Data Retention)

O Yggdrasil gerencia o ciclo de vida dos dados para equilibrar custos e
compliance.

```mermaid
flowchart LR
    Source[Transaction Data] --> Hot["Hot Storage (SSD)"]
    Hot -->|7 Days| Warm["Warm Storage (HDD)"]
    Warm -->|1 Year| Cold["Cold Archive (S3 Glacier)"]
    Cold -->|7 Years| Purge((Delete))

    BlockHeaders[Block Headers] -->|Forever| Ledger[Immutable Ledger]

    Ledger -.- Note["Headers nunca são deletados<br/>para garantir a cadeia de hashes."]
```

### 6.2 Dependências Explícitas

| **L3** | [YugabyteDB 2.20.x](https://docs.yugabyte.com)
| N/A | < 15ms | 100K TPS | World State persistente |
| **L4** | [immuDB 1.5.0](https://docs.immudb.io)
| Permanente | < 10ms | 50K TPS | Ledger imutável, append-only |

> [!TIP]
> **Capacidade de Memória Recomendada** <!-- ENRICHED -->
>
> - L1 (Caffeine): 512 MB - 2 GB por pod (configurável via `maximumSize`)
> - L2 (DragonflyDB): 16 GB - 64 GB por nó (suporta até 1TB em configurações
>   enterprise)

### 5.3 Failover e Recovery <!-- ENRICHED -->

| Componente        | RPO      | RTO      | Estratégia                       |
| :---------------- | :------- | :------- | :------------------------------- |
| **immuDB Ledger** | 0 (sync) | < 30 sec | Multi-AZ, consensus-based        |
| **YugabyteDB**    | < 1 min  | < 30 sec | Sync replication, tablet leaders |
| **Sidecar**       | N/A      | < 5 sec  | Stateless, Kubernetes restart    |
| **Cache L2**      | N/A      | < 10 sec | Reconstruct from L3              |

> [!NOTE]
> **Referências de Implementação** <!-- ENRICHED -->
>
> - [YugabyteDB Disaster
>   Recovery](https://docs.yugabyte.com/latest/manage/backup-restore/)
> - [immuDB
>   Replication](https://docs.immudb.io/master/production/replication.html)
> - [Quarkus Health Checks](https://quarkus.io/guides/smallrye-health)

### 5.4 Backpressure

Quando o sistema está sobrecarregado:

1. **Sidecar Queue:** Limita transações pendentes (max 10k)
2. **Rate Limiting:** Aplica limite por tenant (1k TPS default)
3. **Circuit Breaker:** Rejeita novas requisições se DB latency > threshold
4. **Graceful Degradation:** Desabilita Merkle Proofs se Ledger indisponível

---

## 6. Governança e Operação

### 6.1 Matriz de Autorização

| Operação                | Role Mínima                | Aprovação Adicional    |
| :---------------------- | :------------------------- | :--------------------- |
| Consultar dados         | `yggdrasil:reader`         | —                      |
| Consultar Merkle Proofs | `yggdrasil:reader`         | —                      |
| Atualizar topologia     | `yggdrasil:topology-admin` | Sindri service account |
| Forçar compaction       | `yggdrasil:operator`       | —                      |
| Purge de cache          | `yggdrasil:operator`       | —                      |
| Restore de backup       | `yggdrasil:admin`          | SRE + Ticket           |
| Acesso direto ao immuDB | `yggdrasil:superadmin`     | 2 aprovadores          |

### 6.2 Data Retention

| Tipo de Dado         | Retenção   | Justificativa                 |
| :------------------- | :--------- | :---------------------------- |
| **Block Headers**    | Permanente | Integridade da cadeia         |
| **Transaction Data** | 7 anos     | Compliance financeiro         |
| **Topology History** | 2 anos     | Auditoria de mudanças         |
| **Cache Entries**    | TTL-based  | Performance                   |
| **SiP Buffers**      | 7 dias     | Após sync, dados são purgados |

### 6.3 Compliance

| Requisito                 | Implementação                                             |
| :------------------------ | :-------------------------------------------------------- |
| **LGPD**                  | Hashes de PII no Ledger; PII criptografado no World State |
| **PCI-DSS**               | Dados de cartão nunca armazenados; apenas tokens          |
| **SOC 2 Type II**         | Logs de auditoria imutáveis no Ledger                     |
| **Right to be Forgotten** | Soft delete no World State; hash permanece no Ledger      |

---

## 7. Observabilidade e Telemetria

### 7.1 Métricas Principais

| Métrica                             | Tipo      | Descrição                             | Alerta Threshold   |
| :---------------------------------- | :-------- | :------------------------------------ | :----------------- |
| `yggdrasil_block_height`            | Gauge     | Altura atual do bloco por Stamp       | —                  |
| `yggdrasil_block_seal_latency_ms`   | Histogram | Tempo para selar um bloco             | P99 > 500ms        |
| `yggdrasil_merkle_proof_latency_ms` | Histogram | Tempo para gerar Merkle Proof         | P99 > 50ms         |
| `yggdrasil_cache_hit_ratio`         | Gauge     | Taxa de hit por camada de cache       | L1 < 50%, L2 < 80% |
| `yggdrasil_sip_buffer_size`         | Gauge     | Transações em buffer SiP              | > 1000             |
| `yggdrasil_ledger_sync_lag_blocks`  | Gauge     | Blocos de atraso vs Global Ledger     | > 10               |
| `yggdrasil_connection_pool_active`  | Gauge     | Conexões ativas com YugabyteDB        | > 80% capacity     |
| `yggdrasil_verification_failures`   | Counter   | Falhas de verificação de Merkle Proof | > 0                |

### 7.2 SLIs/SLOs

| Categoria           | SLI                             | SLO        | P50     | P95     | P99     | Janela  |
| :------------------ | :------------------------------ | :--------- | :------ | :------ | :------ | :------ |
| **Disponibilidade** | Taxa de requisições com sucesso | **99.99%** | -       | -       | -       | 30 dias |
| **Latência Read**   | Tempo de resposta para Get      | **< 10ms** | 2ms     | 5ms     | 10ms    | 5 min   |
| **Latência Write**  | Tempo de resposta para Put      | **< 50ms** | 10ms    | 25ms    | 50ms    | 5 min   |
| **Integridade**     | Taxa de Merkle Proofs válidas   | **100%**   | -       | -       | -       | 24h     |
| **Sync Lag**        | Atraso máximo vs Global Ledger  | **< 30s**  | 1s      | 5s      | 30s     | 5 min   |
| **Throughput**      | Transações por segundo (TPS)    | **> 50K**  | 75K TPS | 60K TPS | 50K TPS | 5 min   |

### 7.3 Tracing

Todas as operações são instrumentadas com OpenTelemetry:

- **Span Root:** Requisição do Huginn ao Sidecar
- **Child Spans:** Cache lookup, DB query, Merkle Proof generation, Ledger sync
- **Baggage:** `tenant_id`, `stamp_id`, `block_height`

---

## 8. Interfaces & Contratos (Protobuf)

A comunicação no Yggdrasil segue contratos estritos definidos em Protobuf.

### 8.1 Estrutura do Bloco (Chain)

> [!NOTE]
> **Especificações de Protocolo**
>
> - Protobuf: [proto3 syntax](https://protobuf.dev/programming-guides/proto3/)
>   (Google Protocol Buffers v3)
> - gRPC: [HTTP/2 (RFC 7540)](https://datatracker.ietf.org/doc/html/rfc7540) +
>   [gRPC Core](https://grpc.io/docs/)
> - Assinatura: Ed25519 ([RFC
>   8032](https://datatracker.ietf.org/doc/html/rfc8032))

```protobuf
syntax = "proto3";
package bifrost.yggdrasil.chain.v1;
import "google/protobuf/timestamp.proto";

// O Micro-Bloco selado pelo Sidecar
message MicroBlock {
  uint64 height = 1;                // Altura do bloco na cadeia local
  bytes previous_hash = 2;          // Hash do bloco anterior (SHA-256, 32 bytes)
  bytes merkle_root = 3;            // Raiz da árvore de Merkle das transações (SHA-256)
  int64 timestamp = 4;              // Unix Timestamp (nanossegundos)
  string proposer_id = 5;           // ID do Sidecar que selou (Validator ID)
  bytes signature = 6;              // Assinatura digital (Ed25519, RFC 8032) do header
  repeated bytes transactions = 7;  // Dados brutos (opcional no header global)
}

// A Prova de Inclusão para Verificação no Cliente
message MerkleProof {
  bytes target_hash = 1;            // Hash do dado sendo verificado (SHA-256)
  repeated bytes sibling_hashes = 2;// Caminho da árvore até a raiz
  uint64 block_height = 3;          // Bloco onde o dado reside
}
```

### 8.2 Entidades de Configuração (JSON)

O Yggdrasil armazena configurações críticas como documentos JSON versionados e
assinados.

#### Routing Rule (Schema)

```json
{
  "rule_id": "route-v2.0.0",
  "version": "2.0.0",
  "conditions": [...],
  "actions": [...]
  // Ver Huginn.md para o schema completo
}
```

O armazenamento no Ledger garante:

1. **Imutabilidade:** Ninguém pode alterar uma regra passada.
2. **Autoria:** O campo `signature` prova quem publicou.
3. **Sequenciamento:** `BlockHeight` define a ordem exata de aplicação.

---

## 9. Registros de Decisão Arquitetural (ADRs)

| ID           | Título                     | Decisão Resumida                                        |
| :----------- | :------------------------- | :------------------------------------------------------ |
| ADR-DATA-001 | Data Mesh com Sidecar      | Acesso a dados sempre mediado pelo Sidecar.             |
| ADR-DATA-002 | Adoção de YugabyteDB       | Banco Distribuído e Topology Store Global.              |
| ADR-DATA-003 | Location Transparency      | Topologia gerenciada e Sidecar-Aware.                   |
| ADR-DATA-004 | Read-Your-Own-Writes       | Sidecar Projector e L1 Cache em Memória.                |
| ADR-DATA-005 | Segurança Zero-Trust       | Data Plane com mTLS e Autenticação de Pod.              |
| ADR-DATA-006 | Smart Routing              | Consciência de Tablet Leaders no YugabyteDB.            |
| ADR-DATA-007 | Connection Pooling         | Pool Inteligente no Sidecar para Proteger o Banco.      |
| ADR-DATA-008 | Yugabyte Operator          | Operacionalização via K8s Operator e Local PV.          |
| ADR-DATA-009 | Estratégia Multi-Stamp     | Classificação de Dados e xCluster Replication.          |
| ADR-DATA-010 | Modelo CP/AP               | Topologia Global Forte e Cópias Locais Assíncronas.     |
| ADR-DATA-011 | Stand-in Processing (SiP)  | Buffer em Disco e StatefulSet para Resiliência.         |
| ADR-DATA-012 | Storage Key Modeling       | Tabela de Journal com Chave Composta para Localidade.   |
| ADR-DATA-013 | Contratos Internos         | gRPC entre Huginn e Sidecar (EventStore/ContextLoader). |
| ADR-DATA-014 | [DEPRECATED] Rust Core     | Substituído por Go (Unificação de Stack).               |
| ADR-DATA-015 | [DEPRECATED] RocksDB       | Substituído por YugabyteDB (LSM Distribuído).           |
| ADR-DATA-016 | [DEPRECATED] libp2p        | Substituído por gRPC Mesh e Service Mesh.               |
| ADR-DATA-017 | [DEPRECATED] PoA Consensus | Substituído por PoA (Svalinn Authority).                |
| ADR-DATA-018 | [DEPRECATED] Fork Choice   | Substituído por Cadeia Determinística de Headers.       |
| ADR-DATA-019 | Adoção de Go               | Unificação de Stack para o Core Node.                   |
| ADR-DATA-020 | Tiered Caching             | Cache L1 (Caffeine) e L2 (Dragonfly).                   |
| ADR-DATA-021 | Topology Service           | Gateway de Leitura para proteger o banco global.        |
| ADR-DATA-022 | Controller Pattern         | Centralização de escritas de topologia.                 |
| ADR-DATA-023 | Internal CDN (Nginx)       | Proxy Cache para escalabilidade massiva de leitura.     |

---

---

## 10. Dependências Explícitas

| Componente    | Dependência    | Criticidade | Impacto da Falha                           | Mitigação                                   |
| :------------ | :------------- | :---------- | :----------------------------------------- | :------------------------------------------ |
| **Yggdrasil** | **immuDB**     | **Crítica** | Impossibilidade de selar novos blocos.     | Failover para modo Only-Read (World State). |
| **Yggdrasil** | **YugabyteDB** | **Alta**    | Falha em queries analíticas e World State. | Cache L2 (Dragonfly) serve dados quentes.   |
| **Sidecar**   | **Svalinn**    | **Crítica** | Falha na rotação de chaves e assinaturas.  | Uso de chaves cacheadas até expiração.      |

---

## 11. Metadados

Metadados de implantação do Yggdrasil Topology Store.

| Campo                   | Valor                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Tech Stack**          | [Java 21 LTS](https://openjdk.org/projects/jdk/21/) / [Quarkus 3.17.x](https://quarkus.io/guides/), **[immuDB 1.5.0](https://docs.immudb.io) (Ledger)**, [YugabyteDB 2.20.x](https://docs.yugabyte.com), [Kubernetes 1.29+](https://kubernetes.io/docs/), **Local PV**                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| **Deployment Topology** | **Stamp‑MGMT (Control Plane Global)** — Stamp immuDB (3 nós) + Stamp YugabyteDB (3 nós).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| **Data Residency**      | O Ledger é global e imutável. Cuidado extra com dados PII; preferir armazenar Hashes de PII no Ledger e o PII bruto no World State criptografado.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| **Backup Strategy**     | **Ledger (immuDB):** snapshots periódicos + replicação contínua para Cold Storage (S3 Immutability), com cluster distribuído em múltiplas zonas de disponibilidade (multi‑AZ) e opção de réplica assíncrona em região de DR. Em caso de indisponibilidade total do Ledger, o sistema continua operando em **modo somente‑leitura** utilizando apenas o World State (sem registrar novos eventos no Ledger) até o failover/restore. O throughput de escrita esperado para o Ledger é igual ou superior ao da arquitetura anterior, pois o caminho de escrita é append‑only e desacoplado do consenso de validação. **World State (YugabyteDB):** snapshots convencionais e replicação nativa multi‑AZ; o estado pode ser sempre reconstruído ("replayed") a partir do Ledger. |

---

## 12. Referências Externas

| Tecnologia     | Documentação Oficial                                                   | Versão   |
| :------------- | :--------------------------------------------------------------------- | :------- |
| YugabyteDB     | [docs.yugabyte.com](https://docs.yugabyte.com)                         | 2.20.x   |
| immuDB         | [docs.immudb.io](https://docs.immudb.io)                               | 1.5.0    |
| Quarkus        | [quarkus.io/guides](https://quarkus.io/guides)                         | 3.17.x   |
| DragonflyDB    | [dragonflydb.io/docs](https://www.dragonflydb.io/docs)                 | 1.21.1   |
| Caffeine Cache | [github.com/ben-manes/caffeine](https://github.com/ben-manes/caffeine) | 3.1.8    |
| RabbitMQ       | [rabbitmq.com/docs](https://www.rabbitmq.com/docs)                     | 3.13.x   |
| gRPC           | [grpc.io/docs](https://grpc.io/docs)                                   | 1.60.x   |
| Protobuf       | [protobuf.dev](https://protobuf.dev/programming-guides/proto3/)        | v3       |
| OpenTelemetry  | [opentelemetry.io/docs](https://opentelemetry.io/docs/)                | 1.34.x   |
| TLS 1.3        | [RFC 8446](https://datatracker.ietf.org/doc/html/rfc8446)              | RFC 8446 |
| HTTP/2         | [RFC 7540](https://datatracker.ietf.org/doc/html/rfc7540)              | RFC 7540 |
