---
document: huginn-gap-analysis
version: v1.0
date: 2026-03-14
scope: Huginn + Bifrost Ecosystem (Payment-Centric)
---

# Huginn — Gap Analysis & Plano de Melhoria

---

## 1. Contexto

Esta análise foi conduzida a partir da leitura integral do Huginn v7.0 (1228 linhas), de todos os serviços do Bifrost v2 (Svalinn, Heimdall, Muninn, Vanir, Sindri, Brokkr), das ADRs, dos padrões globais e da análise de gaps anterior do Svalinn.

O foco é triplo, em ordem de prioridade:

1. **Disponibilidade 24/7** — sistema fora é pagamento perdido. O cliente no POS não espera.
2. **Eficiência transacional** — menor latência possível no hot path. Cada milissegundo conta quando se processa milhões de transações/dia.
3. **Custo por transação** — rentabilidade via MDR exige routing inteligente, uso eficiente de recursos e minimização de falhas evitáveis.

Premissa central: **o pagamento é o coração do Bifrost**. Todo serviço — Svalinn, Heimdall, Vanir, Muninn, Sindri, Brokkr — existe para servir o Huginn. Gaps em serviços satélite que impactam o fluxo transacional são tratados aqui com a mesma severidade.

Os gaps estão organizados por criticidade (P0 a P3), cada um com diagnóstico, impacto financeiro/operacional, e plano de correção detalhado.

---

## 2. Gaps Identificados

### GAP-HUG-001 — Ausência de Connection Pool Persistente para Adquirentes ISO 8583/TCP (P0)

**Diagnóstico:** O Huginn documenta "Conexão direta com adquirentes via ISO 8583 / TCP" e retry com backoff exponencial, mas não especifica estratégia de connection pooling. Cada transação potencialmente abre uma nova conexão TCP (handshake 3-way + TLS handshake se aplicável), processa a mensagem, e fecha.

**Impacto:** O TCP handshake custa ~1-3ms em rede local, mas 20-80ms para adquirentes em datacenters remotos. O TLS handshake (se implementado conforme GAP-03 do Svalinn) adiciona mais 30-100ms. Para um gateway que almeja p99 < 200ms no authorize completo, gastar 50-180ms apenas em estabelecimento de conexão é inaceitável. Em alta volumetria (10k+ TPS), a criação de sockets efêmeros causa port exhaustion no kernel (ephemeral ports finitos em ~28k no Linux default). Além disso, conexões novas consomem 10x mais CPU do que reutilizar uma conexão keep-alive.

**Cálculo de impacto financeiro:** Se 10% das transações sofrem latência adicional de 100ms por falta de pool, e 0.1% dessas resultam em timeout (cliente desiste no POS), com TPV (Total Payment Volume) de R$ 1B/mês e MDR médio de 2%, o custo é ~R$ 200k/mês em transações perdidas.

**Plano de Correção:**

1. **Connection Pool por Adquirente por Cell:** Implementar pool de conexões TCP persistentes (keep-alive) para cada adquirente configurada. Cada pool gerenciado com parâmetros:
   - `min_idle`: 2 (mantém conexões quentes mesmo em baixo tráfego)
   - `max_active`: 50 (por adquirente, por Cell — evita monopolizar recursos)
   - `max_wait`: 500ms (tempo máximo para obter conexão do pool antes de fail-fast)
   - `idle_timeout`: 300s (fecha conexões ociosas após 5min — respeita limites do adquirente)
   - `validation_interval`: 30s (health probe periódico na conexão — detecta half-open)

2. **Health Probing Ativo:** Enviar X800 (Network Management) periódico em conexões idle para validar que a adquirente ainda aceita a conexão. ISO 8583 define X800 como echo test — custo zero de negócio.

3. **Warmup no Startup:** Ao iniciar, o pod Huginn pré-estabelece `min_idle` conexões com cada adquirente antes de aceitar tráfego (readiness probe vinculada ao pool warmup).

4. **Métricas do Pool:**
   - `huginn_acquirer_pool_active{acquirer}` — conexões ativas
   - `huginn_acquirer_pool_idle{acquirer}` — conexões idle
   - `huginn_acquirer_pool_wait_ms{acquirer}` — tempo de espera por conexão
   - `huginn_acquirer_pool_exhausted_total{acquirer}` — vezes que pool ficou esgotado
   - Alerta: `pool_exhausted > 0` em 5min → P1

5. **Documentar no Huginn.md:** Seção 3.x — Connection Pool Management. Incluir na Stack Tecnológico como componente explícito.

6. **ADR sugerida:** ADR-BIFROST-030 — Connection Pooling Persistente para Adquirentes ISO 8583.

---

### GAP-HUG-002 — Ausência de Circuit Breaker por Adquirente (P0)

**Diagnóstico:** O Huginn documenta circuit breaker entre Huginn ↔ PostgreSQL (3 falhas consecutivas → SiP mode), mas não menciona circuit breaker por adquirente. A seção 3.2 descreve retry (2 tentativas + failover para rota alternativa), mas sem isolamento de falha entre adquirentes.

**Impacto:** Se a Cielo (por exemplo) entra em degradação e responde com 5xx ou timeout consistente, o Huginn continua enviando transações para ela (consumindo slots do connection pool, threads do worker, e segundos do context deadline) até que os 2 retries se esgote. Em alta volumetria, isso bloqueia threads do Quarkus IO thread pool, causando backpressure para TODAS as adquirentes — inclusive as saudáveis. Uma adquirente degradada derruba o throughput do sistema inteiro. Isso é o oposto de fault isolation.

**Impacto financeiro:** Se Cielo processa 40% do tráfego e entra em degradação por 10 minutos, sem circuit breaker as outras 60% de transações (Rede, Stone, etc.) também sofrem latência elevada. Com 5000 TPS total, 10 minutos de degradação parcial = ~1.5M transações impactadas. Se 5% resultam em timeout → 75k transações perdidas.

**Plano de Correção:**

1. **Circuit Breaker por Adquirente (Resilience4j):** Cada adquirente tem seu próprio circuit breaker com configuração independente:
   - `failure_rate_threshold`: 50% (em janela de 20 chamadas)
   - `slow_call_rate_threshold`: 80% (chamadas > 20s = slow)
   - `slow_call_duration_threshold`: 20s
   - `wait_duration_in_open_state`: 30s
   - `permitted_calls_in_half_open`: 5
   - `sliding_window_type`: COUNT_BASED
   - `sliding_window_size`: 20

2. **Comportamento com Circuito Aberto:**
   - Se adquirente primária em OPEN → failover imediato para `fallback_acquirer` (sem gastar retries)
   - Se ambas (primária e fallback) em OPEN → fail-fast 502 para SDK
   - O Muninn recebe 502 e faz failover de Cell (se Spare Cell disponível)

3. **Bulkhead por Adquirente (Thread Isolation):** Cada adquirente opera em thread pool isolado (Quarkus virtual threads com semaphore limiter):
   - `max_concurrent_calls`: 200 (por adquirente, por pod)
   - Previne que uma adquirente lenta consuma todos os threads disponíveis

4. **Métricas:**
   - `huginn_circuit_breaker_state{acquirer}` — CLOSED/OPEN/HALF_OPEN
   - `huginn_circuit_breaker_failure_rate{acquirer}` — gauge
   - `huginn_bulkhead_available{acquirer}` — slots disponíveis
   - Alerta: circuit breaker OPEN por > 2min → P0 (página para on-call)

5. **Dashboard de Saúde de Adquirentes:** Painel operacional com approval rate, latência p95, failure rate, estado do circuit breaker — por adquirente, por Stamp, por Cell.

---

### GAP-HUG-003 — Routing Rules Engine sem Otimização Dinâmica de Custo (P0)

**Diagnóstico:** A Routing Rules Engine (seção 2.4) usa regras declarativas JSON com prioridade estática (menor prioridade = primeiro match). As regras são `ROUTING` (seleção de adquirente) ou `VALIDATION` (bloqueio). Não há componente de custo, approval rate histórico, ou performance dinâmica na decisão de roteamento. A rota default (fallback) é fixa por merchant no Vanir.

**Impacto:** Este é o gap com maior impacto financeiro direto. O MDR (Merchant Discount Rate) é composto por interchange (fixo, pago ao emissor), taxa de bandeira (fixa), e markup do adquirente (variável). O markup varia significativamente entre adquirentes, e também varia por volume, produto (crédito/débito), e perfil de risco. Uma engine de roteamento puramente estática não captura essas variações. Exemplo: se Cielo cobra 0.5% de markup em débito contactless e Rede cobra 0.3%, rotear 100% para Cielo (porque é a regra estática de prioridade 1) custa 0.2% a mais por transação. Em R$ 1B/mês de TPV débito, isso são R$ 2M/mês de margem perdida.

Além do custo, a approval rate varia entre adquirentes por segmento. Cielo pode ter 98% de aprovação em crédito parcelado, mas Rede pode ter 99.2%. Rotear parcelado para Rede aumenta revenue sem custo adicional.

**Plano de Correção:**

1. **Extensão do Contrato de Regras — Tipo `COST_OPTIMIZED`:** Adicionar um terceiro tipo de regra além de ROUTING e VALIDATION:
   ```json
   {
     "rule_id": "cost-opt-debit-contactless",
     "type": "COST_OPTIMIZED",
     "priority": 10,
     "conditions": [
       { "field": "transaction.product", "operator": "EQUALS", "value": "debit" },
       { "field": "card.input_mode", "operator": "EQUALS", "value": "CONTACTLESS_EMV" }
     ],
     "candidates": [
       { "acquirer": "CIELO", "weight": 0 },
       { "acquirer": "REDE", "weight": 0 },
       { "acquirer": "STONE", "weight": 0 }
     ],
     "optimization": "LOWEST_COST",
     "signature": "..."
   }
   ```

2. **Acquirer Cost Table (gerenciada no Vanir):** Tabela de custos por adquirente, atualizada mensalmente (ou sob demanda quando contratos mudam):
   - `acquirer_id`, `product` (credit/debit/voucher), `brand` (VISA/MASTER/ELO/etc), `installments_range`, `volume_tier`, `cost_bps` (custo em basis points)
   - Cacheada no L1 do Huginn (mesmo mecanismo de `MasterDataChanged`)
   - Assinada pelo Svalinn (mesma cadeia de confiança das routing rules)

3. **Approval Rate Scoring (realtime):** O Huginn já tem `huginn_approval_rate` como métrica. Estender para coletar approval rate por {adquirente, produto, brand} em sliding window de 1h. Armazenar em Caffeine L1 (dados derivados, não precisa de PG). Quando o tipo é `COST_OPTIMIZED`, a engine calcula:
   ```
   score(acquirer) = (1 - cost_bps/10000) × approval_rate × (1 - slow_call_rate)
   ```
   O acquirer com maior score vence. Os pesos (`weight`) no candidates podem ser usados para override manual (ex: garantir mínimo de 20% para cada adquirente por questões contratuais).

4. **Fallback Determinístico:** Se score empata ou dados insuficientes (cold start), usa a prioridade estática existente. Regras `COST_OPTIMIZED` coexistem com regras `ROUTING` clássicas — não quebra compatibilidade.

5. **Métricas de Custo:**
   - `huginn_transaction_cost_bps{acquirer, product, brand}` — custo efetivo por transação (basis points)
   - `huginn_routing_savings_bps` — diferença entre custo da rota escolhida vs. rota mais cara disponível
   - `huginn_routing_optimization_type{type}` — counter por tipo de regra (ROUTING vs COST_OPTIMIZED)

6. **Dashboard de Rentabilidade:** TPV por adquirente, custo médio por transação, spread entre adquirentes, savings acumulados.

---

### GAP-HUG-004 — Timeout de 30s para Adquirente Inaceitável em Card-Present (P0)

**Diagnóstico:** A Timeout Cascade (seção 3.1) define Socket Timeout = 30s (Huginn → Adquirente), Context Deadline = 32s, SDK Timeout = 35s. Esses valores são documentados como "configuráveis por adquirente", mas o default de 30s é excessivo para cenários card-present.

**Impacto:** No mundo físico (cartão presente), o cliente está no caixa, com fila atrás. A experiência aceitável é < 5s total (tap/insert → resposta na tela). O SLO global do Bifrost é p99 < 200ms para o authorize, mas se a adquirente demora 25s para responder (e o Huginn espera 30s antes de timeout), o cliente já desistiu, o operador já cancelou, e a transação é perdida. Pior: se a adquirente eventualmente aprova após 25s, o Huginn grava APPROVED, mas o cliente já foi embora — gerando uma transação fantasma que precisa de undo/reversal.

**Plano de Correção:**

1. **Timeout Tiered por Cenário (Card-Present vs Card-Not-Present):**

   | Cenário | Socket Timeout | Context Deadline | SDK Timeout | Justificativa |
   | :--- | :--- | :--- | :--- | :--- |
   | Card-Present (chip/contactless) | 12s | 14s | 17s | Cliente no POS, experiência < 5s ideal, < 17s máximo tolerável |
   | Card-Not-Present (typed/e-comm) | 30s | 32s | 35s | Ambiente online, tolerância maior |
   | Transit (TAP_IN, contactless) | 5s | 7s | 10s | Validador de transporte, passageiro em movimento |

2. **Derivação Automática do Cenário:** O Huginn já recebe `input_mode` no payload. Mapear:
   - `CHIP_EMV`, `CONTACTLESS_EMV`, `MAGNETIC_STRIPE`, `FALLBACK_MAGNETIC` → card-present
   - `TYPED` → card-not-present
   - `CONTACTLESS_EMV` + `transit != null` → transit
   - O timeout é selecionado automaticamente, sem campo adicional no payload

3. **Early Timeout Warning:** Se a adquirente não responde em 80% do socket timeout (ex: 9.6s para card-present), o Huginn emite uma métrica `huginn_acquirer_slow_response{acquirer}`. Isso alimenta o circuit breaker (GAP-HUG-002) e o scoring de approval rate (GAP-HUG-003).

4. **Atualizar Seção 3.1 do Huginn.md:** Substituir a tabela de timeouts estáticos por tabela tiered. Documentar a derivação automática.

5. **Atualizar Vanir:** O campo `sdk_timeout_seconds` no contexto do merchant deve suportar valores por cenário (ou ser derivado no Muninn a partir do `input_mode`).

---

### GAP-HUG-005 — X202 (Confirmação) sem Store-and-Forward Resiliente (P0)

**Diagnóstico:** A seção 5.9 documenta que a X202 é "fire-and-forget com retransmissão" e menciona "store-and-forward (advice é point-to-point, entrega garantida)". Porém, não há detalhamento do mecanismo de store-and-forward: onde é persistida a X202 pendente? Qual o retry policy? Qual o timeout máximo de retransmissão? O que acontece se o pod morre entre o APPROVED e o envio da X202?

**Impacto:** Se a X202 não chega à adquirente, o comportamento varia: algumas adquirentes auto-reversam (perda de receita — transação aprovada mas desfeita), outras auto-confirmam (risco financeiro se a transação deveria ter sido desfeita). Em ambos os cenários, o Bifrost perde controle sobre o ciclo transacional. Para high-volume, mesmo 0.01% de X202 perdidas = centenas de transações/dia em estado inconsistente.

**Plano de Correção:**

1. **Tabela `pending_confirmations` no PostgreSQL da Cell:** Após receber X210 com aprovação, Huginn insere um registro na tabela `pending_confirmations` (mesma transaction do INSERT em `payment_events` — sem overhead adicional de I/O):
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

2. **Envio Imediato + Retry Scheduler:** Huginn tenta enviar X202 imediatamente após persistir. Se falha (timeout, connection error), o registro permanece com `confirmed_at = NULL`. Um scheduler (Quarkus `@Scheduled`, 5s interval) consulta `pending_confirmations WHERE confirmed_at IS NULL AND next_retry_at <= NOW()` e retransmite.

3. **Retry Policy:**
   - Max attempts: 10
   - Backoff: exponencial com jitter (5s, 10s, 20s, 40s, 80s, 160s, 300s, 300s, 300s, 300s)
   - Após 10 tentativas (~20min total): marca como `FAILED`, publica evento `ConfirmationFailed` no Kafka para operação reconciliar manualmente
   - Métrica: `huginn_x202_retry_total{acquirer, attempt}`, `huginn_x202_failed_total`

4. **Pod Death Recovery:** Se o pod morre entre APPROVED e envio da X202, o scheduler de outro pod da mesma Cell pega o registro pendente (query na tabela compartilhada). A tabela está no PG da Cell, compartilhado entre todos os pods Huginn daquela Cell.

5. **Cleanup:** Registros com `confirmed_at IS NOT NULL` são elegíveis para archive após 7 dias (movidos para partição cold ou deletados — a confirmação já está registrada em `payment_events` como CONFIRMED).

---

### GAP-HUG-006 — Cache L1 TTL de 30s Causa Thundering Herd Periódico (P1)

**Diagnóstico:** O Caffeine L1 tem `ttl: 30s` e `max-size: 10000`. Em um deployment com N pods Huginn por Cell, todos os pods que cachearam a mesma chave no mesmo segundo terão cache miss simultâneo após 30s, gerando uma rajada de queries ao Dragonfly L2 (ou ao PG, se L2 também expirou).

**Impacto:** Para um merchant ativo com 100 TPS e 10 pods, a cada 30s todos os 10 pods fazem cache miss simultâneo para o contexto desse merchant. Se 500 merchants estão ativos em uma Cell, isso gera ~5000 cache misses simultâneos a cada 30s, criando um padrão de dente de serra na latência do Dragonfly/PG. Em Stamps com alta densidade, o pico de carga periódico pode saturar o Dragonfly e degradar a latência transacional.

**Plano de Correção:**

1. **TTL com Jitter (Randomized Expiration):** Em vez de TTL fixo de 30s, usar TTL = 30s + random(0, 10s). Cada pod, cada chave, expira em momento diferente. Distribui os cache misses uniformemente ao longo do tempo.

2. **Refresh-Ahead (Caffeine `refreshAfterWrite`):** Caffeine suporta refresh assíncrono. Configurar `refreshAfterWrite: 25s` com `expireAfterWrite: 60s`. Quando a chave tem 25s, o próximo acesso dispara refresh assíncrono (retorna valor stale imediatamente, atualiza em background). A chave só é removida se ninguém a acessar por 60s. Isso elimina cache miss para chaves hot — o refresh acontece antes da expiração.

3. **Invalidação por Evento (já existente) como Primary:** Manter `MasterDataChanged` via Kafka como mecanismo primário de invalidação. O TTL passa a ser safety net (caso o evento Kafka se perca), não o mecanismo principal de freshness.

4. **Aumentar TTL Base para 120s:** Com invalidação por evento como primary, o TTL pode ser mais longo (120s). Isso reduz cache misses periódicos em 4x enquanto mantém a garantia de freshness via Kafka.

5. **Documentar no Huginn.md:** Atualizar seção de Cache L1 com configuração refresh-ahead e justificativa.

---

### GAP-HUG-007 — Dragonfly Compartilhado sem Isolamento entre Huginn e Heimdall (P1)

**Diagnóstico:** O padrão global define "1 instância Dragonfly por Stamp, compartilhada entre todas as Cells". Huginn usa Dragonfly para cache L2 (contexto transacional, idempotency, routing rules) e Heimdall usa para cache de topology maps. Não há isolamento de namespace, QoS, ou priorização de operações.

**Impacto:** Dois riscos. Primeiro, um burst de invalidação de topology maps (ex: evento `CellDown` causa refresh de todos os merchants daquela Cell) pode causar eviction LRU de chaves transacionais do Huginn, gerando cache misses no hot path de pagamento. Segundo, uma operação pesada do Heimdall (scan de keyspace, bulk set) pode causar latência spike no Dragonfly, impactando a latência de idempotency check do Huginn (que está no critical path).

**Plano de Correção:**

1. **Namespace Isolation via Key Prefix:** Prefixar todas as chaves Huginn com `txn:` e Heimdall com `topo:`. Configurar eviction policy por prefix (Dragonfly suporta `maxmemory-policy` por database/namespace em versões recentes).

2. **Priorização de Operações:** Configurar Huginn para usar Dragonfly database 0 e Heimdall database 1. Se Dragonfly suportar, atribuir mais memória ao database 0 (transacional).

3. **Rate Limiting no Heimdall:** O Heimdall não deve fazer bulk operations (scan, flushdb) no Dragonfly compartilhado. Invalidações devem ser pontuais (DEL por chave) e rate-limited.

4. **Avaliação de Dragonfly Dedicado:** Para Stamps de alta volumetria (> 5000 TPS), considerar uma instância Dragonfly dedicada para o Huginn. Custo adicional de ~256MB-1GB de RAM por Stamp, mas elimina contention. Incluir como configuração por Stamp (nem todos precisam).

5. **Métricas de Contention:**
   - `dragonfly_cmd_latency_ms{db, cmd}` — latência por database e comando
   - `dragonfly_evictions_total{db}` — evictions por database
   - Alerta: evictions no db0 (Huginn) > 100/min → investigar pressão do Heimdall

---

### GAP-HUG-008 — Kafka Publishing Síncrono no Hot Path (P1)

**Diagnóstico:** O fluxo de escrita (seção 3.5) é: `INSERT no PG local → Kafka publish → (se Kafka falha) kafka_fallback no PG`. O publish no Kafka Global está no hot path — se a latência do Kafka aumenta (broker overloaded, network), a latência do authorize aumenta proporcionalmente.

**Impacto:** O Kafka Global está no Stamp-MGMT (remoto ao Stamp regional). A latência de publish cross-region pode ser 10-50ms em operação normal, mas 200ms+ em picos. Esse tempo é adicionado ao context deadline (que já inclui socket timeout da adquirente + processamento). Para card-present com context deadline de 14s (GAP-HUG-004), cada ms conta. Pior: se o Kafka estiver lento (mas não down), o publish não cai no kafka_fallback (que só ativa quando Kafka está indisponível), mas adia a resposta ao SDK.

**Plano de Correção:**

1. **Kafka Publish Assíncrono (Fire-and-Forget com Buffer):** O Huginn não espera o ack do Kafka no hot path. O publish é feito de forma assíncrona (Kafka `acks=1` para garantir ao menos 1 broker recebeu, mas não espera pelo ack no thread transacional). A resposta ao SDK é enviada assim que o INSERT no PG local completa.

2. **Outbox Pattern com Polling Publisher:** Alternativa mais resiliente ao fire-and-forget: a tabela `payment_events` já funciona como outbox (append-only). Um background thread (ou sidecar) faz polling na tabela e publica no Kafka. Isso desacopla completamente o Kafka do hot path.
   - Polling interval: 100ms (latência máxima de 100ms para centralização, aceitável)
   - Batch size: 100 eventos por batch (Kafka producer batch)
   - Se Kafka indisponível: polling para naturalmente (sem kafka_fallback separado — a tabela `payment_events` É o outbox)

3. **Eliminação da Tabela `kafka_fallback`:** Se adotar o Outbox Pattern, a tabela `kafka_fallback` se torna redundante — `payment_events` já é o buffer durável. Simplifica a arquitetura e elimina a lógica de drainer separado.

4. **Métricas:**
   - `huginn_outbox_lag_ms` — diferença entre `created_at` mais antigo não publicado e NOW()
   - `huginn_outbox_pending_count` — registros pendentes de publicação
   - Alerta: `outbox_lag_ms > 5000` → Kafka lento ou indisponível

---

### GAP-HUG-009 — Ausência de Métricas de Custo e Rentabilidade por Transação (P1)

**Diagnóstico:** As métricas de negócio (seção 3.8) cobrem approval rate, volume financeiro, timeouts, input mode, installments e facilitadores. Não há nenhuma métrica de custo — nem custo por transação, nem custo por adquirente, nem spread entre adquirentes, nem MDR efetivo.

**Impacto:** Sem métricas de custo, é impossível otimizar routing para rentabilidade. O time de operações não sabe se a regra de roteamento atual é ótima ou se está deixando margem na mesa. Decisões de renegociação de contratos com adquirentes ficam baseadas em "feeling" em vez de dados.

**Plano de Correção:**

1. **Métricas de Custo no Huginn:**
   - `huginn_transaction_cost_bps{acquirer, product, brand, installments_bucket}` — custo efetivo em basis points (calculado a partir da acquirer cost table do GAP-HUG-003)
   - `huginn_transaction_revenue_bps{product, brand}` — MDR cobrado do merchant
   - `huginn_transaction_margin_bps` — `revenue_bps - cost_bps` (margem líquida por transação)
   - `huginn_routing_savings_bps` — diferença entre custo da rota escolhida e custo da rota mais cara

2. **Contadores Financeiros:**
   - `huginn_cost_total_cents{acquirer}` — custo acumulado por adquirente
   - `huginn_revenue_total_cents` — receita acumulada
   - `huginn_lost_revenue_cents{reason}` — receita perdida por timeout, decline evitável, etc.

3. **Dashboard de P&L Transacional:** Receita vs custo por hora/dia/semana, breakdown por adquirente, produto, brand. Identificação de segmentos com margem negativa. Simulação de "what-if" com routing alternativo.

4. **Publicação no Kafka para Analytics:** Estender o evento de transação publicado no Kafka Global com campos `cost_bps` e `routing_decision_reason`. O Stamp-MGMT consome para o PostgreSQL Reporting, habilitando análises históricas de custo.

---

### GAP-HUG-010 — Ausência de Cache Warm-Up em Deploy/Restart (P1)

**Diagnóstico:** Quando um pod Huginn inicia (novo deploy, restart, scale-up), o cache L1 Caffeine está vazio. As primeiras transações sofrem cache miss para cada merchant/device/BIN consultado, gerando queries ao Dragonfly L2 e potencialmente ao PG.

**Impacto:** Em rolling deploy de 10 pods, cada pod novo tem cold cache. Se o deploy leva 2 minutos e cada pod processa 500 TPS, são ~60k transações com latência elevada por pod (adicional de ~500μs por cache miss L2, ou ~2ms se miss L2 e hit PG). Em cenários de scale-up rápido (Black Friday, pico de fim de dia), todos os pods novos começam frios simultaneamente, criando uma onda de carga no Dragonfly/PG.

**Plano de Correção:**

1. **Warm-Up via Dragonfly Scan:** No startup, antes de marcar readiness, o pod faz scan das top-N chaves no Dragonfly L2 (ex: top 1000 merchants ativos) e carrega no L1. O Dragonfly mantém LRU, então os itens mais recentemente acessados são os mais prováveis de serem necessários.

2. **Warm-Up Selectivo via PG:** Query `SELECT DISTINCT merchant_id, device_id FROM payment_events WHERE created_at > NOW() - interval '1 hour' ORDER BY created_at DESC LIMIT 1000`. Carrega contexto desses merchants no L1.

3. **Readiness Probe Vinculada ao Warm-Up:** Pod só é marcado Ready (aceita tráfego) quando warm-up completa ou atinge timeout de 10s (o que ocorrer primeiro). Previne que o load balancer envie tráfego para pod com cache frio.

4. **Gradual Traffic Ramp-Up:** Combinação com HPA: pod novo recebe tráfego gradualmente (10% → 50% → 100% ao longo de 30s). Configurável via weight adjustment no Ingress/Service mesh.

---

### GAP-HUG-011 — `payment_events` sem Particionamento Temporal (P1)

**Diagnóstico:** A tabela `payment_events` é append-only (somente INSERT), com `idempotency_key UNIQUE` e `created_at TIMESTAMPTZ`. Não há menção a particionamento. Em alta volumetria, esta tabela cresce indefinidamente.

**Impacto:** PostgreSQL com tabelas grandes (100M+ rows) sofre degradação em: VACUUM (mais lento, mais WAL), index maintenance (B-tree depth aumenta), UNIQUE constraint check (idempotency_key lookup fica mais lento à medida que o índice cresce). Para um gateway de pagamentos com 5000 TPS por Cell, são ~432M rows/dia. Sem particionamento, a tabela atinge 1B rows em ~2.3 dias.

**Plano de Correção:**

1. **Particionamento por Range Temporal (PostgreSQL native):**
   ```sql
   CREATE TABLE payment_events (
       id              BIGSERIAL,
       created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
       idempotency_key VARCHAR(64) NOT NULL,
       -- demais campos...
       PRIMARY KEY (id, created_at)
   ) PARTITION BY RANGE (created_at);

   -- Partições diárias
   CREATE TABLE payment_events_20260314
       PARTITION OF payment_events
       FOR VALUES FROM ('2026-03-14') TO ('2026-03-15');
   ```

2. **Automação de Partições:** pg_partman (extensão PostgreSQL) ou script operacional cria partições futuras automaticamente (7 dias à frente). Partições antigas (> 90 dias) são detached e arquivadas (pg_dump + object storage).

3. **Idempotency Key Uniqueness por Partição:** A UNIQUE constraint em `idempotency_key` deve ser local à partição (ou global via `(idempotency_key, created_at)` composite). Para idempotency de 24h (cenário típico), a consulta é `WHERE created_at > NOW() - interval '24 hours' AND idempotency_key = ?` — atinge no máximo 2 partições (hoje + ontem).

4. **Impacto no Kafka Outbox (GAP-HUG-008):** Se adotar outbox pattern, o polling publisher deve consultar apenas a partição ativa (hoje). Adicionar coluna `published_at TIMESTAMPTZ` na tabela ou usar tabela de controle separada.

---

### GAP-HUG-012 — Reconciliação Cross-Cell para Blind Reversal Incompleta (P2)

**Diagnóstico:** A jornada 5.12 (Blind Reversal) descreve o cenário: SDK timeout na Cell-01 → failover para Cell-02 → Cell-02 envia X400 à adquirente → evento publicado no Kafka. Mas não detalha o que acontece quando a Cell-01 volta online: como reconciliar se a Cell-01 eventualmente recebeu a resposta X210 da adquirente (aprovação) mas a Cell-02 já enviou X400 (reversal)?

**Impacto:** Cenário de inconsistência: Cell-01 tem transação APPROVED (ou mesmo CONFIRMED se a X202 foi enviada), Cell-02 tem REVERSED. A adquirente pode ter processado ambas (se o X400 chegou após a adquirente processar o X200). Sem reconciliação, o merchant pode ser cobrado duas vezes ou o portador pode ter débito fantasma.

**Plano de Correção:**

1. **Reconciliação Automática via Kafka Events:** Quando a Cell-01 volta online, o drainer do SiP (ou do kafka_fallback) publica os eventos pendentes. Um consumer dedicado no Stamp-MGMT (ou no Huginn da Cell) detecta conflito:
   - Se `idempotency_key` aparece como APPROVED na Cell-01 e REVERSED na Cell-02 → emite alerta P1 + undo automático na Cell-01 (X420)
   - Se `idempotency_key` aparece como CONFIRMED na Cell-01 e REVERSED na Cell-02 → emite alerta P0 + refund automático ou escalonamento para operação manual

2. **Campo `reconciliation_status` no `payment_events`:**
   - `NORMAL` — transação processada sem conflito
   - `CONFLICT_DETECTED` — inconsistência cross-cell identificada
   - `RECONCILED` — conflito resolvido (automaticamente ou manualmente)

3. **Tabela de Reconciliação:**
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

4. **Métricas:**
   - `huginn_cross_cell_conflict_total` — counter
   - `huginn_cross_cell_resolution_duration_ms` — tempo até resolução
   - Alerta: conflito não resolvido em > 30min → P0

---

### GAP-HUG-013 — SiP sem Risk-Based Authorization (P2)

**Diagnóstico:** O SiP (seção 3.4) permite apenas `authorize` com `amount ≤ limite configurado`. O limite é um valor fixo (flat), sem considerar o perfil de risco do merchant, histórico de fraude, ou valor médio do ticket.

**Impacto:** Um limite fixo (ex: R$ 500) é excessivamente conservador para um merchant de supermercado (ticket médio R$ 200, risco baixo) e excessivamente permissivo para um merchant de joalheria (ticket médio R$ 5000, risco alto). O flat limit reduz a eficácia do SiP: merchants de baixo risco perdem transações desnecessariamente (cliente com compra de R$ 600 é rejeitado em SiP), enquanto merchants de alto risco acumulam exposição financeira.

**Plano de Correção:**

1. **Limite SiP por Merchant (configurável no Vanir):** Campo `sip_max_amount` no cadastro do merchant. Default: global (ex: R$ 500). Override por merchant baseado em perfil de risco, histórico, e volume médio.

2. **Scoring Simplificado no SiP:**
   - Merchant com histórico > 6 meses e chargeback rate < 0.1% → limite SiP = 2x ticket médio
   - Merchant novo (< 3 meses) → limite SiP = 50% do limite global
   - Merchant com flag `high_risk` → SiP desabilitado (fail-fast durante DB outage)

3. **Ceiling Global:** Independente do perfil, teto máximo absoluto (ex: R$ 10.000) para limitar exposição total.

4. **Métricas SiP:**
   - `huginn_sip_approved_total{risk_tier}` — transações aprovadas em SiP por tier de risco
   - `huginn_sip_rejected_total{reason}` — transações rejeitadas (amount_exceeded, high_risk, disabled)
   - `huginn_sip_exposure_cents` — exposição financeira acumulada em SiP (gauge)

---

### GAP-HUG-014 — SiP Drain Rate Fixo sem Adaptive Throttling (P2)

**Diagnóstico:** O drain rate do SiP é fixo (10 req/s, batch de 50). Não adapta ao estado do DB que está se recuperando nem à carga corrente do Huginn.

**Impacto:** Se o DB volta de um outage de 1h com 36k transações bufferizadas, o drainer leva 60 minutos para drenar a 10 req/s. Durante esse tempo, transações live competem com transações drenadas por recursos do DB. Se o DB está sob carga (recovery de WAL, catch-up de replicação), o drain fixo de 10 req/s pode ser excessivo — causando o DB a falhar novamente e reativando o SiP (loop DRAINING → DEGRADED).

**Plano de Correção:**

1. **Adaptive Drain Rate com PG Health Feedback:**
   - Consultar `pg_stat_activity` para verificar carga do DB
   - Se DB connections < 50% do max → drain rate = 50 req/s
   - Se DB connections entre 50-80% → drain rate = 10 req/s (default)
   - Se DB connections > 80% → drain rate = 2 req/s (mínimo, prioriza tráfego live)

2. **Prioridade de Tráfego Live:** Durante drenagem, tráfego live sempre tem prioridade. Se latência de INSERT para tráfego live excede p99 do baseline em 2x, pausar drenagem.

3. **Drain Deadline:** Se buffer não drenar em 2h, escalonar para P0 (pode indicar problema maior no DB).

---

### GAP-HUG-015 — Ausência de Latency Breakdown por Fase no Hot Path (P2)

**Diagnóstico:** A métrica `huginn_authorize_duration_seconds` registra a duração total do authorize. Não há breakdown por fase: validação (cache lookup + regras), routing decision, ISO8583 serialize, network round-trip à adquirente, ISO8583 deserialize, PG INSERT, Kafka publish.

**Impacto:** Quando a latência p99 excede o SLO (200ms), o time de operações não sabe onde está o bottleneck. Sem breakdown, o debug é trial-and-error. Em produção sob pressão (Black Friday, incidente), trial-and-error é inaceitável.

**Plano de Correção:**

1. **Spans OpenTelemetry por Fase:** O Huginn já usa W3C Trace Context. Adicionar spans explícitos:
   - `huginn.validate` — validações de negócio (cache lookup, regras)
   - `huginn.route` — decisão de roteamento
   - `huginn.serialize` — ISO8583 pack (b8583)
   - `huginn.acquirer.roundtrip` — network round-trip TCP
   - `huginn.deserialize` — ISO8583 unpack
   - `huginn.persist` — INSERT no PG
   - `huginn.publish` — Kafka publish (ou outbox write)

2. **Métricas Prometheus por Fase:**
   - `huginn_phase_duration_seconds{phase, quantile}` — histogram por fase
   - Dashboard: stacked bar chart mostrando composição da latência total

3. **Waterfall View:** No Tempo/Jaeger, o trace mostra cada fase como span child do authorize span. Permite drill-down instantâneo.

---

### GAP-HUG-016 — Ausência de Predictive Scaling / Pre-Warming (P3)

**Diagnóstico:** O Brokkr escala Cells via HPA baseado em CPU/TPS atual. Não há scaling preditivo baseado em padrões históricos (pico de almoço, fim de dia, sazonalidade, Black Friday).

**Impacto:** HPA reativo tem latência de scaling (~2-5min para pod estar Ready com cache quente). Em picos abruptos (ex: início do almoço em shopping — TPS salta 3x em 5min), os primeiros minutos são atendidos por infraestrutura insuficiente, causando latência elevada ou rejeição.

**Plano de Correção:**

1. **Predictive HPA (KEDA + CronScaler):** Configurar KEDA com CronScaler para scale-up programado:
   - `0 11 * * 1-6` → scale para 150% do baseline (almoço weekday/sábado)
   - `0 17 * * 5` → scale para 200% (sexta fim de dia)
   - Cron triggers complementam HPA reativo (que continua ativo)

2. **ML-Based Autoscaler (futuro):** Treinar modelo com séries temporais de TPS por Stamp/Cell para prever picos com 30min de antecedência. Pode usar dados do Kafka Global (PostgreSQL Reporting).

3. **Pre-Warming de Pods:** Pods escalados preventivamente já estarão com cache quente (GAP-HUG-010) quando o pico começar.

---

### GAP-HUG-017 — Kafka Fallback sem Garantia de Ordenação (P3)

**Diagnóstico:** O kafka_fallback drainer reprocessa registros quando Kafka retorna. Não há garantia de ordenação — registros podem ser publicados fora de ordem em relação ao Kafka Global.

**Impacto:** Downstream consumers (PG Reporting no Stamp-MGMT) podem receber CONFIRMED antes de APPROVED para a mesma transação. Para analytics e auditoria, isso gera inconsistências temporárias. Se algum consumer downstream assume ordenação causal, pode falhar.

**Plano de Correção:**

1. **Sequencing Column no `payment_events`:** Adicionar `sequence_id BIGSERIAL` na tabela. O drainer publica respeitando `sequence_id` crescente. Consumers downstream usam `sequence_id` para reordenar se necessário.

2. **Kafka Key = `idempotency_key`:** Todos os eventos da mesma transação vão para a mesma partição Kafka (já que a key determina a partição). Dentro da partição, a ordem é preservada. O drainer deve respeitar essa key.

3. **Se adotar Outbox Pattern (GAP-HUG-008):** O outbox publisher já lê em ordem de `created_at` — resolve o problema naturalmente.

---

### GAP-HUG-018 — Detokenização do PAN sem Isolamento de Memória (P3)

**Diagnóstico:** A seção 3.6 documenta que a detokenização do PAN e Track2 acontece "exclusivamente dentro do conector ISO8583". Não há menção a isolamento de memória (secure enclave, off-heap buffer, mlock, ou zero-copy) para o PAN detokenizado.

**Impacto:** Na JVM (Java 21), o PAN detokenizado reside no heap como `String` ou `byte[]`. O GC pode copiar o objeto múltiplas vezes entre gerações (young → old). Ferramentas de dump (jmap, heap dump) podem extrair o PAN. Em cenário de comprometimento do node, um atacante com acesso ao processo pode fazer heap dump e extrair PANs ativos.

**Plano de Correção:**

1. **Off-Heap Buffer para PAN:** Usar `ByteBuffer.allocateDirect()` para armazenar o PAN detokenizado. O buffer off-heap não é gerenciado pelo GC (sem cópias implícitas). Zerá-lo explicitamente após uso (`buffer.clear()` + `Unsafe.setMemory(0)`).

2. **Scope Mínimo:** O PAN detokenizado deve existir em memória apenas durante a serialização da mensagem ISO8583 (microsegundos). Imediatamente após o `b8583.pack()`, o buffer é zerado.

3. **Desabilitar Heap Dump em Produção:** Configurar JVM com `-XX:+DisableAttachMechanism` e `-Xlog:gc*` sem heap dump. Se heap dump for necessário para debug, requer aprovação operacional e ambiente isolado.

4. **Auditoria PCI-DSS:** Documentar o fluxo de detokenização no contexto PCI DSS, incluindo ciclo de vida do PAN em memória, escopo de acesso, e mecanismos de proteção.

---

## 3. Referência Cruzada com Gaps do Svalinn

Os seguintes gaps do Svalinn (documento `svalinn-gap-analysis.md`) têm impacto direto no Huginn e devem ser implementados em coordenação:

| Gap Svalinn | Impacto no Huginn | Coordenação Necessária |
| :--- | :--- | :--- |
| GAP-03 (TLS Huginn→Adquirente) | Define segurança da conexão ISO8583 | Huginn implementa TLS; Svalinn emite certs `ACQUIRER_CLIENT` |
| GAP-04 (SiP encryption) | Define algoritmo de criptografia do buffer SiP | Huginn implementa; Svalinn fornece KEK via Vault Transit |
| GAP-05 (Routing Rules governance) | Regras passam por approval gate antes de chegar ao Huginn | Vanir + Svalinn implementam; Huginn valida assinatura |
| GAP-06 (Certificate binding ingress) | Hardening do header `X-Merchant-ID` | Ingress + Huginn implementam defense-in-depth |
| GAP-09 (Dragonfly L2 security) | mTLS/ACL para Dragonfly compartilhado | Svalinn emite cert; Dragonfly configura ACL |
| GAP-15 (Payload signing) | Assinatura de payloads Muninn→Huginn para integridade | Svalinn define esquema; Huginn valida |

---

## 4. Priorização e Roadmap

### Tabela de Priorização

| ID | Gap | Prioridade | Impacto | Esforço | Sprint |
| :--- | :--- | :--- | :--- | :--- | :--- |
| GAP-HUG-001 | Connection Pool para Adquirentes | P0 | Latência + throughput | M | 1-2 |
| GAP-HUG-002 | Circuit Breaker por Adquirente | P0 | Fault isolation | M | 1-2 |
| GAP-HUG-003 | Routing com Otimização de Custo | P0 | Receita (MDR) | L | 2-4 |
| GAP-HUG-004 | Timeout Tiered Card-Present | P0 | UX + transações perdidas | S | 1 |
| GAP-HUG-005 | X202 Store-and-Forward | P0 | Integridade transacional | M | 2-3 |
| GAP-HUG-006 | Cache L1 Thundering Herd | P1 | Latência periódica | S | 3 |
| GAP-HUG-007 | Dragonfly Isolamento | P1 | Contention | S | 3 |
| GAP-HUG-008 | Kafka Async / Outbox Pattern | P1 | Latência hot path | M | 3-4 |
| GAP-HUG-009 | Métricas de Custo/Rentabilidade | P1 | Visibilidade financeira | M | 4-5 |
| GAP-HUG-010 | Cache Warm-Up no Deploy | P1 | Cold-start penalty | S | 4 |
| GAP-HUG-011 | Particionamento payment_events | P1 | Performance DB long-term | M | 5 |
| GAP-HUG-012 | Reconciliação Cross-Cell | P2 | Consistência | M | 5-6 |
| GAP-HUG-013 | SiP Risk-Based Authorization | P2 | Eficácia SiP | S | 6 |
| GAP-HUG-014 | SiP Adaptive Drain Rate | P2 | Resiliência | S | 6 |
| GAP-HUG-015 | Latency Breakdown por Fase | P2 | Observabilidade | S | 4 |
| GAP-HUG-016 | Predictive Scaling | P3 | Eficiência de recursos | M | 7-8 |
| GAP-HUG-017 | Kafka Fallback Ordering | P3 | Consistência eventual | S | 7 |
| GAP-HUG-018 | PAN Secure Memory | P3 | Segurança PCI | S | 8 |

**Legenda de Esforço:** S = Small (1-3 dias), M = Medium (1-2 semanas), L = Large (3-4 semanas)

### Plano de Execução (10 Sprints)

**Sprint 1 — Foundation (Latência + Fault Isolation):**
- GAP-HUG-004: Timeout tiered por cenário (quick win, apenas configuração)
- GAP-HUG-001: Connection pool para adquirentes (início)
- GAP-HUG-002: Circuit breaker por adquirente (início)

**Sprint 2 — Resilience:**
- GAP-HUG-001: Connection pool (conclusão + testes de carga)
- GAP-HUG-002: Circuit breaker + bulkhead (conclusão)
- GAP-HUG-005: X202 store-and-forward (início)

**Sprint 3 — Performance:**
- GAP-HUG-003: Routing com otimização de custo (início — acquirer cost table no Vanir)
- GAP-HUG-005: X202 store-and-forward (conclusão)
- GAP-HUG-006: Cache L1 refresh-ahead + TTL jitter
- GAP-HUG-007: Dragonfly namespace isolation

**Sprint 4 — Cost Optimization + Observability:**
- GAP-HUG-003: Routing engine COST_OPTIMIZED (conclusão)
- GAP-HUG-008: Kafka outbox pattern
- GAP-HUG-009: Métricas de custo (início)
- GAP-HUG-010: Cache warm-up no deploy
- GAP-HUG-015: Latency breakdown por fase

**Sprint 5 — Data Management:**
- GAP-HUG-009: Métricas de custo (conclusão + dashboard)
- GAP-HUG-011: Particionamento payment_events
- GAP-HUG-012: Reconciliação cross-cell (início)

**Sprint 6 — SiP Hardening:**
- GAP-HUG-012: Reconciliação cross-cell (conclusão)
- GAP-HUG-013: SiP risk-based authorization
- GAP-HUG-014: SiP adaptive drain rate

**Sprint 7-8 — Otimização:**
- GAP-HUG-016: Predictive scaling (KEDA CronScaler)
- GAP-HUG-017: Kafka fallback ordering
- GAP-HUG-018: PAN secure memory

**Sprint 9-10 — Validação + Chaos:**
- Testes de carga end-to-end com todos os gaps implementados
- Chaos engineering: kill acquirer, kill DB, kill Kafka, network partition, pod death durante X202
- Benchmark: TPS antes vs depois, latência p99 antes vs depois, custo por transação antes vs depois
- Documentação final (Huginn.md v8.0)

---

## 5. Impacto Financeiro Estimado

| Categoria | Antes (estimativa) | Depois | Ganho |
| :--- | :--- | :--- | :--- |
| Transações perdidas por timeout card-present | ~0.3% | < 0.05% | 6x redução |
| Margem perdida por routing sub-ótimo | ~R$ 2M/mês (1B TPV) | < R$ 500k/mês | ~R$ 1.5M/mês |
| Downtime por cascading failure (sem circuit breaker) | ~30min/mês | < 5min/mês | 6x melhoria |
| Latência p99 authorize (card-present) | ~180ms + outliers 5s+ | < 150ms, outliers < 1s | Previsibilidade |
| Custo infra por transação | Baseline | -15% (predictive scaling + warm-up) | Eficiência |

---

## 6. ADRs Sugeridas

| ID | Título | Escopo |
| :--- | :--- | :--- |
| ADR-BIFROST-030 | Connection Pooling Persistente para Adquirentes ISO 8583 | Desempenho |
| ADR-BIFROST-031 | Circuit Breaker e Bulkhead por Adquirente (Resilience4j) | Resiliência |
| ADR-BIFROST-032 | Routing Rules Engine com Tipo COST_OPTIMIZED | Negócio |
| ADR-BIFROST-033 | Timeout Tiered por Cenário (Card-Present / CNP / Transit) | Desempenho |
| ADR-BIFROST-034 | Outbox Pattern para Kafka Publishing (eliminação de kafka_fallback) | Arquitetura |
| ADR-BIFROST-035 | Particionamento Temporal de payment_events (pg_partman) | Dados |
| ADR-BIFROST-036 | X202 Store-and-Forward com pending_confirmations | Resiliência |
