# Yggdrasil Sidecar (Data Plane)

**Nome Técnico:** `yggdrasil-sidecar`
**Tipo:** Universal Data Agent / Zero-Trust Light Client
**Tech Stack:** Go 1.22, Otter (L1), Dragonfly (L2), YugabyteDB (L3 Smart Client), **Merkle Prover Client**

## 1. Visão Geral

O **Yggdrasil Sidecar** é o agente de dados universal que roda junto ao Pod de **qualquer** aplicação Bifrost. Nesta nova versão, ele assume o papel de **Light Client**, removendo a confiança cega na infraestrutura.

**Objetivo Principal:** Eliminar conexões diretas ao banco de dados e **verificar matematicamente** a integridade de qualquer dado recebido (Topologia ou Replicação) comparando-o contra um Root Hash confiável.

> **Zero Trust:** "Não confie, verifique." O Sidecar calcula `Hash(Data) + Proof == Root` antes de entregar o dado à aplicação.

## 2. Responsabilidades

1. **Smart Routing (Tablet Aware):** Roteia queries diretamente para o nó líder do Tablet no YugabyteDB, evitando hops internos.
2. **Verifiable Reads:** Para dados críticos (Topologia), exige e valida provas Merkle antes de atualizar o cache local.
3. **Tiered Caching:** Gerencia cache L1 (Heap) e L2 (Regional Dragonfly) com políticas de eviction baseadas em integridade.
4. **Stand-in Processing (SiP):** Detecta falhas e chaveia automaticamente para armazenamento local (PVC).
5. **Security & Governance:** Opera em modelo "Zero-Trust". O servidor (Database) deve provar que é honesto.

## 3. Arquitetura Interna

O Sidecar é composto por módulos desacoplados de Roteamento, Cache e Persistência.

### 3.1 Mecânica de Roteamento (Routing Engine)

Baseado no [ADR-YGGDRASIL-06], o Sidecar mantém um mapa de topologia em memória.
**Importante:** O mapa em memória agora é uma estrutura imutável linkada a um `BlockHeight`.

**Gestão do Mapa de Partições:**

- **Fonte:** `yb-master` e Topology Store.
- **Refresh:** Proativo (30s) e Reativo (On Error).
- **Estrutura:** Hash Ranges (`0x000` a `0xFFF`) mapeados para IPs de Tablets.

### 3.2 Mecânica de Discovery Verificável ("Light Client Sync")

O Sidecar não consome JSON. Ele sincroniza **Blocos**.

1. **Fetch Block Header:** O Sidecar pede o último cabeçalho de bloco assinado (`BlockHeight`).
2. **Verify Signature:** Verifica a assinatura ECDSA do Controller no Header.
3. **Fetch Proof:** Pede o mapa de topologia + Prova de Inclusão naquele bloco.
4. **Verify Inclusion:** `CalculateRoot(Map, Proof) == SignedRoot`.
   - **Sucesso:** Atualiza o Cache.
   - **Falha:** Entra em **Panic Mode** (estado de circuito aberto) para não servir dados falsos.

**Panic Mode (Comportamento Operacional)**

Quando a validação falha (estado `Tampered`):

- **Requests em andamento:** São concluídos apenas se já estiverem usando um **mapa previamente verificado**. Nenhuma nova rota é calculada com base em dados suspeitos.
- **Novos requests:** O Sidecar entra em modo **circuit breaker** para Topologia: recusa usar o mapa recém‑obtido e tenta roteamento apenas com o **último mapa confiável** (`ReuseOld`). Se não houver mapa confiável disponível, as chamadas são **falhadas rapidamente** (fail‑fast) com erro de integridade.
- **Sem loop de crash apertado:** Em vez de reiniciar em loop apertado, o Sidecar aplica **backoff exponencial com jitter** entre novas tentativas de `Fetch Block Header`/`Fetch Proof` para evitar tempestades coordenadas em grandes frotas.
- **Fallback controlado:** Enquanto estiver em Panic Mode, o Sidecar continua operando **somente** com o estado previamente comprovado; qualquer tentativa de aplicar um novo mapa exige nova prova válida.
- **Alertas e observabilidade:** A transição para `Panic Mode` dispara o estado `Alert` do diagrama abaixo, gerando **logs estruturados**, **métricas** (contadores de falhas de verificação, tempo em Panic Mode) e **alertas** (ex.: via Prometheus/Alertmanager) para operação investigar.

```mermaid
stateDiagram-v2
    [*] --> Fetch
    Fetch --> Verify: Recebe (Map + Proof)

    state VerifyResult <<choice>>
    Verify --> VerifyResult

    VerifyResult --> Valid: Hash Match
    VerifyResult --> Tampered: Hash Mismatch (PANIC)

    Valid --> UpdateCache: Aplica Mapa
    Tampered --> Alert: Dispara Alarme de Integridade
    Alert --> ReuseOld: Usa versão anterior confiável
```

## 4. Fluxos e Processos

### 4.1 Fluxo de Leitura e Escrita (Scope Awareness)

O Sidecar detecta o escopo da operação baseado no cliente (mTLS Identity) ou no target solicitado.

```mermaid
flowchart TD
    subgraph Control_Plane ["🎮 Control Plane (Vanir/Sindri)"]
        CP_App["App Global"] -->|"1. Write (Global Scope)"| SidecarCP["🧭 Sidecar (CP Mode)"]
        SidecarCP -->|"2. Direct Global Access"| GlobalDB[(Yggdrasil Global Store)]
    end

    subgraph Data_Plane ["⚡ Data Plane (Huginn)"]
        DP_App["App Regional"] -->|"1. Write (Regional Scope)"| SidecarDP["🧭 Sidecar (DP Mode)"]
        SidecarDP -->|"2. Resolve Shard"| LocalDB[(Yggdrasil Regional Store)]
    end

    subgraph Replication_Plane ["🌊 Replication (Verifiable Stream)"]
        GlobalDB -.->|"3. Tx Stream"| Streamer["🌊 Streamer (Courier)"]
        Streamer -->|"4. Publish (Signed Envelope)"| Rabbit["🐇 RabbitMQ"]
        Rabbit -.->|"5. Consume"| SidecarDP
        SidecarDP -->|"6. Verify Hash & Proof"| LocalDB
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

1. **Control Plane Path (Lento/Periódico):** Fala com a **Topology** para entender o mapa.
2. **Data Plane Path (Rápido/Contínuo):** Fala direto com o **YugabyteDB (T-Servers)** para operar.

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

| Camada | Tecnologia     | Escopo de Dados                  | TTL & Eviction                            |
| :----- | :------------- | :------------------------------- | :---------------------------------------- |
| **L1** | **Otter (Go)** | Hot State (Topologia Verificada) | **60s**. Armazena `{Val, Proof, Height}`. |
| **L2** | **Dragonfly**  | Warm State (Sessões)             | **1h**. LRU Global.                       |
| **L3** | **YugabyteDB** | Cold State (Histórico)           | **Permanente**.                           |

### 6.1 Proteção de Memória L1

- **Bounded Cache:** Uso estrito do Otter para evitar OOM no Pod.
- **TTL Agressivo:** 60s para forçar revalidação frequente de topologia.

## 7. Resiliência e Continuidade

- **Circuit Breaker de Memória:** Rejeita novas conexões se Heap > 85%.

### 7.1 Deep Dive: Stand-in Processing (SiP)

O SiP não é apenas um "retry buffer"; é um **Storage Engine sequencial** completo embutido no Sidecar.

#### 7.1.1 Estrutura de Armazenamento (WAL)

Utilizamos um formato de **Write-Ahead Log (WAL)** append-only para maximizar throughput de escrita em disco.

- **Diretório:** `/var/lib/yggdrasil/sip/data`
- **Formato de Arquivo:** `wal_{timestamp}_{seq}.bin`
- **Estrutura do Registro:**

  ```text
  [4 byte Header: Len] [1 byte: Version] [N bytes: Encrypted Payload] [4 bytes: CRC32 Checksum]
  ```

  - **Header:** Tamanho do payload para leitura eficiente.
  - **Encryption:** Payload (Protobuf do Request original) é encriptado com **AES-256-GCM**.
  - **Integridade:** CRC32 garante que não corrompemos dados por falhas de energia/crash no meio da escrita.

#### 7.1.2 Criptografia em Repouso (Encryption at Rest)

Como o buffer contêm dados sensíveis (PII, PAN), o armazenamento em disco **deve** ser encriptado.

- **Key Management:** A chave de encriptação (DEK) é injetada via **Kubernetes Secret** (`yggdrasil-sip-keys`) montado como variável de ambiente.
- **Rota:** O Sidecar nunca escreve _plaintext_ no PVC.
- **Inicialização:** Se a chave não estiver presente ou for inválida, o Sidecar entra em _Panic Mode_ e recusa inicializar o SiP (falhando requests com 500 em vez de aceitar 202 inseguro).

#### 7.1.3 Proteção de Recursos (Backpressure & Limits)

Para evitar que uma falha longa do banco encha o disco do Node ou o PVC:

1. **Soft Limit (Warning):** A 70% de uso do PVC, emite alertas para o SRE.
2. **Hard Limit (Rejeição):** A 90% (ou `MaxBufferSize` configurado), o Sidecar para de aceitar novos SiP Requests.
   - **Comportamento:** Retorna **HTTP 507 Insufficient Storage** para a aplicação.
   - **Racional:** É melhor negar serviço novo do que corromper o buffer existente por falta de espaço.

#### 7.1.4 Estratégia de Drenagem (Hydraulics)

Quando o sistema detecta que o banco está saudável (`HealthCheck` OK por 3 ciclos consecutivos), o **Drain Manager** é ativado.

1. **Leitura Sequencial (FIFO):**

   - O Drainer lista os arquivos `.bin` no diretório, ordenados por timestamp.
   - O arquivo mais antigo é bloqueado (`flock`) para processamento exclusivo.

2. **Rate Limiting Adaptativo:**

   - Para não derrubar o banco recém-recuperado, o Drainer utiliza um _Token Bucket_.
   - **Start:** 100 TPS.
   - **Ramp-up:** Se latência < 10ms, aumenta 10% a cada ciclo.
   - **Max:** Teto configurável (ex: 2000 TPS).

3. **Garantia de Entrega e Idempotência:**

   - O Sidecar envia o `RequestID` original do WAL.
   - O banco deve suportar inserts idempotentes (ex: `ON CONFLICT DO NOTHING`) para evitar duplicação caso o Drainer reenvie um lote após um crash.

4. **Handling de Poison Pills (Dados Corrompidos):**

   - Se um registro falhar com erro **não-retentável** (ex: 400 Bad Request, violation de schema), ele não pode bloquear a fila.
   - **Ação:** O registro é movido para uma _Dead Letter Queue_ em disco (`/var/lib/yggdrasil/sip/dlq`) e o Log de Erro é emitido.
   - O processamento segue para o próximo registro.

5. **Checkpointing:**

   - Ao final de cada arquivo WAL processado com sucesso:
     1. O arquivo original é deletado.
     2. Métrica `ygg_sip_lag_seconds` é atualizada.

```mermaid
stateDiagram-v2
    [*] --> ScanWAL
    ScanWAL --> LockFile: Encontra arquivo antigo
    LockFile --> ReadBatch: Lê Lote "ex. 50 items"

    ReadBatch --> SendDB: INSERT (Idempotent)
    SendDB --> CheckResult: Resposta do Banco

    state CheckResult <<choice>>
    CheckResult --> Success: 200 OK
    CheckResult --> RateLimit: Latência Alta
    CheckResult --> PoisonPill: 400 Bad Request

    RateLimit --> ReadBatch: Diminui TPS (Backoff)
    Success --> AumentaTPS: Latência Baixa (<10ms)
    AumentaTPS --> CommitBatch

    PoisonPill --> DLQ: Move para ./dlq
    DLQ --> CommitBatch

    CommitBatch --> DeleteFile: Arquivo Vazio?
    DeleteFile --> ScanWAL: Próximo Arquivo
    CommitBatch --> ReadBatch: Mais itens no arquivo
```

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
