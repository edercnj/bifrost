---
id: forseti-financial-settlement
title: Forseti
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["bifrost-v3.0", "huginn-v3.0", "vanir-v3.0", "yggdrasil-v3.0"]
tech_stack:
  [
    "Java 21",
    "Quarkus 3.17.2",
    "YugabyteDB 2.20.2",
    "RabbitMQ 3.13.6",
    "gRPC 1.60.0",
    "Protobuf",
    "CNAB 240/400",
    "ISO 20022",
  ]
domain: Data-Plane
owners: ["Bifrost Finance Team"]
status: Final
---

# ⚖️ Forseti

**Tipo:** Documento de Arquitetura de Componente (CAD)
**Versão:** 3.0.0 (Bifrost Chain Architecture)
**Status:** Final

> **"The God of Justice and Reconciliation"** — Na mitologia nórdica, Forseti é
> o deus da justiça, da verdade e da reconciliação. Ele preside o salão Glitnir,
> onde resolve disputas de forma justa. Analogamente, este componente garante
> que "o que foi vendido" (Huginn) bata com "o que será pago" (Settlement),
> reconciliando todas as partes do fluxo financeiro.

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                             |
| :----- | :--------- | :-------------------- | :------------------------------------------------------------------------------------ |
| 3.1.0  | 2026-02-06 | Technical Writer (AI) | Refatoração estrutural, inclusão de diagramas C4 e de fluxo.                          |
| 3.0.0  | 2026-01-09 | Technical Writer (AI) | Expansão completa seguindo Golden Template. Todas as seções obrigatórias adicionadas. |
| 2.0.0  | 2025-11-28 | Bifrost Architect     | Migração para double-entry bookkeeping.                                               |
| 1.0.0  | 2025-11-20 | Bifrost Architect     | Versão inicial como scheduler simples.                                                |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                    | Definição                                                                                                                     |
| :----------------------- | :---------------------------------------------------------------------------------------------------------------------------- |
| **Forseti**              | O "Juiz". Motor de liquidação financeira responsável por consolidar vendas, aplicar taxas e gerar a agenda de recebíveis.     |
| **MDR**                  | **Merchant Discount Rate**. Taxa percentual cobrada do lojista sobre cada transação.                                          |
| **Agenda de Recebíveis** | Cronograma de valores a receber pelo lojista, com datas de pagamento futuras.                                                 |
| **D+N**                  | Prazo de liquidação. D+1 = pagamento no dia seguinte; D+30 = pagamento em 30 dias.                                            |
| **Double-Entry**         | Sistema contábil onde toda transação tem débitos e créditos iguais. Garante integridade.                                      |
| **Ledger**               | Livro-razão. Registro permanente e imutável de todas as transações financeiras.                                               |
| **Posting**              | Lançamento contábil individual (débito ou crédito) em uma conta específica.                                                   |
| **Clearing**             | Processo de compensação onde a bandeira confirma que a transação deve ser liquidada.                                          |
| **Settlement**           | Efetivação do pagamento — transferência de fundos do adquirente para o lojista.                                               |
| **Reconciliation**       | Processo de verificação que confirma que registros internos batem com externos (banco, bandeira).                             |
| **CNAB**                 | **Centro Nacional de Automação Bancária**. Padrão brasileiro para arquivos de remessa/retorno bancário (240 ou 400 posições). |
| **IPM / BaseII**         | Arquivos de clearing da Mastercard (IPM) e Visa (BaseII).                                                                     |
| **Fee Profile**          | Configuração de taxas aplicáveis a um lojista, definida por MCC, bandeira e tipo de produto.                                  |
| **Payable**              | Valor a ser pago ao lojista em uma data específica.                                                                           |
| **CIP**                  | **Câmara Interbancária de Pagamentos**. Infraestrutura de pagamentos do sistema financeiro brasileiro.                        |
| **Antecipação**          | Operação onde o lojista recebe antes do prazo normal em troca de um desconto.                                                 |
| **Chargeback**           | Contestação de transação pelo portador do cartão, resultando em estorno.                                                      |
| **Interchange**          | Taxa paga pelo adquirente ao emissor do cartão.                                                                               |
| **Gross Amount**         | Valor bruto da transação antes de taxas.                                                                                      |
| **Net Amount**           | Valor líquido após dedução de taxas (MDR, interchange).                                                                       |

---

## 1. Sumário Executivo

O **Forseti** é o **Financial Settlement Engine** do Bifrost, responsável por
transformar autorizações em dinheiro real. Ele opera **fora do caminho crítico**
(hot path), processando eventos de forma assíncrona para garantir que o fluxo
transacional não seja impactado por operações de cálculo pesadas.

### 1.1 Problema Resolvido

O Forseti resolve três problemas críticos:

1. **Isolamento do Hot Path:** Cálculos de taxa, agendamento e reconciliação são
   pesados. Se feitos inline na autorização, adicionariam latência inaceitável.

2. **Integridade Financeira:** Sistemas de pagamento precisam de garantias
   contábeis fortes. O Forseti implementa double-entry bookkeeping onde toda
   transação deve ter débitos = créditos.

3. **Compliance e Auditoria:** Reguladores exigem rastros completos de como
   valores foram calculados. O ledger imutável do Forseti fornece essa
   auditoria.

### 1.2 Responsabilidades Principais

| Capacidade              | Descrição                                                                        |
| :---------------------- | :------------------------------------------------------------------------------- |
| **Ingestão de Vendas**  | Consumir eventos do Huginn (autorizações, capturas, estornos) via CDC/streaming. |
| **Cálculo de Taxas**    | Aplicar MDR, interchange, taxas por bandeira conforme Fee Profile do lojista.    |
| **Agendamento (D+N)**   | Determinar data de pagamento conforme regras contratuais.                        |
| **Gestão da Agenda**    | Manter a visão consolidada de recebíveis por lojista/data.                       |
| **Clearing Processing** | Processar arquivos de clearing das bandeiras (IPM, BaseII).                      |
| **Reconciliação**       | Comparar registros internos vs externos, identificar discrepâncias.              |
| **Liquidação (Payout)** | Gerar arquivos CNAB para pagamento aos lojistas.                                 |
| **Antecipação**         | Processar solicitações de antecipação com cálculo de desconto.                   |

### 1.3 Posicionamento Arquitetural

```
┌─────────────────────────────────────────────────────────────────────┐
│                          HOT PATH (< 100ms)                         │
│  ┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐          │
│  │ Muninn  │───▶│ Huginn  │───▶│ Acquirer│───▶│ Response│          │
│  └─────────┘    └────┬────┘    └─────────┘    └─────────┘          │
│                      │                                              │
│                      ▼ Event                                        │
├─────────────────────────────────────────────────────────────────────┤
│                         WARM PATH (seconds)                         │
│                 ┌─────────────────────────────┐                     │
│                 │         FORSETI             │                     │
│                 │  ┌─────────┐ ┌───────────┐  │                     │
│                 │  │ Ingest  │ │ Calculate │  │                     │
│                 │  └────┬────┘ └─────┬─────┘  │                     │
│                 │       ▼            ▼        │                     │
│                 │  ┌─────────────────────┐    │                     │
│                 │  │      LEDGER         │    │                     │
│                 │  └─────────────────────┘    │                     │
│                 └─────────────────────────────┘                     │
├─────────────────────────────────────────────────────────────────────┤
│                         COLD PATH (hours/days)                      │
│  ┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐          │
│  │Clearing │───▶│ Recon   │───▶│ Payout  │───▶│  Bank   │          │
│  └─────────┘    └─────────┘    └─────────┘    └─────────┘          │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 2. Stack Tecnológico

| Domínio       | Componente          | Tecnologia             | Justificativa                                          |
| :------------ | :------------------ | :--------------------- | :----------------------------------------------------- |
| **Core**      | `forseti-worker`    | **Java 21 / Quarkus**  | Alta performance para processamento de eventos.        |
| **Ledger**    | `forseti-ledger`    | **Java 21 / Quarkus**  | Motor de double-entry bookkeeping.                     |
| **Gateway**   | `forseti-api`       | **Java 21 / Quarkus**  | API para backoffice e consultas.                       |
| **Data**      | `yggdrasil-sidecar` | **Java 21 / Quarkus**  | Acesso padronizado ao banco.                           |
| **Storage**   | `YugabyteDB`        | **Distributed SQL**    | Banco transacional com suporte a SERIALIZABLE.         |
| **Messaging** | `RabbitMQ`          | **AMQP 0-9-1**         | Ingestão de eventos do Huginn.                         |
| **Files**     | `MinIO`             | **S3-Compatible**      | Armazenamento de arquivos de clearing e remessa.       |
| **Precision** | `BIGINT`            | **Centavos/Milésimos** | Evitar erros de ponto flutuante em valores monetários. |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

1. **Double-Entry Bookkeeping :** Toda transação financeira gera lançamentos
   contábeis balanceados (débito = crédito). Isso garante que o sistema seja
   matematicamente consistente e auditável.

2. **Immutable Ledger :** O ledger é append-only. Correções são feitas via
   transações de ajuste, nunca por UPDATE/DELETE. Isso garante trilha de
   auditoria completa.

3. **Event Sourcing for Ingest :** Eventos do Huginn são a fonte de verdade. O
   Forseti reconstrói estado a partir desses eventos, permitindo replay e
   reconciliação.

4. **Separation of Hot/Warm/Cold :** O processamento é claramente separado por
   latência:
   - Hot Path (Huginn): < 100ms
   - Warm Path (Forseti Ingest): segundos
   - Cold Path (Clearing/Payout): horas/dias

### 3.2 Visão C4 (Contexto)

```mermaid
C4Context
    title Diagrama de Contexto - Forseti Financial Settlement

    Person(finance, "Finance Team", "Gestão de recebíveis e conciliação")
    Person(merchant, "Lojista", "Consulta agenda de recebíveis")
    Person(ops, "Operations", "Monitoramento de liquidação")

    System_Boundary(bifrost, "Bifrost Platform") {
        System(forseti, "Forseti", "Financial Settlement Engine")
        System(huginn, "Huginn", "Transaction Authorizer")
        System(vanir, "Vanir", "Master Data Hub")
    }

    System_Ext(schemes, "Card Schemes", "Visa, Mastercard")
    System_Ext(banks, "Bancos / CIP", "Sistema financeiro")
    System_Ext(backoffice, "Backoffice Portal", "Interface de gestão")

    Rel(huginn, forseti, "Eventos de transação", "CDC/RabbitMQ")
    Rel(vanir, forseti, "Dados de lojista/taxas", "gRPC")
    Rel(schemes, forseti, "Arquivos Clearing", "SFTP")
    Rel(forseti, banks, "Arquivos Remessa", "CNAB/API")

    Rel(finance, backoffice, "Gestão financeira")
    Rel(merchant, backoffice, "Consulta recebíveis")
    Rel(ops, backoffice, "Monitoramento")
    Rel(backoffice, forseti, "Queries/Reports", "gRPC/REST")
```

### 3.3 Modelo de Dados (Ledger)

```mermaid
erDiagram
    LEDGER_ACCOUNT ||--o{ LEDGER_POSTING : "has"
    LEDGER_TRANSACTION ||--o{ LEDGER_POSTING : "contains"

    LEDGER_ACCOUNT {
        uuid account_id PK
        string account_code UK "1.1.001"
        string name
        enum type "ASSET, LIABILITY, EQUITY, REVENUE, EXPENSE"
        uuid parent_id FK
        boolean is_leaf
        timestamp created_at
    }

    LEDGER_TRANSACTION {
        uuid transaction_id PK
        string idempotency_key UK
        enum type "CAPTURE, FEE, ADJUSTMENT, PAYOUT, CHARGEBACK"
        uuid source_event_id
        string description
        timestamp effective_date
        timestamp created_at
        string created_by
    }

    LEDGER_POSTING {
        uuid posting_id PK
        uuid transaction_id FK
        uuid account_id FK
        bigint amount "Centavos (signed)"
        enum side "DEBIT, CREDIT"
        string currency "BRL"
        timestamp created_at
    }

    SETTLEMENT_ENTRY {
        uuid entry_id PK
        uuid merchant_id FK
        date payable_date
        bigint gross_amount
        bigint fee_amount
        bigint net_amount
        enum status "PENDING, CONFIRMED, PAID, CANCELLED"
        uuid clearing_batch_id FK
        timestamp created_at
    }

    FEE_PROFILE {
        uuid profile_id PK
        uuid merchant_id FK
        string mcc
        string scheme
        decimal mdr_rate
        int settlement_days
        timestamp valid_from
        timestamp valid_until
    }

    CLEARING_BATCH {
        uuid batch_id PK
        string scheme
        string file_name
        date clearing_date
        bigint total_amount
        int transaction_count
        enum status "RECEIVED, PROCESSING, MATCHED, ERROR"
        timestamp received_at
    }
```

### 3.4 Diagrama de Containers (Visão Interna)

Detalhe da composição interna do Forseti e suas interações com a infraestrutura.

```mermaid
C4Container
    title Diagrama de Container - Forseti Financial Settlement

    System_Boundary(forseti_boundary, "Forseti System") {
        Container(api, "Forseti API", "Java 21 / Quarkus", "Provê endpoints para Backoffice e consulta de extratos.")
        Container(worker, "Forseti Worker", "Java 21 / Quarkus", "Processa ingestão de eventos, cálculos de taxas e arquivos de clearing.")
        Container(ledger, "Forseti Ledger", "Java 21 / Quarkus", "Componente isolado responsável pela integridade contábil (Double-Entry).")
        Container(scheduler, "Forseti Scheduler", "Java 21 / Quarkus", "Dispara Jobs de fechamento de dia e geração de arquivos de remessa.")
    }

    ContainerDb(db, "YugabyteDB", "Distributed SQL", "Armazena transações, contas do ledger e agenda de recebíveis.")
    ContainerQueue(queue, "RabbitMQ", "AMQP 0-9-1", "Filas de eventos transacionais vindos do Huginn.")
    Container(minio, "MinIO Global", "S3 Protocol", "Armazena arquivos brutos (CNAB/IPM) para processamento.")

    Rel(api, db, "Leitura (Read Replica)", "JDBC")
    Rel(worker, queue, "Consome: authorization.created", "AMQP")
    Rel(worker, ledger, "Solicita Posting", "gRPC")
    Rel(ledger, db, "Grava Transações (Serializable)", "JDBC")
    Rel(worker, minio, "Lê/Escreve Arquivos", "HTTP/S3")
    Rel(scheduler, worker, "Trigger Batch", "gRPC")
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Ciclo de Vida do Recebível

```mermaid
stateDiagram-v2
    [*] --> Authorized: Huginn Event
    Authorized --> Captured: Capture Confirmed
    Captured --> Rated: MDR Applied
    Rated --> Scheduled: D+N Calculated
    Scheduled --> Cleared: Clearing Match
    Cleared --> ReadyToPay: Payout Generated
    ReadyToPay --> Paid: Bank Confirmation
    Paid --> [*]: Settled

    Authorized --> Voided: Void Event
    Captured --> Refunded: Refund Event
    Cleared --> Disputed: Chargeback
    Disputed --> Resolved: Resolution
    Resolved --> Paid: Won
    Resolved --> WrittenOff: Lost

    Voided --> [*]
    Refunded --> [*]
    WrittenOff --> [*]
```

### 4.2 Ingestão e Cálculo de Taxas

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "🐦 Huginn"
    participant Queue as "📬 RabbitMQ"
    participant Worker as "⚖️ Forseti Worker"
    participant Vanir as "👁 Vanir"
    participant Ledger as "📒 Ledger"

    Huginn->>Queue: Publish(TransactionCaptured)

    Queue->>Worker: Consume(TransactionCaptured)
    activate Worker

    Worker->>Worker: Deduplicate(idempotency_key)

    Worker->>Vanir: GetFeeProfile(merchant_id, mcc, scheme)
    Vanir-->>Worker: FeeProfile {mdr: 2.5%, d+30}

    Worker->>Worker: Calculate(gross=100.00, mdr=2.5%)

    Note over Worker, Ledger: Double-Entry Posting

    Worker->>Ledger: CreateTransaction(CAPTURE)
    Worker->>Ledger: Post(DEBIT, Receivables, 100.00)
    Worker->>Ledger: Post(CREDIT, MerchantPayable, 100.00)

    Worker->>Ledger: CreateTransaction(FEE)
    Worker->>Ledger: Post(DEBIT, MerchantPayable, 2.50)
    Worker->>Ledger: Post(CREDIT, MDRRevenue, 2.50)

    Worker->>Ledger: CreateSettlementEntry(net=97.50, date=D+30)

    deactivate Worker
```

### 4.3 Fluxo de Antecipação de Recebíveis

Processo onde o Lojista solicita o recebimento antecipado de valores futuros
mediante taxa de desconto.

```mermaid
sequenceDiagram
    autonumber
    participant Portal as "Backoffice / App"
    participant API as "Forseti API"
    participant Worker as "Forseti Worker"
    participant Ledger as "Forseti Ledger"
    participant DB as "Agenda (DB)"

    Note over Portal, DB: 1. Simulação
    Portal->>API: SimulateAnticipation(merchant_id, amount)
    API->>DB: Query Available Receivables (Filters)
    DB-->>API: List<SettlementEntry>
    API->>API: Calculate Discount (Fee Profile)
    API-->>Portal: Simulation Offer (Net Amount, Cost)

    Note over Portal, DB: 2. Contratação
    Portal->>API: ConfirmAnticipation(offer_id)
    API->>Worker: Publish Command (Anticipate)
    Worker->>Ledger: Create Transaction (TYPE=ANTICIPATION)

    par Double Entry
        Ledger->>DB: Debit: AR_MERCHANT_FUTURE
        Ledger->>DB: Credit: AR_MERCHANT_CURRENT
        Ledger->>DB: Credit: REVENUE_ANTICIPATION_FEE
    end

    Worker->>DB: Update SettlementEntry (New Date = D+0)
    Worker-->>Portal: Success Notification
```

### 4.4 Fluxo de Chargeback (Disputa)

Tratamento de contestações enviadas pelas bandeiras via arquivos de Clearing.

```mermaid
sequenceDiagram
    autonumber
    participant Scheme as "Bandeira (File)"
    participant Worker as "Forseti Worker"
    participant Ledger as "Forseti Ledger"
    participant Payable as "Settlement Entry"

    Scheme->>Worker: Ingest Clearing File (Reason 45/Dispute)
    Worker->>Worker: Parse & Identify Transaction

    alt Saldo Disponível?
        Worker->>Ledger: Create Transaction (TYPE=CHARGEBACK)
        Ledger->>Payable: Update Status = DISPUTED
        Ledger->>Payable: Block Payment (Hold)
    else Sem Saldo
        Worker->>Ledger: Create Debt (Liability)
    end

    Worker->>Worker: Notify Merchant (Webhook/Email)

    opt Representação (Defesa)
        Worker->>Scheme: Send Evidence Package
    end

    alt Ganhou Disputa
        Worker->>Payable: Release Hold
    else Perdeu Disputa
        Worker->>Ledger: Write-off (Confirm Debt)
    end
```

### 4.5 Fluxo de Reconciliação Diária

Processo batch que garante a integridade entre o mundo interno (Bifrost) e
externo (Bancos/Adquirentes).

```mermaid
flowchart TD
    Start((Início)) --> GetInternal["Busca Registros Internos<br/>(Ledger/Journal)"]
    Start --> GetExternal["Busca Extratos Externos<br/>(CNAB/API Bancária)"]

    GetInternal --> Match{"Comparação<br/>(Key: TxID/Amount/Date)"}
    GetExternal --> Match

    Match -- "Match Perfeito" --> MarkReconciled[Marca como: RECONCILED]
    Match -- "Diferença Valor" --> DivergenceQueue[Fila de Divergência]
    Match -- "Não encontrado Ext." --> PendingBank[Aguardando Banco]
    Match -- "Não encontrado Int." --> MissingTx[Transação Fantasma]

    DivergenceQueue --> ManualReview[Análise Humana]
    MissingTx --> AutoInvestigate["Investigação Automática<br/>Check Logs/Huginn"]

    MarkReconciled --> End((Fim))
```

### 4.3 Processamento de Clearing

```mermaid
sequenceDiagram
    autonumber
    participant SFTP as "📁 Scheme SFTP"
    participant Ingester as "⚖️ Clearing Ingester"
    participant DB as "🐘 Database"
    participant Matcher as "⚖️ Matcher"
    participant Alert as "🔔 Alerting"

    SFTP->>Ingester: New File (IPM/BaseII)
    Ingester->>Ingester: Parse & Validate

    Ingester->>DB: Insert ClearingBatch
    Ingester->>DB: Insert ClearingRecords

    loop Each Record
        Matcher->>DB: Find Matching Transaction
        alt Match Found
            Matcher->>DB: Update SettlementEntry(status=CLEARED)
        else No Match
            Matcher->>DB: Create Exception(UNMATCHED)
            Matcher->>Alert: Notify(UnmatchedClearing)
        end
    end

    Matcher->>DB: Update ClearingBatch(status=MATCHED)
```

### 4.4 Geração de Payout (CNAB)

```mermaid
sequenceDiagram
    autonumber
    participant Scheduler as "⏰ Scheduler"
    participant Forseti as "⚖️ Forseti"
    participant Ledger as "📒 Ledger"
    participant MinIO as "📁 MinIO"
    participant Bank as "🏦 Bank API"

    Scheduler->>Forseti: TriggerPayoutGeneration(date=today)
    activate Forseti

    Forseti->>Ledger: GetPayableEntries(date=today, status=CLEARED)
    Ledger-->>Forseti: Entries[]

    Forseti->>Forseti: GroupByBank(Entries)

    loop Each Bank
        Forseti->>Forseti: GenerateCNAB(entries)
        Forseti->>MinIO: Store(cnab_file)

        alt API Banking
            Forseti->>Bank: SubmitPayment(API)
            Bank-->>Forseti: PaymentID
        else File-Based
            Forseti->>Bank: UploadCNAB(SFTP)
        end

        Forseti->>Ledger: CreateTransaction(PAYOUT)
        Forseti->>Ledger: Post(DEBIT, MerchantPayable, amount)
        Forseti->>Ledger: Post(CREDIT, BankSettlement, amount)
    end

    deactivate Forseti
```

---

## 5. Resiliência e Continuidade

### 5.1 Idempotência

| Operação              | Chave de Idempotência        | Comportamento                     |
| :-------------------- | :--------------------------- | :-------------------------------- |
| Ingestão de transação | `huginn_event_id`            | Ignora duplicata, retorna sucesso |
| Aplicação de taxa     | `transaction_id + fee_type`  | Ignora se já aplicada             |
| Clearing match        | `clearing_record_id`         | Ignora se já matchado             |
| Payout                | `settlement_entry_id + date` | Ignora se já incluído em remessa  |

### 5.2 Retry e Dead Letter

```mermaid
flowchart LR
    subgraph Normal Flow
        Queue[RabbitMQ Queue]
        Worker[Forseti Worker]
        DB[(Database)]
    end

    subgraph Error Handling
        Retry[Retry Queue]
        DLQ[Dead Letter Queue]
        Alert[Alert + Manual]
    end

    Queue --> Worker
    Worker -->|Success| DB
    Worker -->|Transient Error| Retry
    Worker -->|Permanent Error| DLQ

    Retry -->|Backoff 1m, 5m, 15m| Queue
    Retry -->|Max Retries| DLQ
    DLQ --> Alert
```

### 5.3 Consistência de Dados

| Cenário               | Garantia                                                         |
| :-------------------- | :--------------------------------------------------------------- |
| **Ledger Posting**    | ACID (SERIALIZABLE). Transação falha se débitos ≠ créditos.      |
| **Settlement Entry**  | Eventually consistent. Atualizado após commit do ledger.         |
| **Clearing Match**    | Idempotent. Re-processamento do mesmo arquivo é seguro.          |
| **Payout Generation** | Once-per-day. Scheduler com lock distribuído previne duplicatas. |

### 5.4 Disaster Recovery

| Componente        | RPO      | RTO      | Estratégia                           |
| :---------------- | :------- | :------- | :----------------------------------- |
| **Ledger (YB)**   | < 1 min  | < 5 min  | Sync replication, multi-AZ           |
| **Files (MinIO)** | < 1 hour | < 15 min | Object versioning, cross-region copy |
| **Workers**       | N/A      | < 2 min  | Stateless, Kubernetes auto-restart   |

---

## 6. Governança e Operação

### 6.1 Matriz de Autorização

| Operação            | Role Mínima             | Aprovação Adicional    |
| :------------------ | :---------------------- | :--------------------- |
| Consultar agenda    | `forseti:reader`        | —                      |
| Consultar ledger    | `forseti:auditor`       | —                      |
| Alterar fee profile | `forseti:config-editor` | Peer review            |
| Forçar recálculo    | `forseti:operator`      | Ticket                 |
| Criar ajuste manual | `forseti:adjuster`      | 2 aprovadores          |
| Forçar payout       | `forseti:admin`         | Finance + Compliance   |
| Anular transação    | `forseti:admin`         | 2 aprovadores + Ticket |

### 6.2 Auditoria

Todas as transações financeiras são imutáveis e auditáveis:

```json
{
  "transaction_id": "uuid",
  "type": "ADJUSTMENT",
  "created_at": "2026-01-09T14:30:00Z",
  "created_by": {
    "user_id": "uuid",
    "email": "finance@company.com",
    "ip": "10.0.1.50"
  },
  "reason": "Correção de MDR - JIRA-54321",
  "postings": [
    { "account": "MerchantPayable:12345", "amount": 250, "side": "CREDIT" },
    { "account": "AdjustmentExpense", "amount": 250, "side": "DEBIT" }
  ],
  "approvers": ["manager1@company.com", "compliance@company.com"]
}
```

### 6.3 Compliance

| Requisito                  | Implementação                                                 |
| :------------------------- | :------------------------------------------------------------ |
| **Banco Central - Agenda** | Registro de recebíveis conforme Circular 4.015/2020           |
| **LGPD**                   | Dados de pagamento com retenção de 5 anos, anonimização após  |
| **SOC 2 Type II**          | Controles de acesso, logs de auditoria, segregação de funções |
| **PCI DSS**                | Ambiente segregado, dados de cartão nunca armazenados         |

---

## 7. Observabilidade e Telemetria

### 7.1 Métricas Principais

| Métrica                             | Tipo      | Descrição                                    | Alerta Threshold |
| :---------------------------------- | :-------- | :------------------------------------------- | :--------------- |
| `forseti_txn_processed_total`       | Counter   | Transações processadas. Labels: type, status | —                |
| `forseti_ledger_posting_latency_ms` | Histogram | Latência de posting no ledger                | P99 > 100ms      |
| `forseti_settlement_pending_amount` | Gauge     | Valor total de recebíveis pendentes          | —                |
| `forseti_clearing_unmatched_count`  | Gauge     | Transações de clearing sem match             | > 0 por > 24h    |
| `forseti_payout_generated_total`    | Counter   | Arquivos de payout gerados. Labels: bank     | —                |
| `forseti_reconciliation_diff`       | Gauge     | Diferença em conciliação (R$)                | ≠ 0              |
| `forseti_worker_lag_seconds`        | Gauge     | Atraso na fila de processamento              | > 60s            |

### 7.2 SLIs/SLOs

| Categoria           | SLI                                        | SLO         | Janela  |
| :------------------ | :----------------------------------------- | :---------- | :------ |
| **Disponibilidade** | Taxa de transações processadas com sucesso | **99.95%**  | 30 dias |
| **Latência**        | Tempo de processamento de evento (P95)     | **< 5s**    | 5 min   |
| **Freshness**       | Atraso máximo da fila de eventos           | **< 60s**   | 5 min   |
| **Accuracy**        | Taxa de conciliação sem discrepância       | **99.99%**  | 24h     |
| **Completeness**    | Taxa de clearing matchado                  | **> 99.5%** | 24h     |

---

## 8. Especificações de Interfaces (Contratos)

### 8.1 API gRPC (Interna)

```protobuf
syntax = "proto3";
package bifrost.forseti.v1;

service ForsetiService {
  // Consulta agenda de recebíveis
  rpc GetSettlementSchedule(GetScheduleRequest) returns (SettlementSchedule);

  // Consulta extrato do ledger
  rpc GetLedgerStatement(GetStatementRequest) returns (LedgerStatement);

  // Força recálculo de taxas
  rpc RecalculateFees(RecalculateRequest) returns (RecalculateResponse);

  // Cria ajuste manual
  rpc CreateAdjustment(AdjustmentRequest) returns (AdjustmentResponse);

  // Consulta status de payout
  rpc GetPayoutStatus(PayoutStatusRequest) returns (PayoutStatus);
}

message GetScheduleRequest {
  string merchant_id = 1;
  Date start_date = 2;
  Date end_date = 3;
  repeated string statuses = 4;
}

message SettlementSchedule {
  repeated SettlementEntry entries = 1;
  int64 total_gross = 2;
  int64 total_fees = 3;
  int64 total_net = 4;
}

message SettlementEntry {
  string entry_id = 1;
  Date payable_date = 2;
  int64 gross_amount = 3;
  int64 fee_amount = 4;
  int64 net_amount = 5;
  string status = 6;
  string scheme = 7;
  int32 transaction_count = 8;
}
```

### 8.2 Eventos RabbitMQ

| Exchange         | Routing Key            | Payload            | Produtor |
| :--------------- | :--------------------- | :----------------- | :------- |
| `huginn.events`  | `transaction.captured` | `TransactionEvent` | Huginn   |
| `huginn.events`  | `transaction.voided`   | `TransactionEvent` | Huginn   |
| `huginn.events`  | `transaction.refunded` | `TransactionEvent` | Huginn   |
| `forseti.events` | `settlement.scheduled` | `SettlementEvent`  | Forseti  |
| `forseti.events` | `payout.generated`     | `PayoutEvent`      | Forseti  |
| `forseti.events` | `clearing.processed`   | `ClearingEvent`    | Forseti  |

---

## 9. Dependências Explícitas

| Forseti Depende De | Criticidade | Impacto se Indisponível                | Mitigação                  |
| :----------------- | :---------- | :------------------------------------- | :------------------------- |
| **YugabyteDB**     | **Crítica** | Sem ledger. Operação impossível.       | Multi-AZ, failover < 30s   |
| **Huginn Events**  | **Alta**    | Sem novas transações para processar    | Queue resiliente, replay   |
| **Vanir**          | **Alta**    | Não consegue buscar fee profiles       | Cache de profiles (TTL 1h) |
| **MinIO**          | **Média**   | Não consegue armazenar/enviar arquivos | Retry, storage local temp  |
| **Banks/CIP**      | **Baixa**   | Payout atrasado                        | Retry, alerta para Finance |
| **Card Schemes**   | **Baixa**   | Clearing atrasado                      | Operação continua          |

---

## 10. Registros de Decisão Arquitetural (ADRs)

| ID              | Título                        | Decisão Resumida                                                                        |
| :-------------- | :---------------------------- | :-------------------------------------------------------------------------------------- |
| ADR-FORSETI-001 | **Double-Entry Bookkeeping**  | Todo lançamento financeiro usa débito/crédito balanceados para garantir integridade.    |
| ADR-FORSETI-002 | **Immutable Ledger**          | Ledger é append-only. Correções via ajustes, nunca UPDATE/DELETE.                       |
| ADR-FORSETI-003 | **Event Sourcing for Ingest** | Eventos do Huginn são fonte de verdade. Permite replay e reconciliação.                 |
| ADR-FORSETI-004 | **Hot/Warm/Cold Separation**  | Processamento separado por latência para proteger hot path.                             |
| ADR-FORSETI-005 | **BIGINT for Money**          | Valores monetários em centavos/milésimos (BIGINT) para evitar erros de ponto flutuante. |
| ADR-FORSETI-006 | **CNAB for Payout**           | Padrão CNAB 240 para compatibilidade com sistema bancário brasileiro.                   |
| ADR-FORSETI-007 | **Idempotent Processing**     | Todas as operações são idempotentes baseadas em chaves de evento.                       |

---

## 11. Plano de Contas (Chart of Accounts)

| Código  | Nome                      | Tipo      | Descrição                           |
| :------ | :------------------------ | :-------- | :---------------------------------- |
| 1.1.001 | Bank Settlement           | Asset     | Valores em trânsito para liquidação |
| 1.1.002 | Receivables from Acquirer | Asset     | Valores a receber das bandeiras     |
| 2.1.001 | Merchant Payable          | Liability | Valores devidos aos lojistas        |
| 2.1.002 | Chargeback Reserve        | Liability | Reserva para chargebacks            |
| 4.1.001 | MDR Revenue               | Revenue   | Receita de taxa de desconto         |
| 4.1.002 | Interchange Revenue       | Revenue   | Receita de interchange              |
| 5.1.001 | Chargeback Loss           | Expense   | Perdas com chargebacks              |
| 5.1.002 | Adjustment Expense        | Expense   | Ajustes e correções                 |

---

## 12. Referências Técnicas

- **CNAB 240/400:** Especificação FEBRABAN para arquivos bancários. O Forseti
  prioriza **CNAB 240** por ser mais moderno e suportar segmentação detalhada de
  pagamentos, usando CNAB 400 apenas para bancos legados.
- **ISO 20022:** Padrão internacional para mensagens financeiras
- **Double-Entry Bookkeeping:** Padrão contábil GAAP/IFRS
- **Circular BCB 4.015/2020:** Registro de recebíveis

---

## 13. Recomendações de Remoção

Nenhuma funcionalidade marcada para remoção nesta versão.
