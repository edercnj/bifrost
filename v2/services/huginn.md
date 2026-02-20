---
service: huginn
version: v6.0
runtime: Java 21 / Quarkus 3.x
location: Cell (Stamps Regionais)
domain: Transactional
---

# Huginn — Gateway de Pagamentos

---

## 1. Visão Geral

### Objetivo

Huginn é o gateway transacional da plataforma. Recebe transações de pagamento, resolve o protocolo EMV, roteia para a adquirente correta e retorna a resposta. Stateless por design, com cache L1 in-process e buffer SiP para contingência. Não faz liquidação — opera exclusivamente como gateway.

### Responsabilidades

- Processamento de transações: authorize (por produto: credit, debit, voucher), capture, cancel, refund.
- Módulo de protocolo EMV/BIN/CAPK (`huginn-protocol-module`) — resolve tabelas EMV, valida BIN ranges, gerencia CAPK. Deriva `brand` e `product_type` a partir da tabela de BINs (sem necessidade de envio no payload).
- Routing Rules Engine — seleção de adquirente e validação de negócio via regras declarativas JSON (assinadas pelo [Svalinn](svalinn.md)).
- Cache L1 in-process (Caffeine) com invalidação via eventos Kafka (`MasterDataChanged`) — cachea contexto de merchant/device e regras de roteamento.
- Stand-in Processing (SiP) — buffer em PVC local criptografado para contingência.
- Conexão direta com adquirentes via ISO 8583 / TCP.
- Registro de transações em tabela append-only (`payment_events`) para auditoria. Publicação no Kafka Global para centralização (com fallback local se Kafka indisponível).

### Stack Tecnológico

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

### Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Append-Only Log:** transações registradas em `payment_events` (somente INSERT). Auditoria e rastreabilidade garantidas por RBAC + `idempotency_key`.
- **Locality-Aware:** processamento na região do Home Stamp do Merchant. Sem transações síncronas intercontinentais.
- **Survival Unit:** opera isoladamente com dependências mínimas (PG local + cache).
- **Circuit Breaker:** entre Huginn e conectores ISO8583 (timeouts rígidos) e entre Huginn e PostgreSQL local (ativa SiP quando aberto).
- **Kafka publish + Fallback:** após INSERT no PG, Huginn publica no Kafka Global. Se Kafka falhar, persiste na tabela `kafka_fallback` (PG Cell local). Drainer automático (`@Scheduled`) drena `kafka_fallback` quando Kafka retorna.

### Localização

Dentro de cada **Cell** em Stamps Regionais (Nível 3). Deployment: `huginn-core` (stateless, com PVC para SiP buffer). Namespace: `cell-<tenant>-<n>`.

---

## 2. Regras de Negócio

### 2.1 Transaction State Machine

Cada transação segue uma máquina de estados explícita. Transições inválidas são rejeitadas pelo domain layer (código Java) antes de qualquer persistência.

```mermaid
stateDiagram-v2
    [*] --> PENDING: authorize recebido

    PENDING --> AUTHORIZED: adquirente aprovou
    PENDING --> DECLINED: adquirente recusou / regra bloqueou
    PENDING --> TIMEOUT: context deadline excedido (15s)

    AUTHORIZED --> CAPTURED: capture solicitado
    AUTHORIZED --> CANCELLED: cancel solicitado (void pré-captura)
    AUTHORIZED --> REVERSED: reversal solicitado (0400 Void)

    CAPTURED --> REFUNDED: refund solicitado (pós-captura)

    DECLINED --> [*]
    TIMEOUT --> [*]
    CANCELLED --> [*]
    REVERSED --> [*]
    CAPTURED --> [*]
    REFUNDED --> [*]
```

**Estados:**

| Estado | Descrição | Terminal? |
| :--- | :--- | :--- |
| `PENDING` | Authorize recebido, aguardando resposta da adquirente | Não |
| `AUTHORIZED` | Adquirente aprovou. Aguardando capture | Não |
| `CAPTURED` | Valor reservado. Elegível para refund | Sim |
| `DECLINED` | Adquirente recusou ou regra de negócio bloqueou | Sim |
| `TIMEOUT` | Context deadline excedido (15s). SDK pode retentar com mesma `idempotency_key` | Sim |
| `CANCELLED` | Void pré-captura. Autorização cancelada | Sim |
| `REVERSED` | Reversal executado (0400 Void pós-autorização) | Sim |
| `REFUNDED` | Estorno pós-captura emitido | Sim |

**Transições válidas:**

| De → Para | Operação | Condição |
| :--- | :--- | :--- |
| PENDING → AUTHORIZED | authorize | Adquirente retorna `response_code: 00` |
| PENDING → DECLINED | authorize | Adquirente retorna código de recusa, ou regra de validação bloqueia |
| PENDING → TIMEOUT | authorize | Context deadline de 15s excedido |
| AUTHORIZED → CAPTURED | capture | `idempotency_key` da autorização original |
| AUTHORIZED → CANCELLED | cancel | Void pré-captura |
| AUTHORIZED → REVERSED | reverse | 0400 Void (inclui blind reversal cross-cell) |
| CAPTURED → REFUNDED | refund | Valor ≤ valor capturado |

> **Nota:** Não existe estado `SETTLED`. Liquidação não é responsabilidade do Huginn (gateway puro).

### 2.2 Validações de Negócio

| Validação | Fonte de Dados | Resposta se Falhar |
| :--- | :--- | :--- |
| Merchant ativo | Cache L1/L2 → PG | 400 `MERCHANT_INACTIVE` |
| Device provisionado e vinculado ao merchant | Cache L1/L2 → PG | 400 `DEVICE_NOT_FOUND` |
| Brand derivada (BIN/AID) habilitada para o merchant | Routing Rules (VALIDATION) + BIN table | 400 `BRAND_NOT_ALLOWED` |
| Product (endpoint) compatível com BIN `product_type` | BIN table (Cache L1) | 400 `PRODUCT_MISMATCH` |
| Amount ≤ limite configurado (por merchant ou global) | Routing Rules (VALIDATION) | 400 `AMOUNT_EXCEEDS_LIMIT` |
| mTLS cert binding: `merchant_id` no certificado == `merchant_id` no payload | Certificado X.509 | 401 `CERT_MISMATCH` |
| Idempotency: request duplicado | Dragonfly L2 → PG | 200 (retorna resposta cacheada) |
| BIN range válido e habilitado | Cache L1 (tabela BIN) | 400 `BIN_NOT_FOUND` |
| InputMode compatível com capabilities do terminal | `terminal_info.physical_characteristics` | 400 `INPUT_MODE_NOT_SUPPORTED` |
| EMV data presente quando input_mode = CHIP_EMV ou CONTACTLESS_EMV | Payload | 400 `EMV_DATA_REQUIRED` |
| PaymentFacilitator completo se merchant é facilitador | Cache L1 (merchant config) | 400 `FACILITATOR_DATA_REQUIRED` |
| Installments presente apenas em `/credit/authorize` | Endpoint + Payload | 400 `INSTALLMENT_NOT_ALLOWED` |

### 2.3 Campos Derivados

> **Campos derivados (não enviados no request):**
> - `brand` — derivado da tabela de BINs (via `pan_token` detokenizado → BIN range) ou da tag 84 (AID) no `emv_data`. O `huginn-protocol-module` resolve em cache L1.
> - `product` — implícito no endpoint chamado (`/credit/`, `/debit/`, `/voucher/`). Para BINs do tipo `MULTIPLE` (suportam crédito + débito), o SDK (Muninn) apresenta a tela de seleção ao portador e chama o endpoint correto.
> - `product_type` — validado contra a tabela de BINs. Se o endpoint é `/credit/authorize` mas o BIN é puramente débito, retorna 400 `PRODUCT_MISMATCH`.

### 2.4 Routing Rules Engine

Huginn decide para qual adquirente enviar cada transação usando regras declarativas JSON, avaliadas em runtime.

**Tipos de Regras:**

| Tipo | Propósito | Exemplo |
| :--- | :--- | :--- |
| **ROUTING** | Seleção de adquirente | `card.brand == VISA && amount > 10000 → CIELO` |
| **VALIDATION** | Bloqueio por regra de negócio | `amount > max_limit → BLOCK`, `bin IN restricted_list → BLOCK` |

**Formato da Regra:**

```json
{
  "rule_id": "route-visa-high-value",
  "version": "1.0.0",
  "type": "ROUTING",
  "priority": 100,
  "conditions": [
    { "field": "card.brand", "operator": "EQUALS", "value": "VISA" },
    { "field": "transaction.amount", "operator": "GREATER_THAN", "value": 10000 }
  ],
  "actions": [
    { "type": "SET_ACQUIRER", "value": "CIELO" }
  ],
  "signature": "<ES256 assinado pelo Svalinn>"
}
```

**Pipeline de Avaliação:**

1. **Carregamento:** regras cacheadas no L1 (Caffeine), invalidadas via Kafka `MasterDataChanged`.
2. **Verificação de assinatura:** ES256 ([Svalinn](svalinn.md)). Regra com assinatura inválida é rejeitada.
3. **Avaliação:** JSON → AST in-memory (Java nativo). Determinístico, sem sandbox (sem execução de código arbitrário).
4. **Prioridade:** regras ordenadas por `priority` (menor = maior prioridade). Primeira match vence.
5. **Fallback:** se nenhuma regra de ROUTING casar, usa rota default do merchant (configurada no [Vanir](vanir.md)).

**Origem e Publicação:**

- **Source of truth:** [Vanir](vanir.md) (master data) armazena regras.
- **Assinatura:** [Svalinn](svalinn.md) assina após validação (ES256).
- **Distribuição:** publicadas via Kafka (`bifrost.masterdata.changes`), consumidas pelo Huginn para invalidação de cache.

### 2.5 Idempotency

**Contrato:**

- **Header:** `X-Bifrost-Idempotency-Key` (obrigatório em todas as operações)
- **Formato:** UUIDv4 ou string opaca, até 64 caracteres
- **Escopo:** chave única por `merchant_id` (mesmo key de merchants diferentes = transações diferentes)

**Comportamento:**

| Cenário | Ação |
| :--- | :--- |
| Primeira request | Processa normalmente. Cachea resultado no Dragonfly L2 |
| Request duplicada (key já existe no cache) | Retorna resposta cacheada (200 com body original). Sem reprocessamento |
| Request duplicada (cache miss, key existe no PG) | PG UNIQUE constraint previne INSERT. Consulta registro existente e retorna |

**Storage:**

| Camada | Chave | TTL | Propósito |
| :--- | :--- | :--- | :--- |
| Dragonfly L2 | `idem:{merchant_id}:{idempotency_key}` | 24h | Fast path — evita hit no PG para duplicatas recentes |
| PostgreSQL | `idempotency_key` UNIQUE constraint | Permanente (append-only) | Garantia final — previne duplicata mesmo após cache expirar |

---

## 3. Especificações de Plataforma

### 3.1 Timeouts & Circuit Breakers

| Timeout | Valor | Escopo | Comportamento |
| :--- | :--- | :--- | :--- |
| **Context Deadline** | 15s | Negócio (end-to-end) | Retorna 504 ao SDK. Transação registrada como `TIMEOUT`. SDK pode retentar com mesma `idempotency_key` |
| **Socket Timeout** | 30s | Adquirente (ISO8583/TCP) | Conector fecha conexão. Resposta tardia descartada (reconciliação batch D+1) |
| **Circuit Breaker Threshold** | 3 falhas consecutivas | Huginn ↔ PostgreSQL | Ativa SiP mode |
| **Circuit Breaker Half-Open** | 10s | Huginn ↔ PostgreSQL | Probe de health para tentar fechar o circuito |
| **Cache L1 TTL** | 30s | Caffeine (in-process) | Invalidado via Kafka `MasterDataChanged` |
| **Cache L2 TTL** | 3600s | Dragonfly (por Stamp) | LRU eviction |

> **Respostas tardias de adquirentes** (após context deadline) não são tratadas inline pelo Huginn. Reconciliação batch externa (D+1) resolve discrepâncias. Risco residual < 0.01%.

### 3.2 Retry Logic & Failover (Huginn → Adquirente)

| Tipo de Erro | Retries | Backoff | Ação |
| :--- | :--- | :--- | :--- |
| 5xx / Timeout da adquirente | 2 | Exponencial + jitter | No 3º falha: failover para rota alternativa (se configurada nas Routing Rules) |
| 4xx / Erro lógico (recusa) | 0 | — | Fail fast. Retorna `DECLINED` ao SDK |
| Circuit Breaker aberto | 0 | — | Fail fast. Retorna 502 ao SDK |

**Backoff:** `2^attempt + random(0..500ms)`. Attempt 1: ~1s, Attempt 2: ~2s.

**Failover de rota:** se a Routing Rules Engine tiver rota alternativa configurada (`fallback_acquirer`), Huginn tenta a segunda rota após esgotar retries da primeira. Limitado a 1 failover (evita cascata).

### 3.3 Rate Limiting & Backpressure

| Limite | Escopo | Mecanismo | Valor Default |
| :--- | :--- | :--- | :--- |
| TPS por Cell | Infraestrutura | Ingress Controller + K8s HPA | Configurável por Stamp |
| RPS por Merchant | Negócio | Token bucket (Caffeine in-process) | Configurável por merchant (Vanir) |
| Max body size | Segurança | Quarkus config (`quarkus.http.limits.max-body-size`) | 64KB |

**Resposta:** `429 Too Many Requests` com header `Retry-After: <seconds>`.

**Backpressure do SiP:** quando SiP buffer atinge 90% de capacidade, Huginn retorna `503 Service Unavailable` (fail fast). Não aceita novas transações em SiP até buffer drenar abaixo de 70%.

### 3.4 Stand-in Processing (SiP)

Quando circuit breaker do PostgreSQL local abre (3 falhas consecutivas):

1. Huginn ativa modo SiP, persiste eventos em PVC local criptografado.
2. Continua respondendo conforme política (aprovar/recusar conservadoramente).
3. Formato: arquivo append-only com registros delimitados, cada um com `idempotency_key`.

**State Machine do SiP:**

```mermaid
stateDiagram-v2
    [*] --> HEALTHY

    HEALTHY --> DEGRADED: db_error_count > 3 (circuit breaker abre)
    DEGRADED --> DRAINING: health probe retorna success
    DRAINING --> HEALTHY: fila do buffer vazia
    DRAINING --> DEGRADED: DB falha novamente durante drenagem
```

**Parâmetros de Drenagem:**

| Parâmetro | Valor | Justificativa |
| :--- | :--- | :--- |
| **Drain rate** | 10 req/s | Protege DB de shock após recovery |
| **Batch size** | 50 registros | Controle de memória |
| **CPU threshold** | 70% | Pausa drenagem se CPU alta — prioriza tráfego live |

**Regras do SiP:**

| Regra | Descrição |
| :--- | :--- |
| Transações em SiP | Apenas `authorize` com valor ≤ limite configurado (limita risco financeiro) |
| Encriptação do buffer | PVC criptografado at-rest (requisito PCI-DSS) |
| Drenagem | Idempotency-based: `idempotency_key` garante exactly-once na reconciliação |
| Backpressure | Buffer > 90% → rejeita novas transações (503). Retoma abaixo de 70% |

### 3.5 Modelo de Dados

```sql
CREATE TABLE payment_events (
    id BIGSERIAL PRIMARY KEY,
    operation VARCHAR(20) NOT NULL,            -- authorize, capture, cancel, refund, reverse
    status VARCHAR(20) NOT NULL
        CHECK (status IN ('PENDING','AUTHORIZED','CAPTURED','DECLINED','TIMEOUT','CANCELLED','REVERSED','REFUNDED')),
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    merchant_id VARCHAR(36) NOT NULL,
    device_id VARCHAR(36) NOT NULL,
    stamp_id VARCHAR(36) NOT NULL,
    amount BIGINT NOT NULL,                    -- valor em centavos
    currency VARCHAR(3) NOT NULL,              -- ISO 4217 (BRL, USD)

    -- Dados do produto e cartão (derivados, não enviados no request)
    product VARCHAR(10) NOT NULL,              -- credit, debit, voucher (derivado do endpoint chamado)
    input_mode VARCHAR(20) NOT NULL,           -- CHIP_EMV, CONTACTLESS_EMV, MAGNETIC_STRIPE, TYPED, FALLBACK_MAGNETIC
    brand VARCHAR(20) NOT NULL,                -- VISA, MASTERCARD, ELO, AMEX, HIPERCARD (derivado da tabela BIN / tag 84 AID)
    pan_token VARCHAR(64) NOT NULL,            -- Token do cartão (nunca PAN)

    -- Parcelas
    installments_qty INTEGER DEFAULT 1,        -- número de parcelas
    installments_type VARCHAR(20),             -- MERCHANT_INSTALLMENT, ISSUER_INSTALLMENT, NO_INSTALLMENT

    -- Resposta da adquirente
    authorization_code VARCHAR(6),             -- código de autorização (DE38)
    nsu_acquirer VARCHAR(20),                  -- NSU da adquirente
    nsu_terminal VARCHAR(20),                  -- STAN do terminal (DE11)
    acquirer_id VARCHAR(20),                   -- identificador da adquirente roteada
    response_code VARCHAR(2),                  -- código de resposta ISO8583 (DE39)

    -- Facilitador de pagamento
    is_payment_facilitator BOOLEAN DEFAULT FALSE,
    facilitator_id VARCHAR(14),                -- CNPJ do facilitador
    sub_merchant_id VARCHAR(15),               -- ID do sub-merchant

    -- Transporte
    transit_type VARCHAR(20),                  -- NULL se não é transporte

    -- Dados complementares (JSONB para flexibilidade)
    acquirer_response JSONB,                   -- resposta completa da adquirente (inclui EMV response tags)
    request_metadata JSONB,                    -- terminal info, EMV data hash, routing info (sem dados sensíveis)

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Índices para consultas frequentes
CREATE INDEX idx_payment_events_merchant ON payment_events (merchant_id, created_at DESC);
CREATE INDEX idx_payment_events_status ON payment_events (status) WHERE status IN ('PENDING', 'AUTHORIZED');
CREATE INDEX idx_payment_events_facilitator ON payment_events (facilitator_id, sub_merchant_id) WHERE is_payment_facilitator = TRUE;

-- RBAC: role 'huginn_writer' tem apenas INSERT. Nenhuma role tem UPDATE/DELETE.
```

**Fluxo de Escrita:**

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

### 3.6 Mapeamento ISO8583 (API REST ↔ ISO8583)

**Message Type Indicators (MTI):**

| Operação Bifrost | MTI Request | MTI Response | Descrição |
| :--- | :--- | :--- | :--- |
| authorize | 0100 | 0110 | Authorization request/response |
| capture | 0200 | 0210 | Financial transaction request/response |
| cancel (void) | 0200 | 0210 | Financial com processing code de cancelamento |
| refund | 0200 | 0210 | Financial com processing code de estorno |
| reverse | 0400 | 0410 | Reversal request/response |

**Mapeamento de Data Elements:**

| API REST (Bifrost) | DE | Nome ISO8583 | Formato | Notas |
| :--- | :--- | :--- | :--- | :--- |
| `card_data.pan_token` (detokenizado) | 2 | Primary Account Number | LLVAR n..19 | Detokenizado apenas no conector ISO8583 (nunca em log/PG) |
| (gerado pelo conector) | 3 | Processing Code | n 6 | `003000`=crédito à vista, `003800`=parcelado lojista, `003900`=parcelado emissor, `200000`=refund |
| `amount` | 4 | Transaction Amount | n 12 | Centavos → formato ISO (12 dígitos, leading zeros) |
| (gerado) | 7 | Transmission Date/Time | n 10 | MMDDHHmmss (UTC) |
| (gerado — STAN) | 11 | Systems Trace Audit Number | n 6 | Sequencial por conector. Usado como `nsu_terminal` |
| (gerado) | 12 | Time, Local Transaction | n 6 | HHmmss |
| (gerado) | 13 | Date, Local Transaction | n 4 | MMDD |
| `card_data.expiration_date` | 14 | Date, Expiration | n 4 | YYMM |
| `card_data.input_mode` | 22 | Point of Service Entry Mode | n 3 | `051`=chip, `071`=contactless, `021`=mag, `012`=typed, `801`=fallback |
| `card_data.pan_sequence_number` | 23 | Card Sequence Number | n 3 | Tag EMV 5F34 |
| `terminal_info.authentication_method` | 26 | POS PIN Capture Code | n 2 | `04`=4 dígitos, `06`=6 dígitos, `12`=12 dígitos |
| `card_data.track2_equivalent` | 35 | Track 2 Data | LLVAR z..37 | Detokenizado no conector |
| (gerado — RRN) | 37 | Retrieval Reference Number | an 12 | Referência de recuperação |
| (resposta) | 38 | Authorization ID Response | an 6 | → `authorization_code` |
| (resposta) | 39 | Response Code | an 2 | → `response_code`. `00`=aprovado, `05`=recusado, `51`=saldo insuficiente |
| `terminal_info.terminal_id` | 41 | Card Acceptor Terminal ID | ans 8 | TID de 8 caracteres |
| `merchant_id` | 42 | Card Acceptor ID Code | ans 15 | Código do merchant na adquirente |
| `sub_merchant.*` / merchant data | 43 | Card Acceptor Name/Location | ans 40 | Nome + cidade + estado + país |
| `payment_facilitator.*` | 48 | Additional Data (Private) | LLLVAR | SE26 (PF ID MC), SE33 (sub-merchant MC) |
| `currency` | 49 | Currency Code, Transaction | n 3 | ISO 4217 numérico: `986`=BRL, `840`=USD |
| `card_data.pin_block.encrypted_pin_block` | 52 | PIN Data | b 8 | 8 bytes criptografados (DUKPT 3DES ou AES) |
| `card_data.emv_data` | 55 | ICC System Related Data | LLLVAR | TLV hex string com todas as tags EMV |
| `payment_facilitator.*` (Visa) | 62/63 | Private Data | LLLVAR | Dados de facilitador (formato Visa) |

> **Segurança:** O detokenização do PAN (DE2) e Track2 (DE35) acontece **exclusivamente** dentro do conector ISO8583, que opera em ambiente PCI DSS. O PAN nunca é exposto em logs, cache, ou na tabela `payment_events`.

### 3.7 Tabelas EMV no Huginn (Cache de BINs)

As tabelas EMV (AID, CAPK, BIN) são gerenciadas pelo [Vanir](vanir.md#tabelas-emv-aid-capk-bin) e distribuídas ao terminal pelo [Muninn](muninn.md#carga-de-tabelas-emv-inicialização-do-terminal). O Huginn consome apenas a tabela de BINs via cache L1.

O `huginn-protocol-module` mantém uma cópia da tabela de BINs (gerenciada pelo [Vanir](vanir.md#tabela-de-bins-bank-identification-numbers)) no cache L1 (Caffeine). Esta cópia é usada para derivar `brand`, validar `product` e determinar capacidades do BIN para roteamento.

> **Source of truth:** A definição completa da tabela de BINs (10 campos) está no [Vanir](vanir.md#tabela-de-bins-bank-identification-numbers). Invalidação via Kafka `MasterDataChanged`. Tabelas de AIDs e CAPKs também no [Vanir](vanir.md#tabelas-emv-aid-capk-bin).

### 3.8 Métricas e Alertas

**Métricas Técnicas (Infraestrutura):**

| Métrica | Warning | Critical | Ação |
| :--- | :--- | :--- | :--- |
| `huginn_authorize_duration_seconds{q="0.99"}` | > 150ms | > 200ms | Investigar cache miss rate, DB latency, network |
| `up{job="huginn"}` + blackbox probe | < 99.99% (5m) | < 99.95% (5m) | Verificar pods, readiness probes, DB health |
| `rate(huginn_requests_total{status=~"5.."}[5m])` | > 1% | > 5% | Verificar logs, circuit breakers, DB errors |
| `huginn_sip_active{stamp="*"}` | = 1 | = 1 por > 5min | DB down. Verificar PostgreSQL health |
| `huginn_sip_buffer_bytes / capacity` | > 70% | > 90% | Buffer quase cheio. DB precisa voltar urgente |

**Métricas de Negócio:**

| Métrica | Tipo | Descrição |
| :--- | :--- | :--- |
| `huginn_approval_rate` | Gauge | Taxa de aprovação (window 5min). KPI primário |
| `huginn_volume_cents_total` | Counter | Volume financeiro processado (centavos) |
| `huginn_timeout_total` | Counter | Transações que atingiram context deadline (504) |
| `huginn_emv_input_mode_total` | Counter | Transações por input_mode (labels: mode, brand) |
| `huginn_installments_total` | Counter | Transações parceladas (labels: type, quantity_bucket) |
| `huginn_facilitator_total` | Counter | Transações de facilitadores (labels: facilitator_id) |
| `huginn_transit_total` | Counter | Transações de transporte (labels: mode, txn_type) |

---

## 4. Contratos de Dados (Referência)

### 4.1 CardData

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `input_mode` | ENUM | Sim | `CHIP_EMV`, `CONTACTLESS_EMV`, `MAGNETIC_STRIPE`, `TYPED`, `FALLBACK_MAGNETIC` |
| `pan_token` | VARCHAR(64) | Sim | Token do cartão. Nunca PAN real. Gerado pelo [Svalinn](svalinn.md) ou vault externo |
| `expiration_date` | VARCHAR(4) | Sim (typed/mag) | Formato MMYY |
| `pan_sequence_number` | VARCHAR(3) | Condicional | Diferencia cartões com mesmo PAN (tag EMV 5F34). Obrigatório em CHIP_EMV |
| `service_code` | VARCHAR(3) | Condicional | 3 dígitos do Service Code (tarja magnética). Obrigatório em MAGNETIC_STRIPE e FALLBACK_MAGNETIC |
| `track2_equivalent` | VARCHAR(37) | Condicional | Track 2 data tokenizada. Obrigatório em MAGNETIC_STRIPE e FALLBACK_MAGNETIC |
| `emv_data` | HEX STRING | Condicional | TLV hex string com dados EMV. Obrigatório em CHIP_EMV e CONTACTLESS_EMV. Mapeado para DE55 |
| `pin_block` | OBJECT | Condicional | Bloco de PIN criptografado. Obrigatório quando `authentication_method` = `ONLINE_PIN` |
| `security_code_status` | ENUM | Condicional | `PROVIDED`, `UNREADABLE`, `NOT_PRESENT`. Obrigatório em TYPED |

**Sub-objeto `pin_block`:**

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `encrypted_pin_block` | HEX STRING (16 chars) | Sim | PIN criptografado conforme ISO 9564 (Format 0 ou Format 4) |
| `encryption_type` | ENUM | Sim | `DUKPT_3DES` (legado), `DUKPT_AES` (preferencial) |
| `ksn` | HEX STRING (20 chars) | Sim | Key Serial Number — identifica a chave derivada DUKPT |

### 4.2 TerminalInfo

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `terminal_id` | VARCHAR(8) | Sim | Identificador lógico do terminal (TID). Registrado no [Vanir](vanir.md). Mapeado para DE41 |
| `serial_number` | VARCHAR(20) | Sim | Número de série físico do PinPad |
| `physical_characteristics` | ENUM | Sim | Capacidades do hardware do terminal |
| `authentication_method` | ENUM | Sim | Resultado de CVM: `NO_PASSWORD`, `ONLINE_PIN`, `OFFLINE_PIN` |
| `return_data_info` | VARCHAR(256) | Não | Retorno de `PP_GetInfo()` da biblioteca compartilhada |

**Valores de `physical_characteristics`:** `PINPAD_CHIP`, `PINPAD_CHIP_SAM`, `PINPAD_CHIP_CONTACTLESS`, `PINPAD_CHIP_SAM_CONTACTLESS`, `MPOS_CHIP`, `MPOS_CHIP_CONTACTLESS`.

### 4.3 PaymentFacilitator

| Campo | Tipo | Obrigatório | Descrição | ISO8583 |
| :--- | :--- | :--- | :--- | :--- |
| `facilitator_id` | VARCHAR(11) | Sim | CNPJ do facilitador | DE48-SE26 (MC) / DE63 (Visa) |
| `sub_merchant.id` | VARCHAR(15) | Sim | ID do sub-merchant | DE48-SE33 (MC) / DE63 (Visa) |
| `sub_merchant.name` | VARCHAR(22) | Sim | Nome do sub-merchant | DE43 |
| `sub_merchant.mcc` | VARCHAR(4) | Sim | MCC do sub-merchant (ISO 18245) | DE18 |
| `sub_merchant.address` | VARCHAR(48) | Sim | Endereço | DE43 |
| `sub_merchant.city` | VARCHAR(13) | Sim | Cidade | DE43 |
| `sub_merchant.state` | VARCHAR(2) | Sim | UF | DE43 |
| `sub_merchant.country_code` | VARCHAR(3) | Sim | Código do país (ISO 3166) | DE43 |
| `sub_merchant.postal_code` | VARCHAR(9) | Sim | CEP | DE43 |
| `sub_merchant.phone` | VARCHAR(13) | Não | Telefone | — |
| `sub_merchant.tax_id` | VARCHAR(14) | Sim | CNPJ/CPF (obrigatório BACEN — Circular 3.886) | DE48 |
| `soft_descriptor` | VARCHAR(13) | Sim | Texto na fatura do portador | DE43 |

### 4.4 Installments

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `quantity` | INTEGER | Não (default=1) | Número de parcelas (1–99). `1` = à vista |
| `type` | ENUM | Condicional | `NO_INSTALLMENT`, `MERCHANT_INSTALLMENT`, `ISSUER_INSTALLMENT`. Obrigatório se `quantity` > 1 |
| `first_amount` | BIGINT | Não | Valor da primeira parcela (centavos) |
| `interest` | ENUM | Condicional | `WITHOUT_INTEREST`, `WITH_INTEREST`. Obrigatório se `quantity` > 1 |

**Mapeamento ISO8583:** `NO_INSTALLMENT` → DE3 `003000`, `MERCHANT_INSTALLMENT` → DE3 `003800`, `ISSUER_INSTALLMENT` → DE3 `003900`.

### 4.5 Transit

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `transportation_mode` | ENUM | Sim | `BUS`, `METRO`, `RAIL`, `FERRY`, `TRAM`, `PARKING`, `TOLL` |
| `transaction_type` | ENUM | Sim | `TAP_IN`, `TAP_OUT`, `AGGREGATED`, `DEBT_RECOVERY`, `FULL_FARE` |
| `deferred_authorization` | BOOLEAN | Não (default=false) | Se true, autorização diferida |
| `aggregation_id` | VARCHAR(36) | Condicional | ID do período de agregação. Obrigatório se `AGGREGATED` |
| `debt_recovery_original_id` | VARCHAR(36) | Condicional | Referência à transação original. Obrigatório se `DEBT_RECOVERY` |
| `route_id` | VARCHAR(20) | Não | Identificador da rota/linha |

### 4.6 InputMode

| Modo | Campos Obrigatórios | DE22 (ISO8583) | Descrição |
| :--- | :--- | :--- | :--- |
| `CHIP_EMV` | `emv_data`, `pin_block` (se CVM=online PIN), `pan_sequence_number` | 051 | Chip contact |
| `CONTACTLESS_EMV` | `emv_data`, opcionalmente `pin_block` | 071 | Tap contactless |
| `MAGNETIC_STRIPE` | `track2_equivalent`, `service_code` | 021 | Swipe de tarja magnética |
| `TYPED` | `pan_token`, `expiration_date`, `security_code_status` | 012 | Digitação manual |
| `FALLBACK_MAGNETIC` | `track2_equivalent`, `service_code` | 801 | Fallback de chip para tarja |

> **Fluxos de leitura EMV:** documentados no [Muninn](muninn.md#fluxo-de-leitura-emv-chip_emv).

### 4.7 EMV Tags

**Tags de Request (Terminal → Huginn → Adquirente):**

| Tag | Nome | Len (bytes) | Descrição | Origem |
| :--- | :--- | :--- | :--- | :--- |
| 9F26 | Application Cryptogram | 8 | ARQC/TC/AAC gerado pelo chip | Card |
| 9F27 | Cryptogram Information Data | 1 | Tipo: `80`=ARQC, `40`=TC, `00`=AAC | Card |
| 9F10 | Issuer Application Data | var | CVR + dados proprietários do emissor | Card |
| 9F37 | Unpredictable Number | 4 | Anti-replay | Terminal |
| 9F36 | Application Transaction Counter | 2 | Contador incremental do chip | Card |
| 9F33 | Terminal Capabilities | 3 | Bitmap de capacidades | Terminal |
| 9F34 | CVM Results | 3 | Resultado da verificação | Terminal |
| 9F35 | Terminal Type | 1 | `22`=attended POS, `23`=unattended | Terminal |
| 9F1A | Terminal Country Code | 2 | ISO 3166 numérico | Terminal |
| 5F2A | Transaction Currency Code | 2 | ISO 4217 numérico | Terminal |
| 9A | Transaction Date | 3 | YYMMDD | Terminal |
| 9C | Transaction Type | 1 | `00`=purchase, `20`=refund | Terminal |
| 9F02 | Amount, Authorized | 6 | Centavos (BCD) | Terminal |
| 9F03 | Amount, Other | 6 | Cashback (BCD) | Terminal |
| 82 | AIP | 2 | Capacidades da aplicação | Card |
| 84 | AID | 5-16 | Application Identifier selecionado | Card |
| 95 | TVR | 5 | Resultado das verificações | Terminal |
| 9B | TSI | 2 | Etapas executadas | Terminal |
| 5F34 | PAN Sequence Number | 1 | Diferenciador de cartões | Card |

**Tags de Resposta (Adquirente → Huginn → Terminal):**

| Tag | Nome | Descrição |
| :--- | :--- | :--- |
| 91 | Issuer Authentication Data | ARPC. Terminal usa para EXTERNAL AUTHENTICATE |
| 8A | Authorization Response Code | `00`=aprovado, `05`=recusado |
| 71 | Issuer Script Template 1 | Scripts ANTES do 2nd Generate AC |
| 72 | Issuer Script Template 2 | Scripts DEPOIS do 2nd Generate AC |
| 89 | Authorization Code | Código alfanumérico (6 chars) |

### 4.8 Response Schema e Error Codes

**Response (autorização aprovada):**

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "123456",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654321",
  "nsu_terminal": "000123",
  "idempotency_key": "7c9e6679-7425-40de-944b-e07fc1f90ae7",
  "trace_id": "w3c-trace-id-abc123",
  "brand": "VISA",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "CIELO",
  "installments": { "quantity": 3, "type": "MERCHANT_INSTALLMENT" },
  "emv_response": {
    "issuer_authentication_data": "91 0A 1234567890ABCDEF1234",
    "authorization_response_code": "3030",
    "issuer_script_1": "71 1A ...",
    "issuer_script_2": "72 0E ..."
  }
}
```

> `brand` e `product` aparecem no response (derivados pelo Huginn), mas não são enviados no request.

**Error codes:**

| HTTP | Cenário | Código no body | Ação do SDK |
| :--- | :--- | :--- | :--- |
| 200 | Sucesso (aprovado ou recusado) | `AUTHORIZED`, `DECLINED` | Exibe resultado |
| 400 | Request inválido | `MERCHANT_INACTIVE`, `DEVICE_NOT_FOUND`, `BRAND_NOT_ALLOWED`, `PRODUCT_MISMATCH`, `AMOUNT_EXCEEDS_LIMIT`, `BIN_NOT_FOUND`, `INPUT_MODE_NOT_SUPPORTED`, `EMV_DATA_REQUIRED`, `FACILITATOR_DATA_REQUIRED`, `INSTALLMENT_NOT_ALLOWED` | Corrigir payload |
| 401 | mTLS inválido | `CERT_MISMATCH` | Renovar certificado via [Svalinn](svalinn.md) |
| 429 | Rate limit excedido | — | Retentar após `Retry-After` |
| 500 | Erro interno | `ERROR` | Retentar com mesma `idempotency_key` |
| 502 | Adquirente inalcançável | `ERROR` | Retentar ou failover de Cell |
| 503 | SiP backpressure | — | Failover para Spare Cell |
| 504 | Context deadline excedido | `TIMEOUT` | Retentar com mesma `idempotency_key` |

---

## 5. Jornadas Transacionais

### 5.1 — Autorização Crédito à Vista

**Endpoint:** `POST /api/v1/credit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- Merchant ativo e device provisionado (cache L1/L2)
- BIN do cartão com `product_type` = `CREDIT` ou `MULTIPLE`
- Tabelas EMV carregadas no terminal (se CHIP_EMV/CONTACTLESS_EMV)

#### Regras de Negócio Aplicáveis
- Todas as validações da seção 2.2
- `installments` ausente ou `quantity=1` (à vista)
- Se `installments` presente com `quantity>1`, ver Jornada 5.2

#### Campos Obrigatórios
`merchant_id`, `device_id`, `idempotency_key`, `amount` (> 0), `currency`, `card_data` (completo conforme InputMode), `terminal_info`

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `credit` (endpoint). DE3 = `003000` (crédito à vista)

#### Exemplo de Request (CHIP_EMV)

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "device_id": "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
  "idempotency_key": "cred-avista-uuid-001",
  "amount": 5000,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_abc123def456",
    "expiration_date": "1228",
    "pan_sequence_number": "01",
    "emv_data": "9F2608A1B2C3D4E5F678...9F2701809F100706011203A00000...",
    "pin_block": {
      "encrypted_pin_block": "A1B2C3D4E5F6A7B8",
      "encryption_type": "DUKPT_3DES",
      "ksn": "FFFF9876543210E00001"
    }
  },
  "terminal_info": {
    "terminal_id": "BIF00001",
    "serial_number": "SN123456789",
    "physical_characteristics": "PINPAD_CHIP_SAM_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  }
}
```

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "123456",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654321",
  "nsu_terminal": "000123",
  "idempotency_key": "cred-avista-uuid-001",
  "brand": "VISA",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "CIELO",
  "emv_response": {
    "issuer_authentication_data": "91 0A 1234567890ABCDEF1234",
    "authorization_response_code": "3030"
  }
}
```

#### Mapeamento ISO8583 Relevante
DE3=`003000` (crédito à vista), DE22=`051` (chip), DE52=PIN Data, DE55=EMV TLV

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN é puramente débito | 400 | `PRODUCT_MISMATCH` |
| EMV data ausente com CHIP_EMV | 400 | `EMV_DATA_REQUIRED` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.2 — Autorização Crédito Parcelado

**Endpoint:** `POST /api/v1/credit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- Mesmas de 5.1
- Merchant com parcelamento habilitado (max_installments > 1 no [Vanir](vanir.md))

#### Regras de Negócio Aplicáveis
- Todas as validações de 2.2
- `installments.quantity` > 1, `type` e `interest` obrigatórios
- Quantidade máxima: configurável por merchant (default global: 12)
- Valor mínimo por parcela: configurável por merchant (default global: R$ 5,00 / 500 centavos)

#### Campos Obrigatórios Adicionais
`installments.quantity`, `installments.type`, `installments.interest`

#### Campos Derivados
- DE3 = `003800` (parcelado lojista) ou `003900` (parcelado emissor)

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "device_id": "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
  "idempotency_key": "cred-parcelado-uuid-001",
  "amount": 15000,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_abc123def456",
    "expiration_date": "1228",
    "pan_sequence_number": "01",
    "emv_data": "9F2608A1B2C3D4E5F678...",
    "pin_block": {
      "encrypted_pin_block": "A1B2C3D4E5F6A7B8",
      "encryption_type": "DUKPT_3DES",
      "ksn": "FFFF9876543210E00001"
    }
  },
  "terminal_info": {
    "terminal_id": "BIF00001",
    "serial_number": "SN123456789",
    "physical_characteristics": "PINPAD_CHIP_SAM_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  },
  "installments": {
    "quantity": 3,
    "type": "MERCHANT_INSTALLMENT",
    "interest": "WITHOUT_INTEREST"
  }
}
```

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "654321",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654322",
  "nsu_terminal": "000124",
  "idempotency_key": "cred-parcelado-uuid-001",
  "brand": "MASTERCARD",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "REDE",
  "installments": {
    "quantity": 3,
    "type": "MERCHANT_INSTALLMENT",
    "interest": "WITHOUT_INTEREST"
  },
  "emv_response": {
    "issuer_authentication_data": "91 0A ...",
    "authorization_response_code": "3030"
  }
}
```

#### Mapeamento ISO8583 Relevante
DE3=`003800` (parcelado lojista) ou `003900` (parcelado emissor), DE22=`051` (chip), DE48 SE14=quantidade parcelas, DE52=PIN Data, DE55=EMV TLV

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN é puramente débito | 400 | `PRODUCT_MISMATCH` |
| EMV data ausente com CHIP_EMV | 400 | `EMV_DATA_REQUIRED` |
| Quantity > max_installments do merchant | 400 | `AMOUNT_EXCEEDS_LIMIT` |
| Valor por parcela < mínimo | 400 | `AMOUNT_EXCEEDS_LIMIT` |
| `installments.type` ausente | 400 | `MISSING_REQUIRED_FIELD` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.3 — Autorização Crédito — Sub-Adquirente (Facilitador)

**Endpoint:** `POST /api/v1/credit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- Merchant cadastrado como facilitador no [Vanir](vanir.md) (`is_payment_facilitator=true`)
- Sub-merchant registrado com dados completos

#### Regras de Negócio Aplicáveis
- Todas de 2.2 + `FACILITATOR_DATA_REQUIRED`
- Campos de `payment_facilitator` obrigatórios por regulamentação Visa/Mastercard/BACEN
- `soft_descriptor` truncado a 13 chars, concatenado com nome do facilitador no DE43

#### Campos Obrigatórios Adicionais
Todos os campos de `payment_facilitator` (ver seção 4.3)

#### Exemplo de Request

```json
{
  "merchant_id": "facilitator-uuid",
  "device_id": "sub-merchant-device-uuid",
  "idempotency_key": "pf-credit-uuid-001",
  "amount": 8500,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_pf_abc",
    "pan_sequence_number": "01",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "PF000123",
    "serial_number": "SN-PF-123",
    "physical_characteristics": "MPOS_CHIP_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  },
  "payment_facilitator": {
    "facilitator_id": "12345678901",
    "sub_merchant": {
      "id": "SUB001",
      "name": "Loja do Joao",
      "mcc": "5411",
      "address": "Rua Augusta 1234",
      "city": "Sao Paulo",
      "state": "SP",
      "country_code": "076",
      "postal_code": "01310100",
      "tax_id": "12345678000199"
    },
    "soft_descriptor": "JOAO*LOJA"
  }
}
```

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `credit` (endpoint). DE3 conforme installments (ver 5.1/5.2)

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "789012",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654323",
  "nsu_terminal": "000125",
  "idempotency_key": "pf-credit-uuid-001",
  "brand": "VISA",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "CIELO",
  "payment_facilitator": {
    "facilitator_id": "12345678901",
    "sub_merchant_id": "SUB001"
  }
}
```

#### Mapeamento ISO8583 Relevante
DE3=`003000` (crédito à vista) ou `003800`/`003900` (parcelado), DE22=`051` (chip), DE43=nome/endereço sub-merchant formatado, DE48 SE26=facilitator_id (Mastercard), SE33=sub_merchant (Mastercard), DE52=PIN Data, DE55=EMV TLV, DE62/63=dados facilitador (formato Visa)

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN é puramente débito | 400 | `PRODUCT_MISMATCH` |
| Merchant é facilitador mas `payment_facilitator` ausente | 400 | `FACILITATOR_DATA_REQUIRED` |
| `sub_merchant.tax_id` ausente | 400 | `FACILITATOR_DATA_REQUIRED` |
| `sub_merchant.mcc` inválido | 400 | `FACILITATOR_DATA_REQUIRED` |
| EMV data ausente com CHIP_EMV | 400 | `EMV_DATA_REQUIRED` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.4 — Autorização Débito

**Endpoint:** `POST /api/v1/debit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- BIN com `product_type` = `DEBIT` ou `MULTIPLE`
- Sem `installments` (débito não parcela)

#### Regras de Negócio Aplicáveis
- Todas de 2.2
- Se `installments` presente → 400 `INSTALLMENT_NOT_ALLOWED`
- Input: CHIP_EMV ou CONTACTLESS_EMV (débito normalmente requer chip/contactless)

#### Campos Obrigatórios
`merchant_id`, `device_id`, `idempotency_key`, `amount` (> 0), `currency`, `card_data` (completo conforme InputMode), `terminal_info`

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `debit` (endpoint). DE3 = `002000` (débito)

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "device_id": "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
  "idempotency_key": "debit-uuid-001",
  "amount": 3500,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CONTACTLESS_EMV",
    "pan_token": "tok_debit_abc",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "BIF00001",
    "serial_number": "SN123456789",
    "physical_characteristics": "PINPAD_CHIP_SAM_CONTACTLESS",
    "authentication_method": "NO_PASSWORD"
  }
}
```

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "345678",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654324",
  "nsu_terminal": "000126",
  "idempotency_key": "debit-uuid-001",
  "brand": "VISA",
  "product": "debit",
  "input_mode": "CONTACTLESS_EMV",
  "acquirer_id": "STONE"
}
```

#### Mapeamento ISO8583 Relevante
DE3=`002000` (débito), DE22=`071` (contactless), DE55=EMV TLV. Nota: débito contactless sem PIN → DE52 ausente

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN é puramente crédito | 400 | `PRODUCT_MISMATCH` |
| `installments` enviado | 400 | `INSTALLMENT_NOT_ALLOWED` |
| EMV data ausente | 400 | `EMV_DATA_REQUIRED` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.5 — Autorização Débito — Sub-Adquirente (Facilitador)

**Endpoint:** `POST /api/v1/debit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- BIN com `product_type` = `DEBIT` ou `MULTIPLE`
- Sem `installments` (débito não parcela)
- Merchant cadastrado como facilitador no [Vanir](vanir.md) (`is_payment_facilitator=true`)
- Sub-merchant registrado com dados completos

#### Regras de Negócio Aplicáveis
- Todas de 2.2
- Se `installments` presente → 400 `INSTALLMENT_NOT_ALLOWED`
- `FACILITATOR_DATA_REQUIRED` — campos de `payment_facilitator` obrigatórios (ver seção 4.3)
- `soft_descriptor` truncado a 13 chars, concatenado com nome do facilitador no DE43

#### Campos Obrigatórios
`merchant_id`, `device_id`, `idempotency_key`, `amount` (> 0), `currency`, `card_data`, `terminal_info`, `payment_facilitator` (completo conforme seção 4.3)

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `debit` (endpoint). DE3 = `002000` (débito)

#### Exemplo de Request

```json
{
  "merchant_id": "facilitator-uuid",
  "device_id": "sub-merchant-device-uuid",
  "idempotency_key": "pf-debit-uuid-001",
  "amount": 4200,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CONTACTLESS_EMV",
    "pan_token": "tok_pf_debit_abc",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "PF000456",
    "serial_number": "SN-PF-456",
    "physical_characteristics": "MPOS_CHIP_CONTACTLESS",
    "authentication_method": "NO_PASSWORD"
  },
  "payment_facilitator": {
    "facilitator_id": "12345678901",
    "sub_merchant": {
      "id": "SUB002",
      "name": "Mercado da Maria",
      "mcc": "5411",
      "address": "Av Paulista 500",
      "city": "Sao Paulo",
      "state": "SP",
      "country_code": "076",
      "postal_code": "01310000",
      "tax_id": "98765432000188"
    },
    "soft_descriptor": "MARIA*MERC"
  }
}
```

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "456789",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654325",
  "nsu_terminal": "000127",
  "idempotency_key": "pf-debit-uuid-001",
  "brand": "MASTERCARD",
  "product": "debit",
  "input_mode": "CONTACTLESS_EMV",
  "acquirer_id": "REDE",
  "payment_facilitator": {
    "facilitator_id": "12345678901",
    "sub_merchant_id": "SUB002"
  }
}
```

#### Mapeamento ISO8583 Relevante
DE3=`002000` (débito), DE22=`071` (contactless), DE43=nome/endereço sub-merchant formatado, DE48 SE26=facilitator_id (Mastercard), SE33=sub_merchant (Mastercard), DE55=EMV TLV, DE62/63=dados facilitador (formato Visa)

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN é puramente crédito | 400 | `PRODUCT_MISMATCH` |
| `installments` enviado | 400 | `INSTALLMENT_NOT_ALLOWED` |
| Merchant é facilitador mas `payment_facilitator` ausente | 400 | `FACILITATOR_DATA_REQUIRED` |
| `sub_merchant.tax_id` ausente | 400 | `FACILITATOR_DATA_REQUIRED` |
| EMV data ausente | 400 | `EMV_DATA_REQUIRED` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.6 — Autorização Voucher

**Endpoint:** `POST /api/v1/voucher/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- BIN com `product_type` = `VOUCHER`
- Sem `installments` (voucher não parcela)

#### Regras de Negócio Aplicáveis
- Todas de 2.2
- `installments` proibido → 400 `INSTALLMENT_NOT_ALLOWED`
- BIN `product_type` deve ser `VOUCHER`

#### Campos Obrigatórios
`merchant_id`, `device_id`, `idempotency_key`, `amount` (> 0), `currency`, `card_data` (completo conforme InputMode), `terminal_info`

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `voucher` (endpoint). DE3 = `002000` (voucher usa mesmo processing code de débito)

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "device_id": "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
  "idempotency_key": "voucher-uuid-001",
  "amount": 2500,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_voucher_abc",
    "pan_sequence_number": "01",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "BIF00001",
    "serial_number": "SN123456789",
    "physical_characteristics": "PINPAD_CHIP_SAM_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  }
}
```

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "567890",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654326",
  "nsu_terminal": "000128",
  "idempotency_key": "voucher-uuid-001",
  "brand": "ALELO",
  "product": "voucher",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "CIELO"
}
```

#### Mapeamento ISO8583 Relevante
DE3=`002000`, DE22=`051` (chip), DE52=PIN Data, DE55=EMV TLV. Nota: voucher usa rede específica da bandeira (Alelo, Sodexo, VR, etc.)

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN não é VOUCHER | 400 | `PRODUCT_MISMATCH` |
| `installments` enviado | 400 | `INSTALLMENT_NOT_ALLOWED` |
| EMV data ausente com CHIP_EMV | 400 | `EMV_DATA_REQUIRED` |
| Saldo insuficiente (voucher) | 200 | `DECLINED` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.7 — Autorização Transit — TAP_IN (Débito Contactless)

**Endpoint:** `POST /api/v1/debit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- Merchant com MCC 4111 (transporte urbano) ou 4112 (ferroviário)
- Terminal não-atendido (validador de transporte)
- Contactless obrigatório

#### Regras de Negócio Aplicáveis
- Todas de 2.2
- `amount` = 0 (autorização diferida — valor nominal no tap)
- `input_mode` deve ser `CONTACTLESS_EMV`
- `authentication_method` = `NO_PASSWORD` (terminal não-atendido)
- `transit.transaction_type` = `TAP_IN`
- `transit.deferred_authorization` = true

#### Campos Obrigatórios Adicionais
`transit.transportation_mode`, `transit.transaction_type`, `transit.deferred_authorization`

#### Exemplo de Request

```json
{
  "merchant_id": "transit-operator-uuid",
  "device_id": "validator-gate-uuid",
  "idempotency_key": "transit-tap-uuid-001",
  "amount": 0,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CONTACTLESS_EMV",
    "pan_token": "tok_transit_abc",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "VLD00042",
    "serial_number": "SN-VALIDATOR-042",
    "physical_characteristics": "PINPAD_CHIP_CONTACTLESS",
    "authentication_method": "NO_PASSWORD"
  },
  "transit": {
    "transportation_mode": "METRO",
    "transaction_type": "TAP_IN",
    "deferred_authorization": true
  }
}
```

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `debit` (endpoint). DE3 = `002000` (débito)

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "000000",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654327",
  "nsu_terminal": "000129",
  "idempotency_key": "transit-tap-uuid-001",
  "brand": "VISA",
  "product": "debit",
  "input_mode": "CONTACTLESS_EMV",
  "acquirer_id": "CIELO",
  "transit": {
    "transaction_type": "TAP_IN",
    "deferred_authorization": true
  }
}
```

#### Mapeamento ISO8583 Relevante
DE3=`002000` (débito), DE22=`071` (contactless), DE4=`000000000000` (amount=0, diferido), DE55=EMV TLV, DE60=flag de autorização diferida transit

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| `transit` ausente | 400 | `MISSING_REQUIRED_FIELD` |
| `amount` ≠ 0 com TAP_IN | 400 | `INVALID_AMOUNT` |
| `input_mode` ≠ CONTACTLESS_EMV | 400 | `INPUT_MODE_NOT_ALLOWED` |
| BIN não suporta débito | 400 | `PRODUCT_MISMATCH` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.8 — Autorização Transit — TAP_OUT / AGGREGATED / DEBT_RECOVERY

**Endpoint:** `POST /api/v1/debit/authorize`
**MTI ISO8583:** 0100 / 0110
**Transição de estado:** PENDING → AUTHORIZED / DECLINED / TIMEOUT

#### Pré-condições
- Mesmas de 5.7

#### Regras de Negócio Aplicáveis
- `amount` > 0 (valor real calculado)
- `TAP_OUT`: complementa TAP_IN, valor final por distância
- `AGGREGATED`: soma de múltiplos taps. `aggregation_id` obrigatório. ODA mandatória (Mastercard)
- `DEBT_RECOVERY`: `debt_recovery_original_id` obrigatório. Cobrança de dívida pendente

#### Campos Obrigatórios
`merchant_id`, `device_id`, `idempotency_key`, `amount` (> 0), `currency`, `card_data`, `terminal_info`, `transit` (com `transaction_type`, `transportation_mode`, e campos específicos por tipo)

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `debit` (endpoint). DE3 = `002000` (débito)

#### Exemplo de Request (AGGREGATED)

```json
{
  "merchant_id": "transit-operator-uuid",
  "device_id": "validator-gate-uuid",
  "idempotency_key": "transit-agg-uuid-001",
  "amount": 1320,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CONTACTLESS_EMV",
    "pan_token": "tok_transit_abc",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "VLD00042",
    "serial_number": "SN-VALIDATOR-042",
    "physical_characteristics": "PINPAD_CHIP_CONTACTLESS",
    "authentication_method": "NO_PASSWORD"
  },
  "transit": {
    "transportation_mode": "METRO",
    "transaction_type": "AGGREGATED",
    "aggregation_id": "agg-period-uuid-001"
  }
}
```

#### Exemplo de Response

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "112233",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654328",
  "nsu_terminal": "000130",
  "idempotency_key": "transit-agg-uuid-001",
  "brand": "MASTERCARD",
  "product": "debit",
  "input_mode": "CONTACTLESS_EMV",
  "acquirer_id": "REDE",
  "transit": {
    "transaction_type": "AGGREGATED",
    "aggregation_id": "agg-period-uuid-001"
  }
}
```

#### Mapeamento ISO8583 Relevante
DE3=`002000` (débito), DE22=`071` (contactless), DE4=valor real, DE55=EMV TLV, DE60=flags transit. AGGREGATED: ODA mandatória para Mastercard

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| `transit` ausente | 400 | `MISSING_REQUIRED_FIELD` |
| `amount` = 0 com TAP_OUT/AGGREGATED/DEBT_RECOVERY | 400 | `INVALID_AMOUNT` |
| `aggregation_id` ausente em AGGREGATED | 400 | `MISSING_REQUIRED_FIELD` |
| `debt_recovery_original_id` ausente em DEBT_RECOVERY | 400 | `MISSING_REQUIRED_FIELD` |
| BIN não suporta débito | 400 | `PRODUCT_MISMATCH` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.9 — Captura (Capture)

**Endpoint:** `POST /api/v1/capture`
**MTI ISO8583:** 0200 / 0210
**Transição de estado:** AUTHORIZED → CAPTURED

#### Pré-condições
- Transação original no estado `AUTHORIZED`
- `idempotency_key` referencia a autorização original

#### Regras de Negócio Aplicáveis
- Transação deve estar em `AUTHORIZED` (state machine — seção 2.1)
- `amount` ≤ valor autorizado (captura parcial permitida)
- Idempotency: se capture duplicado, retorna resposta cacheada

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da autorização |
| `idempotency_key` | VARCHAR(64) | Nova chave para o capture |
| `original_idempotency_key` | VARCHAR(64) | Chave da autorização original |
| `amount` | BIGINT | Valor a capturar (centavos). ≤ valor autorizado |

#### Campos Derivados
- Não há derivação: `brand`, `product`, `acquirer_id` herdados da autorização original via `original_idempotency_key`

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "idempotency_key": "capture-uuid-001",
  "original_idempotency_key": "cred-avista-uuid-001",
  "amount": 5000
}
```

#### Exemplo de Response

```json
{
  "status": "CAPTURED",
  "authorization_code": "123456",
  "response_code": "00",
  "response_message": "Captured",
  "nsu_acquirer": "987654329",
  "idempotency_key": "capture-uuid-001",
  "original_idempotency_key": "cred-avista-uuid-001",
  "amount": 5000
}
```

#### Mapeamento ISO8583 Relevante
MTI 0200/0210 (financeiro). DE3=processing code da transação original, DE37=RRN da autorização, DE38=authorization_code original

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Transação original não encontrada | 404 | `TRANSACTION_NOT_FOUND` |
| Transação não está em AUTHORIZED | 400 | `INVALID_STATE_TRANSITION` |
| `amount` > valor autorizado | 400 | `AMOUNT_EXCEEDS_LIMIT` |
| Capture duplicado (idempotent) | 200 | Retorna resposta cacheada |
| Adquirente recusa captura | 200 | `DECLINED` |

---

### 5.10 — Cancelamento (Cancel / Void)

**Endpoint:** `POST /api/v1/cancel`
**MTI ISO8583:** 0200 / 0210 (com processing code de cancelamento)
**Transição de estado:** AUTHORIZED → CANCELLED

#### Pré-condições
- Transação original no estado `AUTHORIZED` (pré-captura)

#### Regras de Negócio Aplicáveis
- Apenas transações não capturadas (void pré-captura)
- Cancela 100% do valor autorizado

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da autorização |
| `idempotency_key` | VARCHAR(64) | Nova chave para o cancel |
| `original_idempotency_key` | VARCHAR(64) | Chave da autorização original |

#### Campos Derivados
- Não há derivação: `brand`, `product`, `acquirer_id` herdados da autorização original via `original_idempotency_key`

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "idempotency_key": "cancel-uuid-001",
  "original_idempotency_key": "cred-avista-uuid-001"
}
```

#### Exemplo de Response

```json
{
  "status": "CANCELLED",
  "authorization_code": "123456",
  "response_code": "00",
  "response_message": "Cancelled",
  "nsu_acquirer": "987654330",
  "idempotency_key": "cancel-uuid-001",
  "original_idempotency_key": "cred-avista-uuid-001"
}
```

#### Mapeamento ISO8583 Relevante
MTI 0200/0210 (financeiro com processing code de cancelamento). DE3=cancelamento, DE37=RRN da autorização, DE38=authorization_code original

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Transação original não encontrada | 404 | `TRANSACTION_NOT_FOUND` |
| Transação não está em AUTHORIZED | 400 | `INVALID_STATE_TRANSITION` |
| Transação já capturada (usar refund) | 400 | `INVALID_STATE_TRANSITION` |
| Cancel duplicado (idempotent) | 200 | Retorna resposta cacheada |
| Adquirente recusa cancelamento | 200 | `DECLINED` |

---

### 5.11 — Estorno (Refund)

**Endpoint:** `POST /api/v1/refund`
**MTI ISO8583:** 0200 / 0210 (DE3 com processing code de estorno)
**Transição de estado:** CAPTURED → REFUNDED

#### Pré-condições
- Transação original no estado `CAPTURED` (pós-captura)

#### Regras de Negócio Aplicáveis
- `amount` ≤ valor capturado (estorno parcial permitido)
- Estorno total: `amount` = valor capturado

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da autorização |
| `idempotency_key` | VARCHAR(64) | Nova chave para o refund |
| `original_idempotency_key` | VARCHAR(64) | Chave da autorização original |
| `amount` | BIGINT | Valor a estornar (centavos). ≤ valor capturado |

#### Campos Derivados
- Não há derivação: `brand`, `product`, `acquirer_id` herdados da autorização original via `original_idempotency_key`

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "idempotency_key": "refund-uuid-001",
  "original_idempotency_key": "cred-avista-uuid-001",
  "amount": 5000
}
```

#### Exemplo de Response

```json
{
  "status": "REFUNDED",
  "authorization_code": "123456",
  "response_code": "00",
  "response_message": "Refunded",
  "nsu_acquirer": "987654331",
  "idempotency_key": "refund-uuid-001",
  "original_idempotency_key": "cred-avista-uuid-001",
  "amount": 5000
}
```

#### Mapeamento ISO8583 Relevante
MTI 0200/0210 (financeiro com processing code de estorno). DE3=estorno (processing code específico), DE37=RRN da autorização, DE38=authorization_code original, DE4=valor do estorno

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Transação original não encontrada | 404 | `TRANSACTION_NOT_FOUND` |
| Transação não está em CAPTURED | 400 | `INVALID_STATE_TRANSITION` |
| `amount` > valor capturado | 400 | `AMOUNT_EXCEEDS_LIMIT` |
| Refund duplicado (idempotent) | 200 | Retorna resposta cacheada |
| Adquirente recusa estorno | 200 | `DECLINED` |

---

### 5.12 — Blind Reversal (Cross-Cell Failover)

**Endpoint:** `POST /api/v1/reverse`
**MTI ISO8583:** 0400 / 0410
**Transição de estado:** (qualquer) → REVERSED

#### Pré-condições
- SDK (Muninn) detectou timeout ou falha de conexão com Home Cell
- SDK fez failover para Spare Cell
- Header `x-failover-origin` presente com Cell de origem

#### Regras de Negócio Aplicáveis
- `merchant_id` do certificado mTLS deve coincidir com `merchant_id` do payload
- Mesma `idempotency_key` da transação original — previne reversal duplicado
- Apenas `authorize` (não se aplica a capture/refund)
- Cell-02 envia 0400 Void à adquirente **sem consultar DB da Cell-01** (que está offline)

#### Fluxo

1. SDK envia transação para Cell-01 → timeout.
2. SDK faz failover para Cell-02: `POST /api/v1/reverse` + `x-failover-origin: cell-01`.
3. Cell-02 valida mTLS.
4. Cell-02 envia 0400 Void à adquirente.
5. Resultado registrado como `REVERSED` no PG da Cell-02.
6. Evento publicado no Kafka para reconciliação.

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da transação original |
| `idempotency_key` | VARCHAR(64) | Mesma chave da transação original |

**Header:** `x-failover-origin: cell-<id>`

#### Campos Derivados
- Não há derivação: reversal cego envia 0400 à adquirente sem consultar dados da transação original (Cell de origem offline)

#### Exemplo de Request

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "idempotency_key": "cred-avista-uuid-001"
}
```

**Headers:**
```
x-failover-origin: cell-01
Content-Type: application/json
```

#### Exemplo de Response

```json
{
  "status": "REVERSED",
  "response_code": "00",
  "response_message": "Reversed",
  "nsu_acquirer": "987654332",
  "idempotency_key": "cred-avista-uuid-001",
  "failover_origin": "cell-01",
  "processed_by": "cell-02"
}
```

#### Mapeamento ISO8583 Relevante
MTI 0400/0410 (reversal/void). DE3=processing code original, DE37=RRN (se disponível), DE38=authorization_code (se disponível). Nota: blind reversal pode não ter DE38 se autorização original não completou

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Header `x-failover-origin` ausente | 400 | `MISSING_REQUIRED_FIELD` |
| `merchant_id` não confere com certificado mTLS | 401 | `UNAUTHORIZED` |
| Adquirente recusa reversal | 200 | `DECLINED` |
| Reversal duplicado (idempotent) | 200 | Retorna resposta cacheada |

---

## 6. Jornadas de Sincronização (Vanir → Huginn)

### 6.1 — Recebimento de Tabelas EMV (BINs → Cache L1)

**Trigger:** Evento Kafka `MasterDataChanged` no topic `bifrost.masterdata.changes`
**Origem:** [Vanir](vanir.md) (alteração na tabela de BINs)
**Destino:** Cache L1 Caffeine do Huginn

**Fluxo:**

1. Vanir altera tabela de BINs (POST/PUT `/api/v1/tables/bins`).
2. Vanir publica `MasterDataChanged` no Kafka Global.
3. Huginn (consumer) recebe evento → invalida entrada no cache L1 Caffeine.
4. Próxima transação faz cache miss L1 → consulta Dragonfly L2 → se miss, consulta PG.
5. Cache L1 reconstruído com novos dados de BIN.

**Dados envolvidos:** 10 campos da tabela de BINs (ver [Vanir — Tabela de BINs](vanir.md#tabela-de-bins-bank-identification-numbers)).

**Impacto:** Derivação de `brand`, validação de `product_type`, roteamento. Se cache desatualizado, risco de `PRODUCT_MISMATCH` incorreto ou roteamento para adquirente errada.

**Contingência:** Se Kafka indisponível, cache L1 serve dados stale por até 30s (TTL). Kafka fallback no Vanir garante entrega eventual.

### 6.2 — Recebimento de Contexto de Merchant/Terminal

**Trigger:** Eventos Kafka `MerchantUpdated`, `MerchantSuspended`, `DeviceActivated` no topic `bifrost.masterdata.changes`
**Origem:** [Vanir](vanir.md)
**Destino:** Cache L1 Caffeine do Huginn

**Fluxo:**

1. Vanir atualiza merchant/device (status, configurações).
2. Vanir publica evento no Kafka Global.
3. Huginn invalida cache L1 do merchant/device afetado.
4. Próxima transação recarrega contexto atualizado.

**Dados envolvidos:** Status do merchant (ativo/suspenso), device vinculado, `is_payment_facilitator`, `max_installments`, `max_amount`, rota default.

**Impacto:** Se merchant suspenso, próxima transação retorna `MERCHANT_INACTIVE`. Se device desvinculado, retorna `DEVICE_NOT_FOUND`.

### 6.3 — Recebimento de Routing Rules

**Trigger:** Evento Kafka `MasterDataChanged` no topic `bifrost.masterdata.changes`
**Origem:** [Vanir](vanir.md) (alteração em regras de roteamento)
**Destino:** Cache L1 Caffeine do Huginn

**Fluxo:**

1. Operador cria/atualiza regra no Vanir.
2. [Svalinn](svalinn.md) assina a regra (ES256).
3. Vanir publica `MasterDataChanged` no Kafka.
4. Huginn invalida regras no cache L1.
5. Próxima avaliação carrega regras atualizadas.
6. Verificação de assinatura ES256 — regra com assinatura inválida é rejeitada.

**Dados envolvidos:** Regras JSON com `rule_id`, `type`, `priority`, `conditions`, `actions`, `signature`.

**Impacto:** Alteração de roteamento de adquirente, novos limites de valor, bloqueio de BINs.

---

## 7. Dependências

### Hard (Obrigatórias)

- PostgreSQL local da Cell (journal)
- Dragonfly do Stamp (cache L2 compartilhado)

### Soft (Degradáveis)

- Kafka Global (centralização async — `kafka_fallback` absorve indisponibilidade)
- [Vanir](vanir.md) (tabela de BINs via Kafka `MasterDataChanged` → cache L1. Se Kafka indisponível, cache L1 serve por até 30s TTL)
- Adquirentes (ISO8583)

### Contingência

- SiP buffer absorve indisponibilidade do DB (state machine: HEALTHY → DEGRADED → DRAINING → HEALTHY)
- Caffeine L1 absorve indisponibilidade do Dragonfly por até 30s
- `kafka_fallback` absorve indisponibilidade do Kafka

---

## 8. Interfaces (Resumo de Endpoints)

### Endpoints Expostos (REST/JSON)

**Autorização por produto:**

| Endpoint | Método | Descrição | SLO Latência (p95) | SLO Disponibilidade |
| :--- | :--- | :--- | :--- | :--- |
| `/api/v1/credit/authorize` | POST | Autorização crédito (aceita `installments`) | < 150ms | 99.95% |
| `/api/v1/debit/authorize` | POST | Autorização débito | < 150ms | 99.95% |
| `/api/v1/voucher/authorize` | POST | Autorização voucher/benefício | < 150ms | 99.95% |

**Operações pós-autorização:**

| Endpoint | Método | Descrição | SLO Latência (p95) | SLO Disponibilidade |
| :--- | :--- | :--- | :--- | :--- |
| `/api/v1/capture` | POST | Captura de transação | < 150ms | 99.95% |
| `/api/v1/cancel` | POST | Cancelamento (void pré-captura) | < 150ms | 99.95% |
| `/api/v1/refund` | POST | Estorno (pós-captura) | < 150ms | 99.95% |
| `/api/v1/reverse` | POST | Blind reversal (cross-cell) | < 150ms | 99.95% |
| `/admin/audit/events` | GET | Consulta de auditoria | < 500ms | 99.9% |

> **Por que endpoints separados por produto?** Observabilidade nativa (métricas por path), rate limiting granular (token bucket por path), validação simplificada (handler sabe o que aceitar), contratos OpenAPI distintos. Capture/cancel/refund/reverse são genéricos porque operam sobre transação existente.

**Headers obrigatórios:**

| Header | Formato | Descrição |
| :--- | :--- | :--- |
| `X-Bifrost-Idempotency-Key` | UUIDv4 ou string até 64 chars | Garantia de exactly-once |
| `x-failover-origin` | `cell-<id>` | Apenas em `/api/v1/reverse` |

### Consome (Requires)

| Origem | Interface | Protocolo | Propósito |
| :--- | :--- | :--- | :--- |
| PostgreSQL | JDBC (local à Cell) | SQL | Log transacional + dados de contexto |
| Dragonfly | `GET/SET context:*` | RESP | Cache L2 (contexto, idempotency, routing rules) |
| Kafka | Producer: `bifrost.transactions.<stamp>.<cell>` | Kafka protocol | Centralização de transações |
| Kafka | Consumer: `bifrost.masterdata.changes` | Kafka protocol | Invalidação de cache L1 |
| Adquirentes | Conexão TCP direta | ISO 8583 | Autorização/captura junto a bandeiras |
