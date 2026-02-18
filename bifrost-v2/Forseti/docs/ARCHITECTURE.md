---
id: forseti-architecture
title: Forseti - Rules & Compliance Engine
type: Component-Architecture
version: 2.0.0
compatibility: ["bifrost-v2"]
tech_stack: ["Java 21", "Quarkus 3.17.2", "YugabyteDB", "RabbitMQ", "OpenTelemetry"]
domain: Financial Rules & Compliance
owners: ["Bifrost Finance Team"]
status: Final
---

# Forseti - Rules & Compliance Engine

**Propósito:** Motor de cálculo de taxas, regras de negócio e conformidade para o pipeline de liquidação financeira.

**Versão:** 2.0.0 (bifrost-v2 - Consolidação para 2 componentes)

> **Na mitologia nórdica**, Forseti é o deus da justiça, verdade e reconciliação. Neste projeto, garante a integridade das regras de negócio e conformidade regulatória do fluxo de pagamentos.

---

## 1. Posição na Plataforma

Forseti situa-se no **warm path** (processamento assíncrono, latência aceitável de segundos) da plataforma Bifrost, consumindo eventos de transações do **Huginn** (autorizador) via RabbitMQ e produzindo eventos de liquidação para o **Yggdrasil** (settlement/pagamento).

```
┌──────────────────────────────────────────────────────────┐
│                    HOT PATH (< 100ms)                    │
│  [Muninn] → [Huginn] → [Acquirer] → [Response]          │
│               ↓                                           │
├──────────────────────────────────────────────────────────┤
│                 WARM PATH (Forseti)                      │
│  ┌─────────────────────────────────────────────────┐   │
│  │   [Engine] Calculate Fees & Rules               │   │
│  │   [Ledger] Double-Entry Bookkeeping             │   │
│  │   [API] Consult Schedule & Reports              │   │
│  └─────────────────────────────────────────────────┘   │
├──────────────────────────────────────────────────────────┤
│               COLD PATH (hours/days)                     │
│  [Clearing] → [Reconciliation] → [Payout] → [Bank]    │
└──────────────────────────────────────────────────────────┘
```

Referência: [../../../PLATFORM-ARCHITECTURE.md](../../../PLATFORM-ARCHITECTURE.md)

---

## 2. Componentes (Consolidado)

Forseti foi consolidado em **2 componentes principais** (em bifrost-v2):

### 2.1 Engine (Processamento de Regras)

**Responsabilidades:**
- Consumir eventos de transação do Huginn (RabbitMQ)
- Aplicar regras de negócio (MDR, taxas, scheduling D+N)
- Manter ledger contábil com double-entry bookkeeping
- Gerar eventos de settlement (agenda de recebíveis)
- Processar arquivos de clearing das bandeiras
- Gerar eventos de payout para Yggdrasil

**Stack Técnico:**
- Java 21 + Quarkus 3.17.2 (assíncrono com Mutiny)
- YugabyteDB (persistência distribuída)
- RabbitMQ (ingestão de eventos)
- Drools (motor de regras, opcional para futuro)

**Localização:** `com.bifrost.forseti.engine.*`

**Key Classes:**
- `TransactionEventConsumer` — Lê eventos do Huginn
- `SettlementCalculator` — Aplica taxas e scheduling
- `LedgerService` — Gerencia contabilidade (debito/crédito)
- `ClearingProcessor` — Processa arquivos IPM/BaseII
- `PayoutGenerator` — Cria agenda de pagamento

---

### 2.2 API (Consultas e Relatorios)

**Responsabilidades:**
- Expor endpoints REST para leitura de agenda de recebíveis
- Consultar extractos e relatórios do ledger
- Prover simulação de antecipação de recebíveis
- Registrar ajustes manuais (com auditoria)
- Retornar status de clearing e payout

**Stack Técnico:**
- Java 21 + Quarkus 3.17.2 (RESTEasy Reactive)
- YugabyteDB (leitura em read replica)
- OpenAPI 3.0 (documentação automática)

**Localização:** `com.bifrost.forseti.api.*`

**Key Classes:**
- `SettlementResource` — Endpoints REST para agenda
- `LedgerResource` — Endpoints para consulta de ledger
- `ReportsService` — Gera relatórios e agregações
- `FinancialDtoMapper` — Mapeia entidades para DTOs

---

## 3. Fluxos Principais

### 3.1 Ingestão e Cálculo de Taxas

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "Huginn"
    participant RabbitMQ as "RabbitMQ"
    participant Engine as "Forseti Engine"
    participant Vanir as "Vanir (Fees)"
    participant Ledger as "Ledger"
    participant DB as "YugabyteDB"

    Huginn->>RabbitMQ: Publish(TransactionCaptured)
    RabbitMQ->>Engine: Consume Event
    activate Engine

    Engine->>Engine: Deduplicate(idempotency_key)
    Engine->>Vanir: GetFeeProfile(merchant, mcc, scheme)
    Vanir-->>Engine: FeeProfile {mdr: 2.5%, d+30}

    Engine->>Engine: Calculate(gross=100.00, mdr=2.5%)

    Engine->>Ledger: CreateTransaction(CAPTURE)
    Ledger->>DB: Post DEBIT Receivables +100.00
    Ledger->>DB: Post CREDIT MerchantPayable +100.00

    Engine->>Ledger: CreateTransaction(FEE)
    Ledger->>DB: Post DEBIT MerchantPayable -2.50
    Ledger->>DB: Post CREDIT MDRRevenue +2.50

    Engine->>DB: Insert SettlementEntry (net=97.50, date=D+30)
    deactivate Engine
```

### 3.2 Reconciliação Diária

```mermaid
flowchart TD
    Start((Início)) --> GetInt["Busca Registros Internos<br/>(Ledger)"]
    Start --> GetExt["Busca Extratos Externos<br/>(Banco/Bandeira)"]

    GetInt --> Match{"Comparação<br/>(Key: TxID/Amount/Date)"}
    GetExt --> Match

    Match -- "Match Perfeito" --> MarkOK[Status=RECONCILED]
    Match -- "Diferença" --> Div[Fila de Divergência]
    Match -- "Não encontrado Ext." --> Pending[Aguardando Banco]
    Match -- "Não encontrado Int." --> Missing[Transação Fantasma]

    Div --> Manual[Análise Humana]
    Missing --> Auto["Investigação Automática<br/>(Logs/Huginn)"]

    MarkOK --> End((Fim))
```

### 3.3 Ciclo de Vida do Recebível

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
```

---

## 4. Modelo de Dados

### 4.1 Tabelas Principais (YugabyteDB)

```sql
-- Ledger (Contabilidade)
ledger_account       -- Plano de contas (assets, liabilities, revenue, expense)
ledger_transaction   -- Transações contábeis (capture, fee, adjustment, payout)
ledger_posting       -- Lançamentos individuais (débito/crédito)

-- Settlement (Liquidação)
settlement_entry     -- Agenda de recebíveis por lojista/data
fee_profile          -- Configuração de taxas (MDR, D+N) por merchant/mcc/scheme
clearing_batch       -- Lotes de clearing recebidos das bandeiras
clearing_record      -- Registros individuais de clearing

-- Configuration
merchant_config      -- Configurações financeiras do merchant
reconciliation_log   -- Histórico de reconciliações
payout_batch         -- Lotes de pagamento gerados
```

### 4.2 Plano de Contas (Chart of Accounts)

| Código | Nome | Tipo | Descrição |
|--------|------|------|-----------|
| 1.1.001 | Bank Settlement | Asset | Valores em liquidação |
| 1.1.002 | Receivables from Acquirer | Asset | A receber das bandeiras |
| 2.1.001 | Merchant Payable | Liability | Devidos aos lojistas |
| 2.1.002 | Chargeback Reserve | Liability | Reserva para chargebacks |
| 4.1.001 | MDR Revenue | Revenue | Receita de taxa |
| 5.1.001 | Chargeback Loss | Expense | Perdas com chargeback |
| 5.1.002 | Adjustment Expense | Expense | Ajustes e correções |

---

## 5. Configuração

### 5.1 application.properties (Base)

```properties
# Forseti Engine
forseti.engine.enabled=true
forseti.ledger.isolation-level=SERIALIZABLE
forseti.settlement.default-settlement-days=1

# RabbitMQ Event Ingest
quarkus.rabbitmq.host=rabbitmq
quarkus.rabbitmq.port=5672
quarkus.rabbitmq.username=${RABBITMQ_USER:guest}
quarkus.rabbitmq.password=${RABBITMQ_PASSWORD:guest}

# Database
quarkus.datasource.db-kind=postgresql
quarkus.datasource.jdbc.url=${DB_URL:jdbc:postgresql://yugabyte:5432/forseti}
quarkus.datasource.username=${DB_USER:forseti}
quarkus.datasource.password=${DB_PASSWORD:forseti}
quarkus.hibernate-orm.database.default-schema=forseti

# Flyway
quarkus.flyway.enabled=true
quarkus.flyway.migrate-at-start=true

# OpenTelemetry
quarkus.otel.enabled=false  # Habilitado em staging/prod
```

### 5.2 Variáveis de Ambiente Críticas

| Variável | Tipo | Padrão | Descrição |
|----------|------|--------|-----------|
| `FORSETI_SETTLEMENT_DAYS` | int | 1 | Dias até pagamento (D+N) |
| `FORSETI_MDR_DEFAULT` | decimal | 2.5 | Taxa MDR padrão (%) |
| `FORSETI_CLEARING_SFTP_HOST` | string | — | Host SFTP das bandeiras |
| `FORSETI_PAYOUT_CRON` | cron | `0 4 * * *` | Horário de payout diário |

---

## 6. ADRs Relacionadas

| ID | Título | Decisão |
|----|--------|---------|
| ADR-FORSETI-001 | Double-Entry Bookkeeping | Toda transação = débito + crédito (GAAP/IFRS) |
| ADR-FORSETI-002 | Immutable Ledger | Ledger é append-only; ajustes via novas transações |
| ADR-FORSETI-003 | Event Sourcing | Eventos do Huginn são fonte de verdade |
| ADR-FORSETI-004 | CNAB 240 para Payout | Padrão CNAB 240 para compatibilidade bancária |
| ADR-FORSETI-005 | BIGINT for Money | Valores em centavos (BIGINT) para evitar erros de ponto flutuante |

---

## 7. Referências

### Stories Relacionadas
- **STORY-001:** Ingestão de eventos de transação
- **STORY-002:** Cálculo de taxas e scheduling
- **STORY-003:** Double-entry bookkeeping
- **STORY-004:** Clearing processing
- **STORY-005:** Payout generation (CNAB)
- **STORY-006:** Reconciliação diária
- **STORY-007:** API REST para consultas

### Documentação de Segurança
- Refer to [../../adrs/21-security.md](../../adrs/21-security.md) para dados sensíveis
- Refer to [../../adrs/16-database-design.md](../../adrs/16-database-design.md) para design do banco
- Refer to [../../adrs/18-observability.md](../../adrs/18-observability.md) para traces/logs

### Links Externos
- **ISO 20022:** Padrão de mensagens financeiras
- **CNAB 240:** Especificação FEBRABAN para arquivos bancários
- **Double-Entry Bookkeeping:** Princípio contábil GAAP/IFRS
- **Circular BCB 4.015/2020:** Registro de recebíveis

---

## 8. Observabilidade

### 8.1 Métricas Principais

| Métrica | Tipo | Descrição |
|---------|------|-----------|
| `forseti_transactions_processed_total` | Counter | Transações processadas |
| `forseti_settlement_pending_amount` | Gauge | Valor total pendente |
| `forseti_ledger_posting_latency_ms` | Histogram | Latência de posting |
| `forseti_clearing_unmatched_count` | Gauge | Clearing sem match |
| `forseti_reconciliation_diff` | Gauge | Diferença em conciliação |

### 8.2 SLOs

| Métrica | Target | Janela |
|---------|--------|--------|
| Disponibilidade | 99.95% | 30 dias |
| Latência (P95) | < 5s | 5 min |
| Completeness (clearing) | > 99.5% | 24h |
| Accuracy (reconciliation) | 99.99% | 24h |

---

## 9. Deployment & Operação

### 9.1 Kubernetes Deployment

```yaml
# Forseti Engine Pod
forseti-engine:
  image: bifrost/forseti-engine:v2.0.0
  replicas: 3
  resources:
    requests: {cpu: 250m, memory: 512Mi}
    limits: {cpu: 1000m, memory: 1Gi}

# Forseti API Pod
forseti-api:
  image: bifrost/forseti-api:v2.0.0
  replicas: 2
  resources:
    requests: {cpu: 100m, memory: 256Mi}
    limits: {cpu: 500m, memory: 512Mi}
```

### 9.2 Health Checks

- **Liveness:** `/q/health/live` (aplicação rodando)
- **Readiness:** `/q/health/ready` (DB conectado, ledger pronto)
- **Startup:** `/q/health/started` (boot completo)

---

## 10. Conformidade e Compliance

| Requisito | Implementação |
|-----------|---------------|
| **Banco Central - Agenda** | Registro de recebíveis per Circular 4.015/2020 |
| **LGPD** | Retenção 5 anos, anonimização após |
| **SOC 2 Type II** | Controles de acesso, logs de auditoria |
| **PCI DSS** | Ambiente segregado, sem armazenamento de PAN/PIN |

---

## Histórico de Versões

| Versão | Data | Alteração |
|--------|------|-----------|
| 2.0.0 | 2026-02-18 | Consolidação para 2 componentes (Engine + API) |
| 1.0.0 | 2026-01-09 | Versão inicial com 4 sub-componentes |
