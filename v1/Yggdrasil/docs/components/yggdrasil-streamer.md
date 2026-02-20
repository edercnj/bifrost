---
id: yggdrasil-streamer
title: Yggdrasil Streamer (CDC Engine)
type: Component-Architecture
version: 1.0.0
tech_stack: ["Java 21", "Quarkus 3.x", "Debezium Engine", "Protobuf", "RabbitMQ"]
domain: Data-Plane
owners: ["Bifrost Data Platform Team"]
status: Draft
---

## 🌊 Yggdrasil Streamer

**Tipo:** Infrastructure Service / Cryptographic Prover
**Responsabilidade:** Capturar mudanças, consultar o Ledger para obter **Merkle
Paths** e propagar **Envelopes Assinados**.

---

## 1. Visão Geral

O **Yggdrasil Streamer** não é mais apenas um replicador; ele é o **Provedor de
Integridade** da rede. Ele conecta o mundo auditável (Ledger) ao mundo
distribuído (Data Plane).

> **Filosofia:** "O Streamer é o carteiro da prova." Ele não gera a verdade,
> apenas transporta a evidência criptográfica (Inclusion Proof) do Ledger até o
> Sidecar.

## 2. Arquitetura Interna

O Streamer roda como um **Deployment Kubernetes** dedicado no `Stamp-MGMT`,
colocalizado com o cluster global de banco de dados.

```mermaid
flowchart LR
    subgraph Trust_Core ["Trust Core"]
        Ledger[("immuDB (Ledger)")]
        WorldState[("YugabyteDB")]
    end

    subgraph Streamer ["Yggdrasil Streamer (Prover)"]
        Reader["CDC Reader"]
        MerkleGen["Merkle Generator"]
        Signer["Event Signer"]
    end

    subgraph Bus ["Internal Data Bus (RabbitMQ)"]
        Exchange["Exchange: yggdrasil.replication.signed"]
    end

    Ledger -- "Tx + Hash" --> Reader
    Reader -- "Raw Change" --> MerkleGen
    MerkleGen -- "Attach Proof" --> Signer
    WorldState -.->|Enrichment| Signer
    Signer -->Exchange
```

### 2.1 Pipeline de Processamento

1. **Capture:** Leitura do WAL do YugabyteDB ou Follower do immuDB.
2. **Oracle Request (The Heavy Lift):**
   - Para toda transação detectada `TxID`, o Streamer consulta o Ledger:
     `GetInclusionProof(TxID)`.
   - O Ledger retorna o `MerklePath` (ex: 20 hashes irmãos).
3. **Envelope Construction:** Empacota `{Data, MerklePath, GlobalRoot,
   ProducerSignature}`.
4. **Publish:** Envia para o RabbitMQ no formato
   `application/vnd.yggdrasil.verifiable+proto`.

## 3. Topologia do RabbitMQ (Internal Bus)

O RabbitMQ aqui não é um "Message Broker de Aplicação", mas sim uma extensão do
Storage.

| Componente   | Nome                           | Tipo     | Propósito                                                                |
| :----------- | :----------------------------- | :------- | :----------------------------------------------------------------------- |
| **VHost**    | `/yggdrasil-internal`          | -        | Isolamento total de aplicações de negócio.                               |
| **User**     | `yggdrasil-core`               | -        | Acesso privilegiado apenas para componentes de infra (Streamer/Sidecar). |
| **Exchange** | `yggdrasil.replication.fanout` | `fanout` | Broadcast para todos os Stamps conectados.                               |
| **Exchange** | `yggdrasil.replication.direct` | `direct` | Roteamento ponto-a-ponto para Full Sync (Re-homing).                     |

### 3.1 Garantias de Entrega

- **At-Least-Once:** O Streamer mantém o offset (LSN) do WAL. Só comita o avanço
  do offset após receber o `Publisher Confirm` do RabbitMQ.
- **Idempotência:** Os consumidores (Sidecars) devem ser idempotentes, pois
  podem receber o mesmo evento duplicado em caso de falha de rede.

## 4. Estratégia de Re-homing (Streamer View)

Quando um **Update de Escopo** ocorre (ex: `UPDATE merchants SET scope =
['StampB']`):

1. O Streamer detecta que a coluna `scope` mudou.
2. Ele gera um evento especial `ReplicationControl`.
3. **Payload:** Contém o estado _completo_ da linha (Snapshot) para permitir que
   o Stamp B (novo dono) faça a carga inicial (Bootstrap) sem precisar consultar
   o Global novamente.

## 5. Resiliência e Recuperação (Failure Handling)

O mecanismo de CDC é desenhado para ser resiliente a falhas de processo, rede e
armazenamento (Zero Data Loss).

### 5.1 Mecanismo de Checkpoint (Offset) com SiP

O Streamer implementa o padrão **Stand-in Processing (SiP)** para garantir a
persistência do **Log Sequence Number (LSN)** mesmo se o banco de controle
estiver instável.

1. **Primary Path:** Tenta commitar o LSN na tabela
   `yggdrasil_control.streamer_offsets`.
2. **SiP Fallback (Local):** Se o banco falhar (Timeout/Unavailable), grava o
   LSN em disco criptografado (`/var/lib/yggdrasil/sip/offsets/lsn.bin`).
3. **Crash Recovery:** Ao reiniciar, o Streamer compara o LSN do Banco vs LSN
   Local e **sempre escolhe o maior (mais recente)** para retomar a leitura do
   WAL.

> **Robustez:** Isso impede que uma falha momentânea de escrita no banco cause
> um "Restart Loop" ou reprocessamento desnecessário de eventos já propagados.

### 5.2 Expiração de Log e Snapshotting (The Nuclear Option)

Se o Streamer ficar indisponível por tempo superior à retenção CONFIGURADA do
WAL (ex: > 7 dias), o offset antigo se torna inválido.

- **Detecção:** O YugabyteDB retorna erro `WAL_SEGMENT_NOT_FOUND`.
- **Ação (Snapshot Mode):** O Streamer entra em modo de recuperação automática
  (Bootstrap).
  1. Limpa os buffers internos.
  2. Executa um `SELECT *` paginado nas tabelas (Backfill).
  3. Emite eventos de `Upsert` para todo o dataset.
  4. Ao terminar, transiciona para o streaming do "agora".
- **Garantia:** Isso assegura que mesmo em desastres totais, o sistema converge
  para a consistência correta.

### 5.3 Backpressure (Proteção)

Se o RabbitMQ cair ou ficar lento ("Entupido"):

1. O Streamer PAUSA a leitura do WAL (para não estourar memória).
2. O débito técnico acumula no disco do YugabyteDB (WAL Retention).
3. Quando o RabbitMQ volta, o Streamer processa o atraso (Catch-up) na
   velocidade máxima da rede.

## 6. Observabilidade

Exporta métricas críticas para monitorar a saúde da replicação global.

| Métrica                         | Tipo    | Descrição                                                     | Alerta (CRÍTICO) |
| :------------------------------ | :------ | :------------------------------------------------------------ | :--------------- |
| `streamer_replication_lag_ms`   | Gauge   | Diferença de tempo entre Commit no DB e Publicação no Rabbit. | > 2000ms         |
| `streamer_wal_offset_lag`       | Gauge   | Quantidade de bytes de WAL atrasados.                         | > 100MB          |
| `rabbitmq_publish_errors_total` | Counter | Falhas ao postar na fila (Nacks).                             | Rate > 0         |

---

## 7. Fluxos de Dados (Lifecycle)

Abaixo detalhamos os fluxos críticos, integrando a lógica de resiliência (SiP) e
recuperação.

### 7.1 Inception (Placement Inicial)

O loop de replicação assíncrona com confirmação de progresso (Checkpoint).

```mermaid
sequenceDiagram
    participant Controller
    participant Ledger as immuDB
    participant Streamer
    participant Rabbit as RabbitMQ
    participant SidecarA as Sidecar (verifier)

    Controller->>Ledger: INSERT Merchant (SafeWrite)
    Ledger-->>Controller: TxHeader (ID: 100, Hash: 0xABC...)

    Note over Ledger, Streamer: Proof Generation
    Ledger->>Streamer: Stream Tx (100)
    Streamer->>Ledger: GetInclusionProof(Tx=100)
    Ledger-->>Streamer: MerklePath[...]

    Streamer->>Rabbit: Publish (Payload + Proof)
    Rabbit-->>SidecarA: Deliver

    Note over SidecarA: Verification
    SidecarA->>SidecarA: Verify(Hash(Msg), Proof, KnownRoot)
    SidecarA->>LocalDB: Apply (Trusted)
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

1. **Dual Read:** O processo lê simultaneamente o `streamer_offsets` (DB) e o
   arquivo `lsn.bin` (PVC).
2. **Resolution:** Aplica a regra `START_LSN = MAX(DB.LSN, PVC.LSN)`.
   - Isso protege contra "voltar no tempo" se o DB não tiver gravado o último
     checkpoint mas o SiP local tiver.
3. **Self-Repair:** Se `PVC > DB`, o Streamer atualiza a tabela do DB
   imediatamente para sincronizar o estado antes de iniciar.

### 7.3 Disaster Recovery (Snapshot Mode)

O "Botão Nuclear" para quando o histórico de logs é perdido (Retention
Exceeded).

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

1. **Flush:** Descarta buffers de eventos pendentes para evitar duplicação ou
   desordem.
2. **Snapshot Paginado:** Executa `SELECT * FROM table ORDER BY PK` em chunks
   (ex: 1000 linhas).
3. **Event Marking:** Emite eventos com header metadata `is_snapshot: true`.
   - Permite que consumidores (Sidecars) optem por _Bulk Import_ (mais rápido)
     em vez de aplicar row-by-row.
4. **Cutover:** Ao fim do scan, o Streamer muda para modo CDC capturando
   mudanças a partir do `timestamp` atual (Now).

---

### 7.4 Upstream Replication (Regional -> Global)

O fluxo crítico de **Data Safety**. Garante que transações nascidas no Stamp
(Regional) sejam salvas no Data Lake (Global) antes da destruição do Stamp.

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
O Sindri monitora a métrica `streamer_replication_lag`. Um Stamp só pode ser
destruído se `lag < 500ms` por uma janela contínua de 1 minuto (Near-Zero Data
Loss).

#### 7.4.1 Mecânica Detalhada (Deep Dive)

**1. O Gatilho (Trigger): CDC Polling**
O processo de replicação não é mágico, é baseado na leitura contínua do WAL:

- **API:** `GetChanges(StreamID, TabletID, Term, Index)`.
- **Frequência:** O Streamer realiza polling a cada **250ms** perguntando "Tem
  algo novo desde o checkpoint X?".
- **Garantia:** O YugabyteDB garante a entrega ordenada de eventos por Primary
  Key.

**2. A Métrica (Lag Calculation)**
Como sabemos se é seguro desligar o Stamp?

- **Fórmula:** `Replication Lag = Now() - EventTimestamp`.
- **Exemplo:** Se o relógio marca 14:05:10 e o Streamer acabou de processar um
  evento que ocorreu no banco às 14:05:00, o **Lag é de 10 segundos**.
- **Segurança:** O Sindri considera `Safe to Drain` apenas quando `Lag < 500ms`
  por uma janela contínua de 1 minuto.

**3. Caminho da Observabilidade**
Onde o Sindri lê essa informação?

## 8. Estrutura do Payload (Protocol Buffers)

O contrato de dados mudou para suportar a verificação na ponta.

```protobuf
// Assinatura de um evento com prova de inclusão em uma árvore de Merkle.
//
// Regras de verificação na ponta:
// 1. Calcular tx_hash := SHA-256(payload_serializado).
// 2. A partir de tx_hash, iterar sobre merkle_path do nível da folha até a raiz.
//    Em cada nível, combinar o hash atual com o hash irmão usando SHA-256
//    (concatenando na ordem correta esquerda+direita, ver comentários abaixo).
// 3. Ao final, o hash reconstruído deve ser exatamente igual a global_root_hash.
// 4. leaf_index é zero-based e identifica a posição da folha no nível base da árvore.
//
// Observações:
// - Todos os hashes (tx_hash, merkle_path, global_root_hash) utilizam SHA-256.
// - merkle_path é ordenado da folha para a raiz (primeiro irmão mais próximo da folha).
// - Em cada nível, se o bit correspondente em leaf_index for 0, o hash atual está à
//   esquerda e o irmão em merkle_path está à direita; se for 1, o irmão está à
//   esquerda e o hash atual à direita.
message SignedEnvelope {
    // metadados do bloco
    uint64 block_height = 1;
    // Hash da raiz da árvore de Merkle do bloco. Algoritmo: SHA-256.
    bytes global_root_hash = 2; // SHA-256
    // Assinatura do Controller sobre o global_root_hash (e demais metadados definidos no protocolo).
    bytes producer_signature = 3; // Assinatura do Controller sobre o Root

    // prova de inclusão
    // Hash da folha correspondente a este payload: SHA-256(payload serializado).
    bytes tx_hash = 4;
    // Caminho de Merkle, ordenado da folha até a raiz.
    // Cada entrada é o hash irmão em cada nível, usado para recompor o global_root_hash.
    // A ordem de concatenação (esquerda/direita) em cada nível é determinada por leaf_index
    // conforme descrito acima.
    repeated bytes merkle_path = 5; // Lista de hashes irmãos para recriar o Root
    // Índice da folha na árvore (zero-based) no nível base da árvore de Merkle.
    uint32 leaf_index = 6;

    // dado real
    // Payload bruto do evento (Merchant, Shard, etc.) do qual tx_hash é derivado.
    bytes payload = 7; // Merchant, Shard, etc.
}
```

> **Nota:** O Sidecar recusa qualquer mensagem que não consiga reconstruir o
> `global_root_hash` usando `payload` + `merkle_path`.
