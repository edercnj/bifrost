---
service: huginn
version: v5.0
runtime: Java 21 / Quarkus 3.x
location: Cell (Stamps Regionais)
domain: Transactional
---

# Huginn — Gateway de Pagamentos

## Objetivo

Huginn é o gateway transacional da plataforma. Recebe transações de pagamento, resolve o protocolo EMV, roteia para a adquirente correta e retorna a resposta. Stateless por design, com cache L1 in-process e buffer SiP para contingência. Não faz liquidação — opera exclusivamente como gateway.

## Responsabilidades

- Processamento de transações: authorize, capture, cancel, refund.
- Módulo de protocolo EMV/BIN/CAPK (`huginn-protocol-module`) — resolve tabelas EMV, valida BIN ranges, gerencia CAPK.
- Cache L1 in-process (Caffeine) com invalidação via eventos Kafka (`MasterDataChanged`) — cachea contexto de merchant/device.
- Stand-in Processing (SiP) — buffer em PVC local criptografado para contingência.
- Conexão direta com adquirentes via ISO 8583 / TCP.
- Registro de transações em tabela append-only (`payment_events`) para auditoria. Publicação no Kafka Global para centralização (com fallback local se Kafka indisponível).

## Stack Tecnológico

| Componente           | Tecnologia                       | Detalhes                                                                           |
| :------------------- | :------------------------------- | :--------------------------------------------------------------------------------- |
| **Runtime**          | Java 21 / Quarkus 3.x            | Stateless. Deployment como `huginn-core` dentro de cada Cell.                      |
| **Banco**            | PostgreSQL 16+ (por Cell)        | Instância dedicada gerenciada por CloudNativePG. Tabela `payment_events`.          |
| **Cache L1**         | Caffeine (in-process)            | `max-size: 10000`, `ttl: 30s`. Hot set only (~10-15MB/pod). Invalidado por `MasterDataChanged` via Kafka. |
| **Cache L2**         | Dragonfly (RESP, por Stamp)      | 1 instância compartilhada por Stamp. Cache puro LRU. Proteção de DB contra thundering herd.  |
| **Mensageria**       | Kafka Global (KRaft)             | Publica transações para centralização. Consome eventos de Master Data para invalidação de cache. |
| **Kafka Fallback**   | Tabela `kafka_fallback` (PG Cell) | Buffer local quando Kafka indisponível. Drainer automático reprocessa ao reconectar.          |
| **Protocolo legado** | ISO 8583 (1987) / TCP            | Comunicação com adquirentes (Cielo, Rede, Stone, etc.).                            |
| **SiP buffer**       | PVC local criptografado          | Buffer de contingência em disco. Detalhes de criptografia e sizing na modelagem do Huginn. |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Append-Only Log:** transações registradas em `payment_events` (somente INSERT). Auditoria e rastreabilidade garantidas por RBAC + `idempotency_key`.
- **Locality-Aware:** processamento na região do Home Stamp do Merchant. Sem transações síncronas intercontinentais.
- **Survival Unit:** opera isoladamente com dependências mínimas (PG local + cache).
- **Circuit Breaker:** entre Huginn e conectores ISO8583 (timeouts rígidos) e entre Huginn e PostgreSQL local (ativa SiP quando aberto).
- **Kafka publish + Fallback:** após INSERT no PG, Huginn publica no Kafka Global. Se Kafka falhar, persiste na tabela `kafka_fallback` (PG Cell local). Drainer automático (`@Scheduled`) drena `kafka_fallback` quando Kafka retorna — mesmo padrão mental do SiP (buffer local + drenagem).

## Modelo de Dados

```sql
CREATE TABLE payment_events (
    id BIGSERIAL PRIMARY KEY,
    operation VARCHAR(20) NOT NULL,        -- authorize, capture, cancel, refund
    status VARCHAR(20) NOT NULL,           -- approved, declined, timeout, error
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    merchant_id VARCHAR(36) NOT NULL,
    device_id VARCHAR(36) NOT NULL,
    stamp_id VARCHAR(36) NOT NULL,
    amount BIGINT NOT NULL,                -- valor em centavos
    currency VARCHAR(3) NOT NULL,          -- ISO 4217
    acquirer_response JSONB,               -- resposta da adquirente
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
-- RBAC: role 'huginn_writer' tem apenas INSERT. Nenhuma role tem UPDATE/DELETE.
```

### Fluxo de Escrita

```mermaid
flowchart TD
    subgraph Transaction ["Fluxo Transacional"]
        direction TB
        Huginn[Huginn Gateway] -->|1. INSERT append-only| PG[(PostgreSQL Cell)]
        Huginn -->|2. Kafka.publish| Kafka[(Kafka Global)]
        Huginn -->|2b. Se Kafka falha| Fallback[(kafka_fallback PG Cell)]
        Huginn -->|3. Cache contexto| L1[Caffeine L1 In-Process ~10MB/pod]
        Huginn -->|4. Cache miss L1| DF[(Dragonfly L2 por Stamp)]
    end

    subgraph Centralization ["Centralização Async"]
        direction TB
        Kafka -.->|Consumer| ReportingDB[(PG Reporting Stamp-MGMT)]
        Fallback -.->|Drainer @Scheduled| Kafka
    end
```

## Stand-in Processing (SiP)

Quando circuit breaker do PostgreSQL local abre:

1. Huginn ativa modo SiP, persiste eventos em PVC local criptografado.
2. Continua respondendo conforme política (aprovar/recusar conservadoramente).
3. Formato: arquivo append-only com registros delimitados, cada um com `idempotency_key`.

Drenagem (circuit breaker half-open → closed):

1. Scheduler interno lê PVC sequencialmente.
2. Cada evento é reenviado com `idempotency_key` original.
3. INSERT duplicado ignorado via conflict clause.
4. Métricas emitidas: `huginn_sip_drain_events_total`, `huginn_sip_drain_duration_seconds`.

| Regra                   | Descrição                                                                         |
| :---------------------- | :-------------------------------------------------------------------------------- |
| Transações em SiP       | Apenas `authorize` com valor ≤ limite configurado (limita risco financeiro)       |
| Encriptação do buffer   | PVC criptografado at-rest (requisito PCI-DSS). Detalhes na modelagem do Huginn.   |
| Drenagem                | Idempotency-based: `idempotency_key` garante exactly-once na reconciliação        |

## Interfaces

### Expõe (REST/JSON)

| Endpoint                | Método | Descrição                      | SLO Latência (p95) | SLO Disponibilidade |
| :---------------------- | :----- | :----------------------------- | :------------------ | :------------------ |
| `/api/v1/authorize`     | POST   | Autorização de pagamento       | < 150ms             | 99.95%              |
| `/api/v1/capture`       | POST   | Captura de transação           | < 150ms             | 99.95%              |
| `/api/v1/cancel`        | POST   | Cancelamento                   | < 150ms             | 99.95%              |
| `/api/v1/refund`        | POST   | Estorno                        | < 150ms             | 99.95%              |
| `/admin/audit/events`   | GET    | Consulta de auditoria on-demand | < 500ms             | 99.9%               |

Campos core do payload: `merchant_id`, `device_id`, `idempotency_key`, `amount`, `currency`, `pan_token`, `product`, `installments`.

Regras: `idempotency_key` obrigatória (Exactly-Once). Versionamento: `/api/v1/` no path, deprecation policy de 6 meses.

### Consome (Requires)

| Origem     | Interface                        | Protocolo     | Propósito                                   |
| :--------- | :------------------------------- | :------------ | :------------------------------------------ |
| PostgreSQL | JDBC (local à Cell)              | SQL           | Log transacional + dados de contexto        |
| Dragonfly  | `GET/SET context:*`              | RESP          | Cache L2                                    |
| Kafka      | Producer: `bifrost.transactions.<stamp>.<cell>` | Kafka protocol | Centralização de transações       |
| Kafka      | Consumer: `bifrost.masterdata.changes`           | Kafka protocol | Invalidação de cache L1           |
| Adquirentes | Conexão TCP direta              | ISO 8583      | Autorização/captura junto a bandeiras       |

## Métricas e Alertas

| Métrica                                         | Warning        | Critical       | Ação                                             |
| :---------------------------------------------- | :------------- | :------------- | :----------------------------------------------- |
| `huginn_authorize_duration_seconds{q="0.99"}`   | > 150ms        | > 200ms        | Investigar cache miss rate, DB latency, network  |
| `up{job="huginn"}` + blackbox probe             | < 99.99% (5m)  | < 99.95% (5m)  | Verificar pods, readiness probes, DB health      |
| `rate(huginn_requests_total{status=~"5.."}[5m])` | > 1%           | > 5%           | Verificar logs, circuit breakers, DB errors      |
| `huginn_sip_active{stamp="*"}`                  | = 1            | = 1 por > 5min | DB down. Verificar PostgreSQL health             |
| `huginn_sip_buffer_bytes / capacity`            | > 70%          | > 90%          | Buffer quase cheio. DB precisa voltar urgente    |

## Dependências

### Hard (Obrigatórias)

- PostgreSQL local da Cell (journal)
- Dragonfly do Stamp (cache L2 compartilhado)

### Soft (Degradáveis)

- Kafka Global (centralização async — `kafka_fallback` absorve indisponibilidade)
- Adquirentes (ISO8583)

### Contingência

- SiP buffer absorve indisponibilidade do DB
- Caffeine L1 absorve indisponibilidade do Dragonfly por até 30s
- `kafka_fallback` absorve indisponibilidade do Kafka

## Localização

Dentro de cada **Cell** em Stamps Regionais (Nível 3). Deployment: `huginn-core` (stateless, com PVC para SiP buffer). Namespace: `cell-<tenant>-<n>`.
