---
id: yggdrasil-streamer
title: Yggdrasil Streamer (CDC Engine)
type: Component-Architecture
version: 1.0.0
tech_stack: ["Go 1.22", "Debezium Engine", "Protobuf", "RabbitMQ"]
domain: Data-Plane
owners: ["Bifrost Data Platform Team"]
status: Draft
---

# 🌊 Yggdrasil Streamer

**Tipo:** Infrastructure Service / Data Moviment
**Responsabilidade:** Capturar mudanças no Global Store (CDC) e propagá-las como Eventos de Replicação.

---

## 1. Visão Geral

O **Yggdrasil Streamer** é o coração pulsante da arquitetura "Data Fabric". Ele é responsável por transformar o banco de dados global (YugabyteDB) em um fluxo de eventos em tempo real, permitindo que os Stamps regionais mantenham suas réplicas sincronizadas sem acoplamento direto com a aplicação.

> **Filosofia:** "O Banco é a Fonte. O Streamer é o Mensageiro."

## 2. Arquitetura Interna

O Streamer roda como um **Deployment Kubernetes** dedicado no `Stamp-MGMT`, colocalizado com o cluster global de banco de dados.

```mermaid
flowchart LR
    subgraph Source ["Global Store (YugabyteDB)"]
        Tablet["Tablet Leader"]
        WAL["WAL (CDC Stream)"]
    end

    subgraph Streamer ["Yggdrasil Streamer (Pod)"]
        Reader["CDC Reader (Wrapper)"]
        Transformer["SMT (Scope Filter)"]
        Serializer["Protobuf Encoder"]
        Producer["RabbitMQ Sink"]
    end

    subgraph Bus ["Internal Data Bus (RabbitMQ)"]
        Exchange["Exchange: yggdrasil.replication.fanout"]
    end

    Tablet --> WAL
    WAL -- "Log Entries" --> Reader
    Reader -- "Raw ChangeEvent" --> Transformer
    Transformer -- "DomainEvent (Filtered)" --> Serializer
    Serializer -- "Binary Routing" --> Producer
    Producer --> Exchange
```

### 2.1 Pipeline de Processamento

1. **Capture (CDC Reader):** Utiliza a API `CreateCDCStream` do YugabyteDB para ler o Write Ahead Log. Garante ordenação estrita por Primary Key.
2. **Transform (SMT - Single Message Transform):**
   - **Filtragem de Colunas:** Remove colunas sensíveis (ex: `password_hash`) que não devem trafegar, se configurado.
   - **Enriquecimento de Metadados:** Adiciona `trace_id`, `source_timestamp` e `epoch_version` ao header do evento.
   - **Scope Extraction:** Lê a coluna virtual ou JSON `_replication_scope` para determinar o roteamento.
3. **Sink (RabbitMQ Producer):** Publica a mensagem na Exchange correta com atributos de persistência.

## 3. Topologia do RabbitMQ (Internal Bus)

O RabbitMQ aqui não é um "Message Broker de Aplicação", mas sim uma extensão do Storage.

| Componente   | Nome                           | Tipo     | Propósito                                                                |
| :----------- | :----------------------------- | :------- | :----------------------------------------------------------------------- |
| **VHost**    | `/yggdrasil-internal`          | -        | Isolamento total de aplicações de negócio.                               |
| **User**     | `yggdrasil-core`               | -        | Acesso privilegiado apenas para componentes de infra (Streamer/Sidecar). |
| **Exchange** | `yggdrasil.replication.fanout` | `fanout` | Broadcast para todos os Stamps conectados.                               |
| **Exchange** | `yggdrasil.replication.direct` | `direct` | Roteamento ponto-a-ponto para Full Sync (Re-homing).                     |

### 3.1 Garantias de Entrega

- **At-Least-Once:** O Streamer mantém o offset (LSN) do WAL. Só comita o avanço do offset após receber o `Publisher Confirm` do RabbitMQ.
- **Idempotência:** Os consumidores (Sidecars) devem ser idempotentes, pois podem receber o mesmo evento duplicado em caso de falha de rede.

## 4. Estratégia de Re-homing (Streamer View)

Quando um **Update de Escopo** ocorre (ex: `UPDATE merchants SET scope = ['StampB']`):

1. O Streamer detecta que a coluna `scope` mudou.
2. Ele gera um evento especial `ReplicationControl`.
3. **Payload:** Contém o estado _completo_ da linha (Snapshot) para permitir que o Stamp B (novo dono) faça a carga inicial (Bootstrap) sem precisar consultar o Global novamente.

## 5. Resiliência e Recuperação (Failure Handling)

O mecanismo de CDC é desenhado para ser resiliente a falhas de processo, rede e armazenamento (Zero Data Loss).

### 5.1 Mecanismo de Checkpoint (Offset) com SiP

O Streamer implementa o padrão **Stand-in Processing (SiP)** para garantir a persistência do **Log Sequence Number (LSN)** mesmo se o banco de controle estiver instável.

1. **Primary Path:** Tenta commitar o LSN na tabela `yggdrasil_control.streamer_offsets`.
2. **SiP Fallback (Local):** Se o banco falhar (Timeout/Unavailable), grava o LSN em disco criptografado (`/var/lib/yggdrasil/sip/offsets/lsn.bin`).
3. **Crash Recovery:** Ao reiniciar, o Streamer compara o LSN do Banco vs LSN Local e **sempre escolhe o maior (mais recente)** para retomar a leitura do WAL.

> **Robustez:** Isso impede que uma falha momentânea de escrita no banco cause um "Restart Loop" ou reprocessamento desnecessário de eventos já propagados.

### 5.2 Expiração de Log e Snapshotting (The Nuclear Option)

Se o Streamer ficar indisponível por tempo superior à retenção CONFIGURADA do WAL (ex: > 7 dias), o offset antigo se torna inválido.

- **Detecção:** O YugabyteDB retorna erro `WAL_SEGMENT_NOT_FOUND`.
- **Ação (Snapshot Mode):** O Streamer entra em modo de recuperação automática (Bootstrap).
  1. Limpa os buffers internos.
  2. Executa um `SELECT *` paginado nas tabelas (Backfill).
  3. Emite eventos de `Upsert` para todo o dataset.
  4. Ao terminar, transiciona para o streaming do "agora".
- **Garantia:** Isso assegura que mesmo em desastres totais, o sistema converge para a consistência correta.

### 5.3 Backpressure (Proteção)

Se o RabbitMQ cair ou ficar lento ("Entupido"):

1. O Streamer PAUSA a leitura do WAL (para não estourar memória).
2. O débito técnico acumula no disco do YugabyteDB (WAL Retention).
3. Quando o RabbitMQ volta, o Streamer processa o atraso (Catch-up) na velocidade máxima da rede.

## 6. Observabilidade

Exporta métricas críticas para monitorar a saúde da replicação global.

| Métrica                         | Tipo    | Descrição                                                     | Alerta (CRÍTICO) |
| :------------------------------ | :------ | :------------------------------------------------------------ | :--------------- |
| `streamer_replication_lag_ms`   | Gauge   | Diferença de tempo entre Commit no DB e Publicação no Rabbit. | > 2000ms         |
| `streamer_wal_offset_lag`       | Gauge   | Quantidade de bytes de WAL atrasados.                         | > 100MB          |
| `rabbitmq_publish_errors_total` | Counter | Falhas ao postar na fila (Nacks).                             | Rate > 0         |

---

## 7. Fluxos de Dados (Lifecycle)

Abaixo detalhamos os fluxos críticos, integrando a lógica de resiliência (SiP) e recuperação.

### 7.1 Inception (Placement Inicial)

O loop de replicação assíncrona com confirmação de progresso (Checkpoint).

```mermaid
sequenceDiagram
    participant Vanir
    participant DB as Global Store
    participant Streamer
    participant Rabbit as RabbitMQ (Internal)
    participant SidecarA as Sidecar (Stamp A)
    participant Control as SiP Control (DB/PVC)

    Vanir->>DB: INSERT Merchant (Scope=[StampA])
    DB-->>Vanir: Ack (Commit)

    Note over DB, Streamer: Async Replication
    DB->>Streamer: WAL Entry (LSN: 100)
    Streamer->>Streamer: Filter Scope (Target=StampA)
    Streamer->>Rabbit: Publish (Key=route.stamp.a)
    Rabbit-->>SidecarA: Deliver Message
    SidecarA->>SidecarA: Local Upsert

    Note over Streamer, Control: Checkpoint Segutro
    Streamer->>Control: Upsert Offset (LSN=100)
    alt DB Failure
        Streamer->>Control: Fallback Write to PVC (SiP)
    end
```

### 7.2 Crash Recovery (SiP Logic)

A lógica de inicialização para determinar o ponto de retomada seguro.

```mermaid
flowchart TD
    Start((Start)) --> LoadDB[Read Offset from DB]
    Start --> LoadPVC[Read Offset from PVC]

    LoadDB --> Compare{Compare LSNs}
    LoadPVC --> Compare

    Compare -->|DB > PVC| UseDB[Use DB Offset]
    Compare -->|PVC > DB| UsePVC[Use SiP Offset]

    UseDB --> Resume[Resume Stream from LSN]
    UsePVC --> Resume

    Resume --> Streaming((Streaming))
```

**Algoritmo de Decisão (High Water Mark):**

1. **Dual Read:** O processo lê simultaneamente o `streamer_offsets` (DB) e o arquivo `lsn.bin` (PVC).
2. **Resolution:** Aplica a regra `START_LSN = MAX(DB.LSN, PVC.LSN)`.
   - Isso protege contra "voltar no tempo" se o DB não tiver gravado o último checkpoint mas o SiP local tiver.
3. **Self-Repair:** Se `PVC > DB`, o Streamer atualiza a tabela do DB imediatamente para sincronizar o estado antes de iniciar.

### 7.3 Disaster Recovery (Snapshot Mode)

O "Botão Nuclear" para quando o histórico de logs é perdido (Retention Exceeded).

```mermaid
stateDiagram-v2
    [*] --> Streaming
    Streaming --> Error: WAL Segment Not Found
    Error --> SnapshotMode: Trigger Reset

    state SnapshotMode {
        [*] --> ClearBuffers
        ClearBuffers --> Backfill: Select * FROM Table
        Backfill --> Emitting: Transform to Events
        Emitting --> Backfill: Next Page
        Backfill --> [*]: EOF
    }

    SnapshotMode --> Streaming: Resume (Now)
```

**Protocolo de Backfill (Zero Downtime):**

1. **Flush:** Descarta buffers de eventos pendentes para evitar duplicação ou desordem.
2. **Snapshot Paginado:** Executa `SELECT * FROM table ORDER BY PK` em chunks (ex: 1000 linhas).
3. **Event Marking:** Emite eventos com header metadata `is_snapshot: true`.
   - Permite que consumidores (Sidecars) optem por _Bulk Import_ (mais rápido) em vez de aplicar row-by-row.
4. **Cutover:** Ao fim do scan, o Streamer muda para modo CDC capturando mudanças a partir do `timestamp` atual (Now).

---

### 7.4 Upstream Replication (Regional -> Global)

O fluxo crítico de **Data Safety**. Garante que transações nascidas no Stamp (Regional) sejam salvas no Data Lake (Global) antes da destruição do Stamp.

> **Diferença Chave:** Aqui, cada Stamp possui seu **próprio** Streamer Local.

```mermaid
sequenceDiagram
    participant Huginn as "Regional App"
    participant DB as "Regional Store"
    participant Streamer as "Regional Streamer"
    participant Rabbit as "Global RabbitMQ"
    participant Forseti as "Global Forseti (Ledger)"

    Huginn->>DB: COMMIT Transaction (Auth)

    Note over DB, Streamer: CDC Capture
    DB->>Streamer: WAL Entry (New Sale)

    Streamer->>Rabbit: Publish (Topic="taxes.collected")

    Note over Rabbit, Forseti: Global Ingestion
    Rabbit->>Forseti: Consume
    Forseti->>Forseti: Update Ledger
```

**Regra de Drenagem (Safety Lock):**
O Sindri monitora a métrica `streamer_replication_lag`. Um Stamp só pode ser destruído se `lag < 500ms` por uma janela contínua de 1 minuto (Near-Zero Data Loss).

#### 7.4.1 Mecânica Detalhada (Deep Dive)

**1. O Gatilho (Trigger): CDC Polling**
O processo de replicação não é mágico, é baseado na leitura contínua do WAL:

- **API:** `GetChanges(StreamID, TabletID, Term, Index)`.
- **Frequência:** O Streamer realiza polling a cada **250ms** perguntando "Tem algo novo desde o checkpoint X?".
- **Garantia:** O YugabyteDB garante a entrega ordenada de eventos por Primary Key.

**2. A Métrica (Lag Calculation)**
Como sabemos se é seguro desligar o Stamp?

- **Fórmula:** `Replication Lag = Now() - EventTimestamp`.
- **Exemplo:** Se o relógio marca 14:05:10 e o Streamer acabou de processar um evento que ocorreu no banco às 14:05:00, o **Lag é de 10 segundos**.
- **Segurança:** O Sindri considera `Safe to Drain` apenas quando `Lag < 500ms` por uma janela contínua de 1 minuto.

**3. Caminho da Observabilidade**
Onde o Sindri lê essa informação?
`Streamer (Pod) -> /metrics -> Prometheus (Regional) -> Thanos Sidecar -> Thanos Global Query -> Sindri Controller`.
