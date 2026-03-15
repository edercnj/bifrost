---
service: huginn
version: v8.0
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

- Processamento de transações: authorize (por produto: credit, debit, voucher), confirm (X202), undo (desfazimento X420), refund (estorno), reverse (blind reversal X400).
- Módulo de protocolo EMV/BIN/CAPK (`huginn-protocol-module`) — resolve tabelas EMV, valida BIN ranges, gerencia CAPK. Deriva `brand` e `product_type` a partir da tabela de BINs (sem necessidade de envio no payload).
- Routing Rules Engine — seleção de adquirente e validação de negócio via regras declarativas JSON (assinadas pelo [Svalinn](svalinn.md)).
- Cache L1 in-process (Caffeine) com invalidação via eventos Kafka (`MasterDataChanged`) — cachea contexto de merchant/device e regras de roteamento.
- Stand-in Processing (SiP) — buffer em PVC local criptografado para contingência.
- Conexão com adquirentes via ISO 8583 / TCP com connection pool persistente (keep-alive) e circuit breaker por adquirente (Resilience4j). Cada adquirente opera em bulkhead isolado — falha em uma adquirente não impacta as demais.
- Registro de transações em tabela append-only particionada (`payment_events`) para auditoria. Publicação assíncrona no Kafka Global via Outbox Pattern (a própria `payment_events` é o outbox).

### Stack Tecnológico

| Componente           | Tecnologia                       | Detalhes                                                                           |
| :------------------- | :------------------------------- | :--------------------------------------------------------------------------------- |
| **Runtime**          | Java 21 / Quarkus 3.x            | Stateless. Deployment como `huginn-core` dentro de cada Cell.                      |
| **Banco**            | PostgreSQL 16+ (por Cell)        | Instância dedicada gerenciada por CloudNativePG. Tabela `payment_events`.          |
| **Cache L1**         | Caffeine (in-process)            | `max-size: 10000`, `ttl: 30s`. Hot set only (~10-15MB/pod). Invalidado por `MasterDataChanged` via Kafka. |
| **Cache L2**         | Dragonfly (RESP, por Stamp)      | 1 instância compartilhada por Stamp. Cache puro LRU. Proteção de DB contra thundering herd.  |
| **Mensageria**       | Kafka Global (KRaft)             | Publica transações para centralização. Consome eventos de Master Data para invalidação de cache. |
| **Outbox Publisher**  | Background thread (Quarkus `@Scheduled`) | Outbox Pattern: `payment_events` é o outbox. Polling a cada 100ms, batch de 100. Elimina `kafka_fallback` e desacopla Kafka do hot path. |
| **ISO 8583**         | [b8583](https://github.com/bifrost-project/b8583.git) (`com.bifrost:b8583`) | Pack/unpack ISO8583. Suporta ISO 1987/1993/2021 via Dialects configuráveis por adquirente. |
| **Protocolo legado** | ISO 8583 / TCP                    | Comunicação com adquirentes (Cielo, Rede, Stone, etc.). Versão ISO configurável por adquirente (1987=0xxx, 1993=1xxx, 2021=xxx). |
| **Connection Pool**  | Pool TCP persistente (por adquirente, por Cell) | Keep-alive com health probing via X800 (echo). `min_idle: 2`, `max_active: 50`, `idle_timeout: 300s`, `validation_interval: 30s`. Warmup no startup. |
| **Circuit Breaker**  | Resilience4j (por adquirente)    | Cada adquirente tem circuit breaker independente + bulkhead (thread isolation). Previne cascading failure. |
| **SiP buffer**       | PVC local criptografado (AES-256-GCM) | Buffer de contingência em disco. Key via Vault Transit (envelope encryption). Risk-based authorization por merchant. |

### Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Append-Only Log:** transações registradas em `payment_events` (somente INSERT). Auditoria e rastreabilidade garantidas por RBAC + `idempotency_key`.
- **Locality-Aware:** processamento na região do Home Stamp do Merchant. Sem transações síncronas intercontinentais.
- **Survival Unit:** opera isoladamente com dependências mínimas (PG local + cache).
- **Circuit Breaker (por Adquirente):** cada adquirente possui circuit breaker independente (Resilience4j, sliding window COUNT_BASED 20 calls, 50% failure threshold). Bulkhead por adquirente (max 200 concurrent calls) isola falhas — uma adquirente degradada não consome recursos das demais. Circuit breaker do PostgreSQL local ativa SiP quando aberto.
- **Outbox Pattern:** após INSERT no PG, a transação já está persistida. Um Outbox Publisher (background thread, polling 100ms) lê `payment_events` e publica no Kafka Global. Kafka está fora do hot path — latência do authorize não depende do Kafka. Elimina a tabela `kafka_fallback` (a própria `payment_events` é o outbox durável).
- **Connection Pool Persistente:** conexões TCP com adquirentes são reutilizadas via pool (keep-alive). Health probing via X800 (echo test ISO8583). Warmup no startup antes de aceitar tráfego.

### Localização

Dentro de cada **Cell** em Stamps Regionais (Nível 3). Deployment: `huginn-core` (stateless, com PVC para SiP buffer).

---

## 2. Regras de Negócio

### 2.1 Transaction State Machine

Cada transação segue uma máquina de estados explícita baseada no modelo **single-message TEF brasileiro** (ciclo de 3 pernas: X200 → X210 → X202). Transições inválidas são rejeitadas pelo domain layer (código Java) antes de qualquer persistência.

> **Convenção de MTI genérico (X-notation):** Este documento usa `X` no lugar do primeiro dígito do MTI para ser agnóstico à versão ISO. A versão real (1987=`0xxx`, 1993=`1xxx`, 2021=`xxx`) é configurada por adquirente via Dialects na b8583. Exemplo: `X200` = `0200` (ISO 1987) = `1200` (ISO 1993) = `200` (ISO 2021).

```mermaid
stateDiagram-v2
    [*] --> PENDING: X200 enviado à adquirente

    PENDING --> APPROVED: X210 response_code 00
    PENDING --> DECLINED: X210 recusou / regra bloqueou
    PENDING --> TIMEOUT: context deadline excedido

    APPROVED --> CONFIRMED: X202 confirmação enviada
    APPROVED --> UNDONE: X420 desfazimento (antes da confirmação)
    APPROVED --> REVERSED: X400 blind reversal (cross-cell)

    CONFIRMED --> REFUNDED: X200 estorno (pós-liquidação)

    DECLINED --> [*]
    TIMEOUT --> [*]
    UNDONE --> [*]
    REVERSED --> [*]
    CONFIRMED --> [*]
    REFUNDED --> [*]
```

**Tabela de MTIs por Versão ISO (b8583 Dialects):**

| MTI Genérico | ISO 1987 (0xxx) | ISO 1993 (1xxx) | ISO 2021 (xxx) | Descrição |
| :--- | :--- | :--- | :--- | :--- |
| X200 | 0200 | 1200 | 200 | Financial Transaction Request |
| X210 | 0210 | 1210 | 210 | Financial Transaction Response |
| X202 | 0202 | 1202 | 202 | Financial Transaction Advice (confirmação) |
| X220 | 0220 | 1220 | 220 | Financial Transaction Advice (acquirer) |
| X400 | 0400 | 1400 | 400 | Reversal Request |
| X410 | 0410 | 1410 | 410 | Reversal Response |
| X420 | 0420 | 1420 | 420 | Reversal Advice |
| X430 | 0430 | 1430 | 430 | Reversal Advice Response |

> A versão ISO é configurável por adquirente via Dialects na b8583 (ver documentação do [repositório](https://github.com/bifrost-project/b8583.git)).

**Estados:**

| Estado | Descrição | Terminal? |
| :--- | :--- | :--- |
| `PENDING` | X200 enviada, aguardando X210 da adquirente | Não |
| `APPROVED` | Adquirente aprovou (X210 recebido, `response_code: 00`). Aguardando confirmação X202 | Não |
| `CONFIRMED` | Ciclo completo — X202 enviada. Transação financeiramente efetivada. Elegível para estorno | Sim |
| `DECLINED` | Adquirente recusou ou regra de negócio bloqueou | Sim |
| `TIMEOUT` | Context deadline excedido (tiered: 14s card-present, 32s CNP, 7s transit — ver seção 3.1). SDK pode retentar com mesma `idempotency_key` | Sim |
| `UNDONE` | Desfazimento (X420) executado antes da confirmação. Transação anulada | Sim |
| `REVERSED` | Blind reversal (X400) executado via cross-cell failover | Sim |
| `REFUNDED` | Estorno pós-liquidação emitido | Sim |

**Transições válidas:**

| De → Para | Operação | MTI | Condição |
| :--- | :--- | :--- | :--- |
| PENDING → APPROVED | authorize | X200/X210 | Adquirente retorna `response_code: 00` |
| PENDING → DECLINED | authorize | X200/X210 | Adquirente retorna código de recusa, ou regra de validação bloqueia |
| PENDING → TIMEOUT | authorize | X200/— | Context deadline excedido (ver seção 3.1 — Timeout Cascade) |
| APPROVED → CONFIRMED | confirm | X202 | Confirmação enviada após receber X210 com sucesso |
| APPROVED → UNDONE | undo | X420 | Desfazimento antes da confirmação (ex: erro no PDV, falha de impressão) |
| APPROVED → REVERSED | reverse | X400 | Blind reversal cross-cell (SDK detectou timeout na Home Cell) |
| CONFIRMED → REFUNDED | refund | X200/X210 | Estorno pós-liquidação. Valor ≤ valor confirmado |

> **Nota:** Não existe estado `SETTLED`. Liquidação não é responsabilidade do Huginn (gateway puro).
>
> **Ausência de X202 (confirmação):** O comportamento da adquirente quando não recebe a X202 dentro do timeout varia por adquirente: algumas executam auto-reversal (desfazem a transação), outras auto-confirmam (efetivam a transação sem X202). Huginn deve tratar ambos os cenários na reconciliação, consultando o comportamento configurado por adquirente.

### 2.2 Validações de Negócio

**Validações de Autorização (authorize):**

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

**Validações de Pós-Autorização (undo, refund, reverse) — Transaction Ownership:**

| Validação | Fonte de Dados | Resposta se Falhar |
| :--- | :--- | :--- |
| mTLS cert binding: `merchant_id` no certificado == `merchant_id` no payload | Certificado X.509 | 401 `CERT_MISMATCH` |
| **Transaction Ownership:** transação original pertence ao `merchant_id` autenticado | PG: `WHERE idempotency_key = ? AND merchant_id = ?` | 404 `TRANSACTION_NOT_FOUND` |
| Estado da transação permite a operação solicitada | PG: `status` da transação original | 400 `INVALID_STATE_TRANSITION` |

> **Regra de Ownership obrigatória:** Toda consulta a transações originais (undo, refund, reverse) DEVE filtrar por `merchant_id` autenticado (extraído do certificado mTLS, não do payload). Isso garante que um merchant não pode operar sobre transações de outro merchant, mesmo que conheça a `idempotency_key`. O filtro `merchant_id` vem do certificado (trusted source), não do body (untrusted source).
>
> **Granularidade intra-merchant:** Qualquer device vinculado ao mesmo `merchant_id` pode operar sobre qualquer transação daquele merchant. Isso é by design — um operador no caixa 2 pode desfazer uma transação do caixa 1 (cenário: supervisor cancela venda). Se um merchant precisar restringir operações por device (ex: device X só pode desfazer transações que ele mesmo criou), isso é configurável via Routing Rules `VALIDATION` com condição `device_id == original_device_id`.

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
| **ROUTING** | Seleção estática de adquirente | `card.brand == VISA && amount > 10000 → CIELO` |
| **VALIDATION** | Bloqueio por regra de negócio | `amount > max_limit → BLOCK`, `bin IN restricted_list → BLOCK` |
| **COST_OPTIMIZED** | Seleção dinâmica de adquirente por menor custo / maior aprovação | Avalia candidatos e seleciona por score composto (custo + approval rate + latência) |

**Contrato da Regra:**

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `rule_id` | VARCHAR | Identificador único da regra |
| `version` | SEMVER | Versionamento semântico |
| `type` | ENUM | `ROUTING` (seleção estática), `VALIDATION` (bloqueio) ou `COST_OPTIMIZED` (seleção dinâmica por custo/approval) |
| `priority` | INTEGER | Menor = maior prioridade. Primeira match vence |
| `conditions` | ARRAY | Lista de condições com `field` (`card.brand`, `transaction.amount`, etc.), `operator` (`EQUALS`, `GREATER_THAN`, `IN`, `NOT_IN`), `value` |
| `actions` | ARRAY | Lista de ações com `type` (`SET_ACQUIRER`, `BLOCK`), `value`. Ignorado se `type=COST_OPTIMIZED` |
| `candidates` | ARRAY | Apenas para `COST_OPTIMIZED`. Lista de `{ acquirer, weight }`. Weight = override manual (0 = sem override, >0 = percentual mínimo garantido) |
| `optimization` | ENUM | Apenas para `COST_OPTIMIZED`. `LOWEST_COST`, `HIGHEST_APPROVAL`, `BALANCED` |
| `signature` | STRING | Assinatura ES256 pelo [Svalinn](svalinn.md). Regra com assinatura inválida é rejeitada |

**Pipeline de Avaliação:**

1. **Carregamento:** regras cacheadas no L1 com refresh-ahead (ver seção 3.12), invalidadas via Kafka `MasterDataChanged`.
2. **Verificação de assinatura:** ES256 ([Svalinn](svalinn.md)). Regra com assinatura inválida é rejeitada.
3. **Avaliação VALIDATION:** regras de bloqueio avaliadas primeiro (fail-fast). Determinístico, sem sandbox.
4. **Avaliação ROUTING / COST_OPTIMIZED:** regras de roteamento avaliadas por prioridade. Primeira match vence.
   - Se match é `ROUTING` → adquirente fixa (comportamento estático).
   - Se match é `COST_OPTIMIZED` → avalia candidatos por scoring dinâmico (ver abaixo).
5. **Fallback:** se nenhuma regra de ROUTING/COST_OPTIMIZED casar, usa rota default do merchant (configurada no [Vanir](vanir.md)).

**Scoring Dinâmico (regras `COST_OPTIMIZED`):**

Para cada candidato na lista `candidates`, o Huginn calcula:

```
score(acquirer) = (1 - cost_bps / 10000) × approval_rate × (1 - slow_call_rate)
```

Onde:
- `cost_bps` — custo em basis points, obtido da Acquirer Cost Table (cacheada no L1, gerenciada pelo [Vanir](vanir.md), assinada pelo [Svalinn](svalinn.md))
- `approval_rate` — taxa de aprovação por {adquirente, produto, brand} em sliding window de 1h (Caffeine L1, dados derivados localmente)
- `slow_call_rate` — taxa de chamadas lentas do circuit breaker da adquirente (Resilience4j, ver seção 3.11)

O candidato com maior score vence. Se `weight > 0`, o peso garante percentual mínimo de tráfego para a adquirente (ex: `weight: 20` = pelo menos 20% do tráfego, para mínimo contratual). Em cold start (dados insuficientes), fallback para ordem dos candidates.

**Acquirer Cost Table (gerenciada pelo [Vanir](vanir.md)):**

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `acquirer_id` | VARCHAR(20) | Adquirente |
| `product` | ENUM | `credit`, `debit`, `voucher` |
| `brand` | VARCHAR(20) | Bandeira (VISA, MASTER, ELO, etc.) |
| `installments_range` | VARCHAR(10) | Faixa de parcelas (`1`, `2-6`, `7-12`) |
| `volume_tier` | ENUM | `LOW`, `MEDIUM`, `HIGH` (faixa de volume mensal) |
| `cost_bps` | INTEGER | Custo em basis points (ex: 50 = 0.50%) |
| `effective_date` | DATE | Vigência do contrato |
| `signature` | STRING | Assinatura ES256 pelo [Svalinn](svalinn.md) |

> A tabela é atualizada mensalmente (ou sob demanda quando contratos mudam). Cacheada no L1 do Huginn com invalidação via `MasterDataChanged`. Assinada pelo [Svalinn](svalinn.md) para integridade.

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
| Dragonfly L2 | chave composta merchant_id + idempotency_key | 24h | Fast path — evita hit no PG para duplicatas recentes |
| PostgreSQL | `idempotency_key` UNIQUE constraint | Permanente (append-only) | Garantia final — previne duplicata mesmo após cache expirar |

---

## 3. Especificações de Plataforma

### 3.1 Timeouts & Circuit Breakers

**Cadeia de Timeouts (Timeout Cascade) — Tiered por Cenário**

Em transações financeiras, cada camada precisa de tempo para receber a resposta da camada abaixo, processar e devolver. O timeout mais curto fica na ponta (adquirente) e cresce em direção ao cliente (Muninn). Isso garante que cada camada receba uma resposta adequada (sucesso, erro ou timeout) da camada inferior, evitando respostas órfãs e reconciliação desnecessária.

O timeout é **tiered por cenário** — derivado automaticamente do `input_mode` do payload, sem campo adicional no request:

| Cenário | Input Modes | Socket Timeout (T) | Context Deadline (T+2s) | SDK Timeout (T+5s) | Justificativa |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Card-Present** | `CHIP_EMV`, `CONTACTLESS_EMV`, `MAGNETIC_STRIPE`, `FALLBACK_MAGNETIC` | 12s | 14s | 17s | Cliente no POS, experiência < 5s ideal, < 17s máximo tolerável |
| **Card-Not-Present** | `TYPED` | 30s | 32s | 35s | Ambiente online, tolerância maior |
| **Transit** | `CONTACTLESS_EMV` + `transit != null` | 5s | 7s | 10s | Validador de transporte, passageiro em movimento |

> **Regra fundamental:** `Socket Timeout < Context Deadline < SDK Timeout`. Se essa ordem for invertida, o Huginn pode retornar 504 antes de receber a resposta da adquirente (gerando respostas órfãs) ou o Muninn pode timeout antes do Huginn responder (gerando retentativas desnecessárias).

**Derivação Automática do Cenário:**

O Huginn seleciona o tier de timeout automaticamente:
1. Se `input_mode` é `TYPED` → **Card-Not-Present** (timeouts longos)
2. Se `input_mode` é `CONTACTLESS_EMV` e campo `transit` presente → **Transit** (timeouts agressivos)
3. Demais `input_mode` → **Card-Present** (timeouts curtos)

O Socket Timeout (T) é adicionalmente configurável por adquirente (override) — cada adquirente pode ter tempos de resposta diferentes. O tier define o **máximo**; o override por adquirente define o **efetivo** (menor dos dois). O Context Deadline e o SDK Timeout são derivados de T automaticamente.

**Early Timeout Warning:** Se a adquirente não responde em 80% do socket timeout (ex: 9.6s para card-present), o Huginn emite `huginn_acquirer_slow_response{acquirer}`. Isso alimenta o circuit breaker (seção 3.11) e o scoring de approval rate (seção 2.4).

O Muninn recebe o SDK Timeout como parte da configuração de inicialização distribuída pelo [Vanir](vanir.md) (campo `sdk_timeout_seconds` no contexto do merchant/device). O Vanir deve suportar valores por cenário (card-present: 17s, CNP: 35s, transit: 10s).

**Demais Timeouts e Circuit Breakers:**

| Timeout | Valor | Escopo | Comportamento |
| :--- | :--- | :--- | :--- |
| **Circuit Breaker Threshold (DB)** | 3 falhas consecutivas | Huginn ↔ PostgreSQL | Ativa SiP mode |
| **Circuit Breaker Half-Open (DB)** | 10s | Huginn ↔ PostgreSQL | Probe de health para tentar fechar o circuito |
| **Circuit Breaker (Adquirente)** | 50% failure rate (sliding window 20 calls) | Huginn ↔ Adquirente (por adquirente) | Fail-fast para failover_acquirer. Ver seção 3.11 |
| **Cache L1 TTL (safety net)** | 120s | Caffeine (in-process) | Invalidação primária via Kafka `MasterDataChanged`. TTL é safety net. Refresh-ahead a 100s (ver seção 3.12) |
| **Cache L2 TTL** | 3600s | Dragonfly (por Stamp) | LRU eviction |

### 3.2 Retry Logic & Failover (Huginn → Adquirente)

| Tipo de Erro | Retries | Backoff | Ação |
| :--- | :--- | :--- | :--- |
| 5xx / Timeout da adquirente | 2 | Exponencial + jitter | No 3º falha: failover para rota alternativa (se configurada nas Routing Rules) |
| 4xx / Erro lógico (recusa) | 0 | — | Fail fast. Retorna `DECLINED` ao SDK |
| Circuit Breaker aberto (adquirente) | 0 | — | Failover **imediato** para `fallback_acquirer` (sem gastar retries). Se ambas em OPEN → fail-fast 502 |
| Circuit Breaker aberto (DB) | 0 | — | Ativa SiP mode (seção 3.4) |

**Backoff:** Exponencial com jitter. ~1s no primeiro retry, ~2s no segundo.

**Failover de rota:** se a Routing Rules Engine tiver rota alternativa configurada (`fallback_acquirer`), Huginn tenta a segunda rota após esgotar retries da primeira. Se a adquirente primária está com circuit breaker OPEN, o failover é **imediato** (sem retry na primária). Limitado a 1 failover (evita cascata).

### 3.3 Rate Limiting & Backpressure

| Limite | Escopo | Mecanismo | Valor Default |
| :--- | :--- | :--- | :--- |
| TPS por Cell | Infraestrutura | Ingress Controller + K8s HPA | Configurável por Stamp |
| RPS por Merchant | Negócio | Token bucket (Caffeine in-process) | Configurável por merchant (Vanir) |
| Max body size | Segurança | Quarkus config | 64KB |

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

**Parâmetros de Drenagem (Adaptive Throttling):**

O drain rate adapta ao estado do DB que está se recuperando, consultando `pg_stat_activity`:

| Estado do DB | Drain Rate | Justificativa |
| :--- | :--- | :--- |
| Connections < 50% do max | 50 req/s | DB saudável, drena rápido |
| Connections 50-80% do max | 10 req/s | DB sob carga moderada |
| Connections > 80% do max | 2 req/s | DB sob pressão — prioriza tráfego live |

| Parâmetro | Valor | Justificativa |
| :--- | :--- | :--- |
| **Batch size** | 50 registros | Controle de memória |
| **CPU threshold** | 70% | Pausa drenagem se CPU alta — prioriza tráfego live |
| **Drain deadline** | 2h | Se buffer não drenar em 2h → alerta P0 |
| **Live traffic priority** | Sim | Se latência de INSERT live excede 2x baseline → pausa drenagem |

**Regras do SiP (Risk-Based Authorization):**

| Regra | Descrição |
| :--- | :--- |
| Transações em SiP | Apenas `authorize` com valor ≤ `sip_max_amount` do merchant (configurável no [Vanir](vanir.md)) |
| Risk tier do merchant | Merchant com histórico > 6 meses e chargeback rate < 0.1% → `sip_max_amount` = 2x ticket médio. Merchant novo (< 3 meses) → 50% do limite global. Merchant `high_risk` → SiP desabilitado (fail-fast) |
| Ceiling global | Teto máximo absoluto independente do perfil (ex: R$ 10.000) — limita exposição total |
| Encriptação do buffer | AES-256-GCM (AEAD). Key Derivation: HKDF-SHA256 via Vault Transit (envelope encryption). IV aleatório por registro. Key rotation: 24h ou 10k registros |
| Secure Deletion | Após drenagem: blocos criptografados são sobrescritos (não apenas deletados) e DEK é destruída |
| Drenagem | Idempotency-based: `idempotency_key` garante exactly-once na reconciliação |
| Backpressure | Buffer > 90% → rejeita novas transações (503). Retoma abaixo de 70% |

### 3.5 X202 Store-and-Forward (Confirmação Resiliente)

A X202 (confirmação) fecha o ciclo transacional com a adquirente. Se a X202 se perde (pod crash, network failure), a adquirente pode auto-reversar (perda de receita) ou auto-confirmar (risco financeiro). O Huginn implementa store-and-forward resiliente para garantir entrega.

**Tabela `pending_confirmations`:**

```sql
CREATE TABLE pending_confirmations (
    id              BIGSERIAL PRIMARY KEY,
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    acquirer_id     VARCHAR(20) NOT NULL,
    iso_message     BYTEA NOT NULL,        -- X202 serializada (b8583)
    attempts        SMALLINT DEFAULT 0,
    next_retry_at   TIMESTAMPTZ NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    confirmed_at    TIMESTAMPTZ            -- NULL até confirmação
);
```

**Fluxo:**

1. Huginn recebe X210 com aprovação → INSERT em `payment_events` (APPROVED) + INSERT em `pending_confirmations` (mesma transação DB — sem I/O adicional).
2. SDK sinaliza conclusão (impressão ok) → Huginn tenta enviar X202 imediatamente.
3. Se envio sucesso → UPDATE `pending_confirmations SET confirmed_at = NOW()`.
4. Se envio falha → registro permanece com `confirmed_at = NULL`.

**Retry Scheduler (Quarkus `@Scheduled`, 5s interval):**

Consulta `pending_confirmations WHERE confirmed_at IS NULL AND next_retry_at <= NOW()` e retransmite.

| Tentativa | Delay | Acumulado |
| :--- | :--- | :--- |
| 1 | 5s | 5s |
| 2 | 10s | 15s |
| 3 | 20s | 35s |
| 4 | 40s | 75s |
| 5 | 80s | ~2.5min |
| 6-10 | 300s (cada) | ~20min total |

Após 10 tentativas (~20min): marca como `FAILED`, publica evento `ConfirmationFailed` no Kafka para reconciliação operacional.

**Pod Death Recovery:** Se o pod morre entre APPROVED e envio da X202, o scheduler de outro pod da mesma Cell pega o registro pendente (tabela compartilhada no PG da Cell).

**Cleanup:** Registros com `confirmed_at IS NOT NULL` são elegíveis para archive após 7 dias (partição cold ou DELETE — a confirmação já está registrada em `payment_events` como CONFIRMED).

---

### 3.6 Modelo de Dados (`payment_events`)

Tabela append-only (somente INSERT), **particionada por range temporal** (diário). Registro imutável de todas as operações transacionais. Também funciona como **outbox** para publicação assíncrona no Kafka Global.

**Regra de Segurança:** RBAC restrito — role de escrita tem apenas permissão INSERT. Nenhuma role possui UPDATE ou DELETE. Requisito de auditoria e compliance PCI-DSS.

**Particionamento:**

```sql
CREATE TABLE payment_events (
    id              BIGSERIAL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    idempotency_key VARCHAR(64) NOT NULL,
    -- demais campos (ver abaixo)...
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

-- Partições diárias (criadas automaticamente via pg_partman)
CREATE TABLE payment_events_20260314
    PARTITION OF payment_events
    FOR VALUES FROM ('2026-03-14') TO ('2026-03-15');
```

- **pg_partman** cria partições futuras automaticamente (7 dias à frente)
- Partições antigas (> 90 dias) são detached e arquivadas (pg_dump + object storage)
- UNIQUE constraint em `idempotency_key` é local à partição: `UNIQUE (idempotency_key, created_at)`. Para idempotency de 24h, a consulta atinge no máximo 2 partições (hoje + ontem)

**Campos principais:**

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | BIGSERIAL | PK | Identificador sequencial |
| `operation` | VARCHAR(20) | Sim | `authorize`, `confirm`, `undo`, `refund`, `reverse` |
| `status` | VARCHAR(20) | Sim | Estado da transação (conforme state machine seção 2.1): `PENDING`, `APPROVED`, `CONFIRMED`, `DECLINED`, `TIMEOUT`, `UNDONE`, `REVERSED`, `REFUNDED` |
| `idempotency_key` | VARCHAR(64) | Sim (UNIQUE) | Chave de idempotência |
| `merchant_id` | VARCHAR(36) | Sim | Identificador do merchant |
| `device_id` | VARCHAR(36) | Sim | Identificador do device |
| `stamp_id` | VARCHAR(36) | Sim | Stamp onde a transação foi processada |
| `amount` | BIGINT | Sim | Valor em centavos |
| `currency` | VARCHAR(3) | Sim | ISO 4217 (BRL, USD) |
| `product` | VARCHAR(10) | Sim | `credit`, `debit`, `voucher` (derivado do endpoint) |
| `input_mode` | VARCHAR(20) | Sim | Modo de entrada do cartão |
| `brand` | VARCHAR(20) | Sim | Bandeira derivada (BIN table / tag 84 AID) |
| `pan_token` | VARCHAR(64) | Sim | Token do cartão (nunca PAN real) |
| `installments_qty` | INTEGER | Não (default=1) | Número de parcelas |
| `installments_type` | VARCHAR(20) | Condicional | Tipo de parcelamento |
| `authorization_code` | VARCHAR(6) | Condicional | Código de autorização da adquirente (DE38) |
| `nsu_acquirer` | VARCHAR(20) | Condicional | NSU da adquirente |
| `nsu_terminal` | VARCHAR(20) | Condicional | STAN do terminal (DE11) |
| `acquirer_id` | VARCHAR(20) | Condicional | Adquirente roteada |
| `response_code` | VARCHAR(2) | Condicional | Código de resposta ISO8583 (DE39) |
| `is_payment_facilitator` | BOOLEAN | Não (default=false) | Se transação é de facilitador |
| `facilitator_id` | VARCHAR(14) | Condicional | CNPJ do facilitador |
| `sub_merchant_id` | VARCHAR(15) | Condicional | ID do sub-merchant |
| `transit_type` | VARCHAR(20) | Condicional | Tipo de transação transit (NULL se não é transporte) |
| `acquirer_response` | JSONB | Não | Resposta completa da adquirente (inclui EMV response tags) |
| `request_metadata` | JSONB | Não | Terminal info, EMV data hash, routing info (sem dados sensíveis) |
| `cost_bps` | SMALLINT | Não | Custo da transação em basis points (preenchido pela Routing Engine se regra COST_OPTIMIZED) |
| `routing_decision` | VARCHAR(20) | Não | Tipo de decisão: `STATIC`, `COST_OPTIMIZED`, `FALLBACK`, `DEFAULT` |
| `published_at` | TIMESTAMPTZ | Não | Timestamp de publicação no Kafka (NULL = pendente de publicação). Usado pelo Outbox Publisher |
| `created_at` | TIMESTAMPTZ | Sim (auto) | Timestamp de criação |

**Constraints:** `UNIQUE (idempotency_key, created_at)` (partição-local), `status` CHECK contra valores da state machine.

**Fluxo de Escrita (Outbox Pattern):**
1. INSERT no PG local (com `published_at = NULL`)
2. Resposta retornada ao SDK **imediatamente** (Kafka fora do hot path)
3. Outbox Publisher (background thread, polling 100ms) consulta `WHERE published_at IS NULL ORDER BY created_at LIMIT 100`
4. Publica batch no Kafka Global com key = `idempotency_key` (garante partição por transação)
5. UPDATE `SET published_at = NOW()` para registros publicados
6. Se Kafka indisponível: polling para naturalmente. Registros acumulam com `published_at = NULL`. Sem tabela `kafka_fallback` separada — `payment_events` **é** o outbox durável

### 3.7 Mapeamento ISO8583 (API REST ↔ ISO8583 via b8583)

**Modelo: Single-Message TEF (padrão brasileiro)**

O Bifrost opera no modelo single-message, onde a mensagem X200 já embute autorização e captura financeira em uma única mensagem. O ciclo transacional possui três pernas: **request (X200) → response (X210) → confirmação (X202)**.

**Message Type Indicators (MTI):**

| Operação Bifrost | MTI Request | MTI Response | Descrição |
| :--- | :--- | :--- | :--- |
| authorize | X200 | X210 | Financial transaction request/response (auth+capture single-message) |
| confirm | X202 | — | Advice de confirmação — fecha o ciclo transacional. Sem resposta esperada |
| undo (desfazimento) | X420 | X430 | Reversal advice — desfaz transação antes da liquidação (pré-settlement) |
| refund (estorno) | X200 | X210 | Financial com processing code de estorno (pós-liquidação) |
| reverse (blind) | X400 | X410 | Reversal request — cross-cell failover |

> **Por que single-message?** Padrão TEF brasileiro. As adquirentes (Cielo, Rede, Stone, etc.) operam neste modelo. A X200 já é a transação financeira completa. A X202 (confirmação) fecha o ciclo transacional — sem ela, o comportamento varia por adquirente (auto-reversal ou auto-confirmação após timeout).
>
> **Diferença de X420 vs X400:** A X420 é um reversal advice (store-and-forward, point-to-point, entrega garantida). A X400 é um reversal request (end-to-end, usado apenas no cenário de blind reversal cross-cell).

#### Biblioteca b8583

O Huginn utiliza a biblioteca **b8583** para empacotamento/desempacotamento dos campos ISO8583. A construção dos POJOs anotados e a configuração de dialetos por adquirente devem seguir a documentação da lib.

> **Repositório:** [github.com/bifrost-project/b8583](https://github.com/bifrost-project/b8583.git) — `com.bifrost:b8583`. Suporta ISO 1987/1993/2021 via Dialects configuráveis por adquirente.

#### De→Para: Campo REST (Muninn) → Data Element ISO8583

A tabela abaixo define o mapeamento que o conector ISO8583 do Huginn deve implementar usando a b8583. Cada campo REST recebido do Muninn (ou gerado internamente) corresponde a um Data Element na mensagem ISO enviada à adquirente.

**Campos de Request (Muninn → Huginn → Adquirente):**

| Campo REST (Muninn → Huginn) | DE | Nome ISO8583 | Formato | Notas |
| :--- | :--- | :--- | :--- | :--- |
| `card_data.pan_token` (detokenizado) | 2 | Primary Account Number | LLVAR n..19 | Detokenizado apenas no conector ISO8583 (nunca em log/PG) |
| (gerado pelo conector) | 3 | Processing Code | n 6 | `003000`=crédito à vista, `003800`=parcelado lojista, `003900`=parcelado emissor, `002000`=débito/voucher, `200000`=refund |
| `amount` | 4 | Transaction Amount | n 12 | Centavos → 12 dígitos leading zeros |
| (gerado) | 7 | Transmission Date/Time | n 10 | MMDDHHmmss (UTC) |
| (gerado — STAN) | 11 | Systems Trace Audit Number | n 6 | Sequencial por conector. Persiste como `nsu_terminal` |
| (gerado) | 12 | Time, Local Transaction | n 6 | HHmmss |
| (gerado) | 13 | Date, Local Transaction | n 4 | MMDD |
| `card_data.expiration_date` | 14 | Date, Expiration | n 4 | YYMM |
| `card_data.input_mode` | 22 | POS Entry Mode | n 3 | `051`=chip, `071`=contactless, `021`=mag, `012`=typed, `801`=fallback |
| `card_data.pan_sequence_number` | 23 | Card Sequence Number | n 3 | Tag EMV 5F34 |
| `terminal_info.authentication_method` | 26 | POS PIN Capture Code | n 2 | `04`=4 dígitos, `06`=6 dígitos, `12`=12 dígitos |
| `card_data.track2_equivalent` | 35 | Track 2 Data | LLVAR z..37 | Detokenizado no conector |
| (gerado — RRN) | 37 | Retrieval Reference Number | an 12 | Referência de recuperação |
| `terminal_info.terminal_id` | 41 | Card Acceptor Terminal ID | ans 8 | TID de 8 caracteres |
| `merchant_id` | 42 | Card Acceptor ID Code | ans 15 | Código do merchant na adquirente |
| `sub_merchant.*` / merchant data | 43 | Card Acceptor Name/Location | ans 40 | Campo composto posicional: nome (25) + cidade (13) + estado (2) + país (2) |
| `payment_facilitator.*` (MC) | 48 | Additional Data (Private) | LLLVAR | Campo composto TLV: SE26=facilitator_id (Mastercard), SE33=sub_merchant (Mastercard) |
| `currency` | 49 | Currency Code, Transaction | n 3 | ISO 4217 numérico: `986`=BRL, `840`=USD |
| `card_data.pin_block.encrypted_pin_block` | 52 | PIN Data | b 8 | 8 bytes criptografados (DUKPT 3DES ou AES) |
| `card_data.emv_data` | 55 | ICC System Related Data | LLLVAR | Campo composto BER-TLV com todas as tags EMV (ver seção 4.7) |
| `payment_facilitator.*` (Visa) | 62/63 | Private Data | LLLVAR | Campo composto TLV: dados de facilitador (formato Visa) |

**Campos de Response (Adquirente → Huginn → Muninn):**

| DE | Nome ISO8583 | Campo REST (Huginn → Muninn) | Notas |
| :--- | :--- | :--- | :--- |
| 38 | Authorization ID Response | `authorization_code` | an 6 |
| 39 | Response Code | `response_code` | `00`=aprovado, `05`=recusado, `51`=saldo insuficiente |
| 55 | ICC System Related Data | `emv_response` (tags 91, 8A, 71, 72) | ARPC + scripts do emissor (ver seção 4.7) |

> **Segurança:** A detokenização do PAN (DE2) e Track2 (DE35) acontece **exclusivamente** dentro do conector ISO8583, que opera em ambiente PCI DSS. O PAN nunca é exposto em logs, cache, ou na tabela `payment_events`.

### 3.8 Tabelas EMV no Huginn (Cache de BINs)

As tabelas EMV (AID, CAPK, BIN) são gerenciadas pelo [Vanir](vanir.md#tabelas-emv-aid-capk-bin) e distribuídas ao terminal pelo [Muninn](muninn.md#carga-de-tabelas-emv-inicialização-do-terminal). O Huginn consome apenas a tabela de BINs via cache L1.

O `huginn-protocol-module` mantém uma cópia da tabela de BINs (gerenciada pelo [Vanir](vanir.md#tabela-de-bins-bank-identification-numbers)) no cache L1 (Caffeine). Esta cópia é usada para derivar `brand`, validar `product` e determinar capacidades do BIN para roteamento.

> **Source of truth:** A definição completa da tabela de BINs (10 campos) está no [Vanir](vanir.md#tabela-de-bins-bank-identification-numbers). Invalidação via Kafka `MasterDataChanged`. Tabelas de AIDs e CAPKs também no [Vanir](vanir.md#tabelas-emv-aid-capk-bin).

### 3.9 Métricas e Alertas

**Métricas Técnicas (Infraestrutura):**

| Métrica | Warning | Critical | Ação |
| :--- | :--- | :--- | :--- |
| `huginn_authorize_duration_seconds{q="0.99"}` | > 150ms | > 200ms | Investigar cache miss rate, DB latency, network |
| `up{job="huginn"}` + blackbox probe | < 99.99% (5m) | < 99.95% (5m) | Verificar pods, readiness probes, DB health |
| `rate(huginn_requests_total{status=~"5.."}[5m])` | > 1% | > 5% | Verificar logs, circuit breakers, DB errors |
| `huginn_sip_active{stamp="*"}` | = 1 | = 1 por > 5min | DB down. Verificar PostgreSQL health |
| `huginn_sip_buffer_bytes / capacity` | > 70% | > 90% | Buffer quase cheio. DB precisa voltar urgente |
| `huginn_circuit_breaker_state{acquirer}` | OPEN | OPEN > 2min | Adquirente degradada. Verificar conectividade e health |
| `huginn_acquirer_pool_exhausted_total{acquirer}` | > 0 (5min) | > 10 (5min) | Pool de conexões esgotado. Aumentar `max_active` ou investigar |
| `huginn_x202_failed_total` | > 0 | > 10 (1h) | Confirmações falhando. Reconciliação manual necessária |
| `huginn_outbox_lag_ms` | > 5000 | > 30000 | Kafka lento ou indisponível. Outbox acumulando |
| `huginn_cross_cell_conflict_total` | > 0 | não resolvido > 30min | Conflito cross-cell. Reconciliação urgente |

**Métricas de Latência por Fase (OpenTelemetry Spans):**

| Span | Parent | Descrição |
| :--- | :--- | :--- |
| `huginn.authorize` | root | Duração total do authorize |
| `huginn.validate` | `huginn.authorize` | Validações de negócio (cache lookup, regras) |
| `huginn.route` | `huginn.authorize` | Decisão de roteamento (ROUTING / COST_OPTIMIZED) |
| `huginn.serialize` | `huginn.authorize` | ISO8583 pack (b8583) |
| `huginn.acquirer.roundtrip` | `huginn.authorize` | Network round-trip TCP com adquirente |
| `huginn.deserialize` | `huginn.authorize` | ISO8583 unpack |
| `huginn.persist` | `huginn.authorize` | INSERT no PG |

> Cada span é exportado como histogram Prometheus: `huginn_phase_duration_seconds{phase, quantile}`. Dashboard stacked bar chart mostra composição da latência.

**Métricas de Negócio:**

| Métrica | Tipo | Descrição |
| :--- | :--- | :--- |
| `huginn_approval_rate` | Gauge | Taxa de aprovação (window 5min). KPI primário |
| `huginn_approval_rate_by_acquirer{acquirer, product, brand}` | Gauge | Taxa de aprovação por adquirente/produto/brand (window 1h). Alimenta scoring COST_OPTIMIZED |
| `huginn_volume_cents_total` | Counter | Volume financeiro processado (centavos) |
| `huginn_timeout_total` | Counter | Transações que atingiram context deadline (504) |
| `huginn_emv_input_mode_total` | Counter | Transações por input_mode (labels: mode, brand) |
| `huginn_installments_total` | Counter | Transações parceladas (labels: type, quantity_bucket) |
| `huginn_facilitator_total` | Counter | Transações de facilitadores (labels: facilitator_id) |
| `huginn_transit_total` | Counter | Transações de transporte (labels: mode, txn_type) |

**Métricas de Custo e Rentabilidade:**

| Métrica | Tipo | Descrição |
| :--- | :--- | :--- |
| `huginn_transaction_cost_bps{acquirer, product, brand}` | Histogram | Custo efetivo por transação (basis points) |
| `huginn_transaction_revenue_bps{product, brand}` | Histogram | MDR cobrado do merchant |
| `huginn_transaction_margin_bps` | Histogram | Margem líquida (revenue - cost) |
| `huginn_routing_savings_bps` | Counter | Savings acumulado (custo rota escolhida vs rota mais cara) |
| `huginn_cost_total_cents{acquirer}` | Counter | Custo acumulado por adquirente |
| `huginn_lost_revenue_cents{reason}` | Counter | Receita perdida (timeout, decline evitável) |

**Métricas de Connection Pool:**

| Métrica | Tipo | Descrição |
| :--- | :--- | :--- |
| `huginn_acquirer_pool_active{acquirer}` | Gauge | Conexões TCP ativas |
| `huginn_acquirer_pool_idle{acquirer}` | Gauge | Conexões TCP idle |
| `huginn_acquirer_pool_wait_ms{acquirer}` | Histogram | Tempo de espera por conexão do pool |
| `huginn_acquirer_slow_response{acquirer}` | Counter | Respostas que excederam 80% do socket timeout |

**Métricas de SiP:**

| Métrica | Tipo | Descrição |
| :--- | :--- | :--- |
| `huginn_sip_approved_total{risk_tier}` | Counter | Transações aprovadas em SiP por risk tier |
| `huginn_sip_rejected_total{reason}` | Counter | Transações rejeitadas em SiP (amount_exceeded, high_risk, disabled) |
| `huginn_sip_exposure_cents` | Gauge | Exposição financeira acumulada em SiP |
| `huginn_sip_drain_rate_actual` | Gauge | Drain rate efetivo (adaptive) |

### 3.10 Connection Pool Management (Adquirentes ISO 8583/TCP)

Cada adquirente possui um pool de conexões TCP persistentes (keep-alive) gerenciado pelo conector ISO8583 do Huginn. Conexões são reutilizadas entre transações, eliminando overhead de TCP/TLS handshake no hot path.

**Parâmetros do Pool (por adquirente, por Cell):**

| Parâmetro | Valor | Descrição |
| :--- | :--- | :--- |
| `min_idle` | 2 | Conexões quentes mantidas mesmo em baixo tráfego |
| `max_active` | 50 | Limite de conexões simultâneas. Evita monopolizar recursos da adquirente |
| `max_wait` | 500ms | Tempo máximo para obter conexão do pool. Após: fail-fast |
| `idle_timeout` | 300s | Fecha conexões ociosas após 5min. Respeita limites da adquirente |
| `validation_interval` | 30s | Health probe periódico na conexão (X800 echo test ISO8583) |

**Health Probing Ativo:** O conector envia X800 (Network Management Request) periódico em conexões idle. ISO8583 define X800 como echo test — custo zero de negócio. Detecta half-open connections antes de serem usadas para transações reais.

**Warmup no Startup:** Ao iniciar, o pod Huginn pré-estabelece `min_idle` conexões com cada adquirente antes de aceitar tráfego. A readiness probe só retorna success após pool warmup completo (ou timeout de 10s).

### 3.11 Circuit Breaker & Bulkhead por Adquirente (Resilience4j)

Cada adquirente opera em isolamento completo via circuit breaker + bulkhead (thread isolation). Falha em uma adquirente não impacta as demais.

**Configuração do Circuit Breaker (por adquirente):**

| Parâmetro | Valor | Descrição |
| :--- | :--- | :--- |
| `failure_rate_threshold` | 50% | Taxa de falha que abre o circuito |
| `slow_call_rate_threshold` | 80% | Taxa de chamadas lentas (> 80% do socket timeout) |
| `slow_call_duration_threshold` | 80% do socket timeout do cenário | Derivado do timeout tiered (seção 3.1) |
| `wait_duration_in_open_state` | 30s | Tempo em OPEN antes de tentar HALF_OPEN |
| `permitted_calls_in_half_open` | 5 | Chamadas de teste em HALF_OPEN |
| `sliding_window_type` | COUNT_BASED | Janela baseada em contagem |
| `sliding_window_size` | 20 | Últimas 20 chamadas |

**Bulkhead (Thread Isolation) por Adquirente:**

| Parâmetro | Valor | Descrição |
| :--- | :--- | :--- |
| `max_concurrent_calls` | 200 | Máximo de chamadas simultâneas por adquirente, por pod |
| `max_wait_duration` | 0 | Sem fila de espera — fail-fast se bulkhead cheio |

**Comportamento com Circuito Aberto:**
1. Adquirente primária em OPEN → failover **imediato** para `fallback_acquirer` (sem gastar retries)
2. Ambas (primária e fallback) em OPEN → fail-fast 502 para SDK
3. SDK (Muninn) recebe 502 → failover de Cell (se Spare Cell disponível)

### 3.12 Cache Strategy (Refresh-Ahead + Event-Driven)

O cache L1 (Caffeine) usa **invalidação por evento como mecanismo primário** e TTL como safety net. O padrão refresh-ahead elimina cache misses para chaves hot.

**Configuração Caffeine:**

| Parâmetro | Valor | Descrição |
| :--- | :--- | :--- |
| `max-size` | 10000 | Hot set (~10-15MB/pod) |
| `refreshAfterWrite` | 100s | Refresh assíncrono. Retorna valor stale imediatamente, atualiza em background |
| `expireAfterWrite` | 120s + jitter(0-20s) | Safety net. Jitter distribui expiração entre pods |

**Fluxo:**
1. **Acesso a chave com < 100s** → hit direto, sem I/O
2. **Acesso a chave com 100-120s** → retorna valor stale imediatamente, dispara refresh assíncrono via Dragonfly L2 (ou PG se L2 miss)
3. **Chave com > 120s+jitter sem acesso** → expira, próximo acesso é cache miss
4. **Evento Kafka `MasterDataChanged`** → invalida chave específica imediatamente (override do TTL)

> O jitter no TTL distribui expiração entre pods, eliminando o thundering herd periódico (cenário anterior: 30s fixo causava rajada simultânea de cache misses a cada 30s).

### 3.13 Cache Warm-Up no Deploy/Restart

Para evitar cold-start penalty em pods novos (rolling deploy, scale-up), o Huginn implementa warm-up antes de aceitar tráfego.

**Estratégia de Warm-Up:**

1. **Dragonfly Scan:** No startup, pod consulta top-N chaves do Dragonfly L2 (itens mais recentemente acessados — proxy para "mais prováveis de serem necessários"):
   - Carrega top 1000 merchants ativos no L1
   - Carrega routing rules no L1
   - Carrega BIN table no L1

2. **PG Fallback (se Dragonfly miss):** `SELECT DISTINCT merchant_id FROM payment_events WHERE created_at > NOW() - interval '1 hour' ORDER BY created_at DESC LIMIT 1000`

3. **Readiness Probe vinculada ao Warm-Up:** Pod só é marcado `Ready` (aceita tráfego via Service) quando warm-up completa ou atinge timeout de 10s (o que ocorrer primeiro).

4. **Gradual Traffic Ramp-Up:** Pod novo recebe tráfego gradualmente (10% → 50% → 100% ao longo de 30s). Configurável via weight no Service mesh ou Ingress.

### 3.14 Dragonfly Namespace Isolation

O Dragonfly é compartilhado por Stamp entre Huginn e Heimdall. Para evitar contention, os namespaces são isolados por key prefix e database.

| Serviço | Database | Key Prefix | Prioridade |
| :--- | :--- | :--- | :--- |
| Huginn (transacional) | db0 | `txn:` | Alta — dados no hot path de pagamento |
| Heimdall (topology) | db1 | `topo:` | Normal — topology maps com TTL longo |

**Regras de Isolamento:**
- Huginn: db0 com 80% da memória alocada. Eviction LRU só dentro do próprio namespace
- Heimdall: db1 com 20% da memória. Invalidações pontuais (DEL por chave), sem bulk operations (scan, flushdb)
- Para Stamps de alta volumetria (> 5000 TPS): instância Dragonfly dedicada para Huginn (configurável por Stamp no Brokkr)

### 3.15 Reconciliação Cross-Cell (Blind Reversal)

Quando ocorre blind reversal (X400 na Cell-02 após timeout na Cell-01), a recuperação da Cell-01 pode revelar inconsistências.

**Tabela `cross_cell_reconciliation`:**

```sql
CREATE TABLE cross_cell_reconciliation (
    id                  BIGSERIAL PRIMARY KEY,
    idempotency_key     VARCHAR(64) NOT NULL,
    home_cell_status    VARCHAR(20),
    spare_cell_status   VARCHAR(20),
    acquirer_status     VARCHAR(20),
    resolution          VARCHAR(20),  -- AUTO_UNDO, AUTO_REFUND, MANUAL
    resolved_at         TIMESTAMPTZ,
    created_at          TIMESTAMPTZ DEFAULT NOW()
);
```

**Fluxo de Reconciliação:**

1. Cell-01 volta online → Outbox Publisher publica eventos pendentes no Kafka
2. Consumer no Stamp-MGMT detecta conflito: mesma `idempotency_key` com APPROVED (Cell-01) + REVERSED (Cell-02)
3. Resolução automática:
   - APPROVED na Cell-01 + REVERSED na Cell-02 → auto-undo (X420) na Cell-01
   - CONFIRMED na Cell-01 + REVERSED na Cell-02 → alerta P0 + refund automático ou escalação manual
4. Campo `reconciliation_status` no `payment_events`: `NORMAL`, `CONFLICT_DETECTED`, `RECONCILED`

### 3.16 PAN Detokenization Security (Secure Memory)

A detokenização do PAN acontece exclusivamente no conector ISO8583, com isolamento de memória para minimizar exposição.

**Medidas de Proteção:**

1. **Off-Heap Buffer:** PAN detokenizado armazenado em `ByteBuffer.allocateDirect()` (off-heap, não gerenciado pelo GC — sem cópias implícitas entre gerações)
2. **Scope Mínimo:** PAN existe em memória apenas durante serialização ISO8583 (`b8583.pack()`). Imediatamente após, buffer é zerado explicitamente
3. **JVM Hardening:** `-XX:+DisableAttachMechanism` (desabilita jmap/heap dump remoto em produção). Heap dumps só com aprovação operacional em ambiente isolado
4. **Auditoria PCI-DSS:** Ciclo de vida do PAN em memória documentado: detokenização → serialização → zero-fill → dispose. Tempo de exposição: < 1ms por transação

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

**Campos do Response (autorização):**

| Campo | Tipo | Presença | Descrição |
| :--- | :--- | :--- | :--- |
| `status` | ENUM | Sempre | Estado resultante: `APPROVED`, `DECLINED`, `TIMEOUT` |
| `authorization_code` | VARCHAR(6) | Se aprovado | Código de autorização da adquirente (DE38) |
| `response_code` | VARCHAR(2) | Sempre | Código ISO8583 (DE39). `00`=aprovado, `05`=recusado, `51`=saldo insuficiente |
| `response_message` | STRING | Sempre | Descrição legível do resultado |
| `nsu_acquirer` | VARCHAR(20) | Se aprovado | NSU da adquirente |
| `nsu_terminal` | VARCHAR(20) | Se aprovado | STAN do terminal (DE11) |
| `idempotency_key` | VARCHAR(64) | Sempre | Eco da chave enviada no request |
| `trace_id` | STRING | Sempre | W3C Trace ID para rastreabilidade distribuída |
| `brand` | VARCHAR(20) | Sempre | Bandeira derivada pelo Huginn (não enviada no request) |
| `product` | VARCHAR(10) | Sempre | Produto derivado do endpoint (não enviado no request) |
| `input_mode` | VARCHAR(20) | Sempre | Eco do modo de entrada |
| `acquirer_id` | VARCHAR(20) | Se aprovado | Adquirente que processou |
| `installments` | OBJECT | Se parcelado | Eco de `quantity` e `type` |
| `emv_response` | OBJECT | Se EMV | Sub-objeto com tags de resposta EMV |

**Sub-objeto `emv_response`:**

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `issuer_authentication_data` | HEX STRING | ARPC (tag 91). Terminal usa para EXTERNAL AUTHENTICATE |
| `authorization_response_code` | HEX STRING | Tag 8A. `3030`=aprovado |
| `issuer_script_1` | HEX STRING | Tag 71. Scripts ANTES do 2nd Generate AC |
| `issuer_script_2` | HEX STRING | Tag 72. Scripts DEPOIS do 2nd Generate AC |

> `brand` e `product` aparecem no response (derivados pelo Huginn), mas não são enviados no request.

**Campos do Response (pós-autorização — undo, refund, reverse):**

| Campo | Tipo | Presença | Descrição |
| :--- | :--- | :--- | :--- |
| `status` | ENUM | Sempre | Estado resultante: `UNDONE`, `REFUNDED`, `REVERSED` |
| `authorization_code` | VARCHAR(6) | Se disponível | Código de autorização original |
| `response_code` | VARCHAR(2) | Sempre | Código ISO8583 |
| `response_message` | STRING | Sempre | Descrição legível |
| `nsu_acquirer` | VARCHAR(20) | Sempre | NSU da operação |
| `idempotency_key` | VARCHAR(64) | Sempre | Chave da operação atual |
| `original_idempotency_key` | VARCHAR(64) | Sempre | Chave da autorização original |
| `amount` | BIGINT | Se aplicável | Valor da operação (refund) |

**Error codes:**

| HTTP | Cenário | Código no body | Ação do SDK |
| :--- | :--- | :--- | :--- |
| 200 | Sucesso (aprovado ou recusado) | `APPROVED`, `DECLINED` | Exibe resultado. Se `APPROVED`, SDK sinaliza conclusão para Huginn enviar X202 |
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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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


#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`003000` (crédito à vista), DE22=`051` (chip), DE52=PIN Data, DE55=EMV TLV. Após X210 aprovado, Huginn envia X202 (confirmação).

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| BIN é puramente débito | 400 | `PRODUCT_MISMATCH` |
| EMV data ausente com CHIP_EMV | 400 | `EMV_DATA_REQUIRED` |
| Adquirente recusa | 200 | `DECLINED` |

---

### 5.2 — Autorização Crédito Parcelado

**Endpoint:** `POST /api/v1/credit/authorize`
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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


#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`003800` (parcelado lojista) ou `003900` (parcelado emissor), DE22=`051` (chip), DE48 SE14=quantidade parcelas, DE52=PIN Data, DE55=EMV TLV. Após X210 aprovado, Huginn envia X202 (confirmação)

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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

#### Pré-condições
- Merchant cadastrado como facilitador no [Vanir](vanir.md) (`is_payment_facilitator=true`)
- Sub-merchant registrado com dados completos

#### Regras de Negócio Aplicáveis
- Todas de 2.2 + `FACILITATOR_DATA_REQUIRED`
- Campos de `payment_facilitator` obrigatórios por regulamentação Visa/Mastercard/BACEN
- `soft_descriptor` truncado a 13 chars, concatenado com nome do facilitador no DE43

#### Campos Obrigatórios Adicionais
Todos os campos de `payment_facilitator` (ver seção 4.3)

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `credit` (endpoint). DE3 conforme installments (ver 5.1/5.2)

#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`003000` (crédito à vista) ou `003800`/`003900` (parcelado), DE22=`051` (chip), DE43=nome/endereço sub-merchant formatado, DE48 SE26=facilitator_id (Mastercard), SE33=sub_merchant (Mastercard), DE52=PIN Data, DE55=EMV TLV, DE62/63=dados facilitador (formato Visa). Após X210 aprovado, Huginn envia X202 (confirmação)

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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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


#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`002000` (débito), DE22=`071` (contactless), DE55=EMV TLV. Nota: débito contactless sem PIN → DE52 ausente. Após X210 aprovado, Huginn envia X202 (confirmação)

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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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


#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`002000` (débito), DE22=`071` (contactless), DE43=nome/endereço sub-merchant formatado, DE48 SE26=facilitator_id (Mastercard), SE33=sub_merchant (Mastercard), DE55=EMV TLV, DE62/63=dados facilitador (formato Visa). Após X210 aprovado, Huginn envia X202 (confirmação)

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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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


#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`002000`, DE22=`051` (chip), DE52=PIN Data, DE55=EMV TLV. Nota: voucher usa rede específica da bandeira (Alelo, Sodexo, VR, etc.). Após X210 aprovado, Huginn envia X202 (confirmação)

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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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

#### Campos Derivados
- `brand` → BIN table / tag 84. `product` = `debit` (endpoint). DE3 = `002000` (débito)

#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`002000` (débito), DE22=`071` (contactless), DE4=`000000000000` (amount=0, diferido), DE55=EMV TLV, DE60=flag de autorização diferida transit. Após X210 aprovado, Huginn envia X202 (confirmação)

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
**MTI ISO8583:** X200 / X210 (single-message) + X202 (confirmação)
**Transição de estado:** PENDING → APPROVED / DECLINED / TIMEOUT → CONFIRMED (após X202)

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


#### Mapeamento ISO8583 Relevante
MTI X200/X210 (single-message). DE3=`002000` (débito), DE22=`071` (contactless), DE4=valor real, DE55=EMV TLV, DE60=flags transit. AGGREGATED: ODA mandatória para Mastercard. Após X210 aprovado, Huginn envia X202 (confirmação)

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

### 5.9 — Confirmação (Confirm)

**Endpoint:** Interno (automático após X210 aprovado)
**MTI ISO8583:** X202 (advice de confirmação — sem resposta esperada)
**Transição de estado:** APPROVED → CONFIRMED

> **Nota:** No modelo single-message TEF, a confirmação NÃO é um endpoint REST exposto ao SDK. É uma operação interna do Huginn que fecha o ciclo transacional com a adquirente após receber X210 com aprovação.

#### Pré-condições
- Transação no estado `APPROVED` (X210 recebido com `response_code: 00`)
- Impressão de comprovante concluída no terminal (sinalizado pelo SDK)

#### Regras de Negócio Aplicáveis
- Confirmação é obrigatória para fechar o ciclo transacional. Sem X202, o comportamento varia por adquirente (auto-reversal ou auto-confirmação após timeout)
- Huginn deve enviar X202 dentro do timeout da adquirente (tipicamente 30-90s dependendo da adquirente)
- Se falha no envio da X202, Huginn retenta via **Store-and-Forward Resiliente** (seção 3.5): a X202 serializada é persistida na tabela `pending_confirmations` e retransmitida por scheduler (até 10 tentativas, ~20min)

#### Dados da X202
- Mesmos DE da X200 original (DE2, DE3, DE4, DE11, DE12, DE13, DE37, DE38, DE41, DE42)
- A X202 é um advice — não espera resposta da adquirente (fire-and-forget com retransmissão via `pending_confirmations`)
- X202 serializada (b8583) persistida como BYTEA na tabela `pending_confirmations` para recovery em caso de pod death

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Transação não está em APPROVED | 400 | `INVALID_STATE_TRANSITION` |
| Timeout no envio da X202 | — | Registro persiste em `pending_confirmations`. Scheduler retransmite (seção 3.5) |
| Falha persistente (10 tentativas) | — | Evento `ConfirmationFailed` no Kafka. Alerta P0. Reconciliação manual |

---

### 5.10 — Desfazimento (Undo)

**Endpoint:** `POST /api/v1/undo`
**MTI ISO8583:** X420 / X430 (reversal advice)
**Transição de estado:** APPROVED → UNDONE

#### Pré-condições
- Transação no estado `APPROVED` (X210 recebido, mas X202 **ainda não enviada**)
- Cenários: erro no PDV após aprovação, falha na impressão, operador cancelou antes de confirmar

#### Regras de Negócio Aplicáveis
- **Transaction Ownership (obrigatório):** lookup da transação original via `WHERE idempotency_key = ? AND merchant_id = ?`, onde `merchant_id` é extraído do certificado mTLS (não do payload). Se não encontrar → 404 `TRANSACTION_NOT_FOUND`. Impede que um merchant desfaça transação de outro merchant
- Apenas transações aprovadas que **ainda não foram confirmadas** (APPROVED, não CONFIRMED)
- Desfaz 100% do valor aprovado
- Se transação já foi confirmada (CONFIRMED), usar **refund** (estorno pós-liquidação)
- X420 é um advice (store-and-forward) — entrega garantida, point-to-point
- Qualquer device do mesmo merchant pode desfazer (supervisor cancela venda do caixa ao lado)

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da transação original. Validado contra certificado mTLS |
| `idempotency_key` | VARCHAR(64) | Mesma chave da transação original |

#### Campos Derivados
- Não há derivação: `brand`, `product`, `acquirer_id` herdados da transação original (lookup com ownership check)

#### Mapeamento ISO8583 Relevante
MTI X420/X430 (reversal advice). DE3=processing code original, DE4=valor original, DE37=RRN da transação, DE38=authorization_code original. Nota: X420 é advice (store-and-forward), não request

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Transação original não encontrada (ou não pertence ao merchant autenticado) | 404 | `TRANSACTION_NOT_FOUND` |
| Transação não está em APPROVED | 400 | `INVALID_STATE_TRANSITION` |
| Transação já confirmada (usar refund) | 400 | `INVALID_STATE_TRANSITION` |
| Undo duplicado (idempotent) | 200 | Retorna resposta cacheada |

---

### 5.11 — Estorno (Refund)

**Endpoint:** `POST /api/v1/refund`
**MTI ISO8583:** X200 / X210 (DE3 com processing code de estorno)
**Transição de estado:** CONFIRMED → REFUNDED

#### Pré-condições
- Transação original no estado `CONFIRMED` (ciclo completo — X202 já enviada)

#### Regras de Negócio Aplicáveis
- **Transaction Ownership (obrigatório):** lookup da transação original via `WHERE idempotency_key = ? AND merchant_id = ?`, onde `merchant_id` é extraído do certificado mTLS (não do payload). Se não encontrar → 404 `TRANSACTION_NOT_FOUND`
- `amount` ≤ valor confirmado (estorno parcial permitido)
- Estorno total: `amount` = valor confirmado
- Estorno é uma nova transação financeira (X200 com processing code de refund), não um advice
- Qualquer device do mesmo merchant pode estornar (cenário: supervisor processa estorno no caixa central)

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da transação original. Validado contra certificado mTLS |
| `idempotency_key` | VARCHAR(64) | Nova chave para o refund |
| `original_idempotency_key` | VARCHAR(64) | Chave da transação original. Lookup com ownership check (AND merchant_id) |
| `amount` | BIGINT | Valor a estornar (centavos). ≤ valor confirmado |

#### Campos Derivados
- Não há derivação: `brand`, `product`, `acquirer_id` herdados da transação original via `original_idempotency_key` (lookup com ownership check)

#### Mapeamento ISO8583 Relevante
MTI X200/X210 (financial com processing code de estorno). DE3=`200000` (refund), DE37=RRN da transação original, DE38=authorization_code original, DE4=valor do estorno. Após X210 aprovado, Huginn envia X202 (confirmação do estorno)

#### Cenários de Erro

| Cenário | HTTP | Código |
| :--- | :--- | :--- |
| Transação original não encontrada (ou não pertence ao merchant autenticado) | 404 | `TRANSACTION_NOT_FOUND` |
| Transação não está em CONFIRMED | 400 | `INVALID_STATE_TRANSITION` |
| Transação está em APPROVED (usar undo) | 400 | `INVALID_STATE_TRANSITION` |
| `amount` > valor confirmado | 400 | `AMOUNT_EXCEEDS_LIMIT` |
| Refund duplicado (idempotent) | 200 | Retorna resposta cacheada |
| Adquirente recusa estorno | 200 | `DECLINED` |

---

### 5.12 — Blind Reversal (Cross-Cell Failover)

**Endpoint:** `POST /api/v1/reverse`
**MTI ISO8583:** X400 / X410
**Transição de estado:** APPROVED → REVERSED

#### Pré-condições
- SDK (Muninn) detectou timeout ou falha de conexão com Home Cell
- SDK fez failover para Spare Cell
- Header `x-failover-origin` presente com Cell de origem

#### Regras de Negócio Aplicáveis
- **mTLS cert binding (obrigatório):** `merchant_id` do certificado mTLS deve coincidir com `merchant_id` do payload. Isso é a única verificação de ownership possível — Cell-02 não tem acesso ao DB da Cell-01 para confirmar que a transação original pertence ao merchant
- Mesma `idempotency_key` da transação original — previne reversal duplicado
- Apenas `authorize` (não se aplica a refund/undo)
- Cell-02 envia X400 Void à adquirente **sem consultar DB da Cell-01** (que está offline)

> **Nota sobre ownership no Blind Reversal:** Diferentemente do undo/refund, o blind reversal NÃO pode validar ownership via lookup na tabela `payment_events` (Cell-01 está offline). A proteção é exclusivamente via mTLS — o certificado do device garante que o `merchant_id` é legítimo. Após Cell-01 recuperar, a reconciliação cross-cell (seção 3.15) valida a consistência.

#### Fluxo

1. SDK envia transação para Cell-01 → timeout.
2. SDK faz failover para Cell-02: `POST /api/v1/reverse` + `x-failover-origin: cell-01`.
3. Cell-02 valida mTLS (cert binding — única fonte de confiança para merchant identity).
4. Cell-02 envia X400 Void à adquirente.
5. Resultado registrado como `REVERSED` no PG da Cell-02.
6. Evento publicado no Kafka para reconciliação cross-cell (seção 3.15).

#### Campos Obrigatórios

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Mesmo da transação original. Validado contra certificado mTLS |
| `idempotency_key` | VARCHAR(64) | Mesma chave da transação original |

**Header:** `x-failover-origin: cell-<id>`

#### Campos Derivados
- Não há derivação: reversal cego envia X400 à adquirente sem consultar dados da transação original (Cell de origem offline)


#### Mapeamento ISO8583 Relevante
MTI X400/X410 (reversal request — end-to-end). DE3=processing code original, DE37=RRN (se disponível), DE38=authorization_code (se disponível). Nota: blind reversal pode não ter DE38 se transação original não completou na Home Cell. Diferente do X420 (advice/store-and-forward), o X400 é um request que espera X410 como resposta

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

**Dados envolvidos:** Regras JSON com `rule_id`, `type` (ROUTING, VALIDATION, COST_OPTIMIZED), `priority`, `conditions`, `actions`/`candidates`, `signature`. Inclui também Acquirer Cost Table (atualizada separadamente).

**Impacto:** Alteração de roteamento de adquirente (estático ou dinâmico por custo), novos limites de valor, bloqueio de BINs, otimização de MDR.

### 6.4 — Recebimento de Acquirer Cost Table

**Trigger:** Evento Kafka `MasterDataChanged` no topic `bifrost.masterdata.changes`
**Origem:** [Vanir](vanir.md) (alteração na tabela de custos por adquirente)
**Destino:** Cache L1 Caffeine do Huginn

**Fluxo:**

1. Operação comercial atualiza custos no Vanir (renegociação de contrato, nova faixa de volume).
2. [Svalinn](svalinn.md) assina a tabela atualizada (ES256).
3. Vanir publica `MasterDataChanged` no Kafka.
4. Huginn invalida Acquirer Cost Table no cache L1.
5. Próxima avaliação `COST_OPTIMIZED` carrega custos atualizados.

**Dados envolvidos:** `acquirer_id`, `product`, `brand`, `installments_range`, `volume_tier`, `cost_bps`, `effective_date`, `signature`.

**Impacto:** Alteração do scoring dinâmico de roteamento. Reduz custo por transação quando contratos mais baratos são ativados.

---

## 7. Dependências

### Hard (Obrigatórias)

- PostgreSQL local da Cell (journal + outbox + pending_confirmations + reconciliation)
- Dragonfly do Stamp (cache L2, namespace `txn:` em db0 — ver seção 3.14)

### Soft (Degradáveis)

- Kafka Global (centralização async — Outbox Pattern absorve indisponibilidade, ver seção 3.6)
- [Vanir](vanir.md) (tabela de BINs + Acquirer Cost Table via Kafka `MasterDataChanged` → cache L1. Se Kafka indisponível, cache L1 serve por até 120s TTL com refresh-ahead)
- Adquirentes (ISO8583 via connection pool persistente — ver seção 3.10)
- Vault Transit ([Svalinn](svalinn.md)) — chave de criptografia do SiP buffer (envelope encryption)

### Contingência

- SiP buffer absorve indisponibilidade do DB (state machine: HEALTHY → DEGRADED → DRAINING → HEALTHY). Risk-based authorization por merchant. Adaptive drain rate
- Caffeine L1 absorve indisponibilidade do Dragonfly por até 120s (refresh-ahead + TTL com jitter)
- Outbox Pattern absorve indisponibilidade do Kafka (registros acumulam em `payment_events` com `published_at = NULL`)
- Circuit breaker por adquirente (Resilience4j) isola falhas. Failover imediato para `fallback_acquirer` quando circuito abre
- X202 Store-and-Forward (tabela `pending_confirmations`) garante entrega de confirmações mesmo com pod death
- Reconciliação cross-cell automática via Kafka events para blind reversal (seção 3.15)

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
| `/api/v1/undo` | POST | Desfazimento (X420 — antes da confirmação) | < 150ms | 99.95% |
| `/api/v1/refund` | POST | Estorno (X200 — pós-confirmação/liquidação) | < 150ms | 99.95% |
| `/api/v1/reverse` | POST | Blind reversal (X400 — cross-cell failover) | < 150ms | 99.95% |
| `/admin/audit/events` | GET | Consulta de auditoria | < 500ms | 99.9% |

> **Por que endpoints separados por produto?** Observabilidade nativa (métricas por path), rate limiting granular (token bucket por path), validação simplificada (handler sabe o que aceitar), contratos OpenAPI distintos. Undo/refund/reverse são genéricos porque operam sobre transação existente.
>
> **Onde está o confirm?** A confirmação (X202) é uma operação **interna** do Huginn — não é exposta como endpoint REST. Huginn envia automaticamente a X202 à adquirente após receber X210 aprovado e o SDK sinalizar conclusão (impressão ok). O SDK não controla a X202 diretamente.

**Headers obrigatórios:**

| Header | Formato | Descrição |
| :--- | :--- | :--- |
| `X-Bifrost-Idempotency-Key` | UUIDv4 ou string até 64 chars | Garantia de exactly-once |
| `x-failover-origin` | `cell-<id>` | Apenas em `/api/v1/reverse` |

### Consome (Requires)

| Origem | Interface | Protocolo | Propósito |
| :--- | :--- | :--- | :--- |
| PostgreSQL | JDBC (local à Cell) | SQL | `payment_events` (journal + outbox), `pending_confirmations` (X202 store-and-forward), `cross_cell_reconciliation` |
| Dragonfly (db0) | `GET/SET txn:*` | RESP | Cache L2 transacional (contexto, idempotency, routing rules). Namespace isolado |
| Kafka | Outbox Publisher: `bifrost.transactions.<stamp>.<cell>` | Kafka protocol | Centralização assíncrona via Outbox Pattern |
| Kafka | Consumer: `bifrost.masterdata.changes` | Kafka protocol | Invalidação de cache L1 (BINs, merchants, routing rules, acquirer cost table) |
| Kafka | Producer: `bifrost.reconciliation` | Kafka protocol | Eventos de reconciliação cross-cell e `ConfirmationFailed` |
| Adquirentes | Connection pool TCP persistente (keep-alive) | ISO 8583 / TLS | Autorização/captura. Health probe via X800. Circuit breaker + bulkhead por adquirente |
| Vault Transit ([Svalinn](svalinn.md)) | `POST /v1/transit/encrypt` | HTTPS | Chave de criptografia para SiP buffer (envelope encryption, AES-256-GCM) |
