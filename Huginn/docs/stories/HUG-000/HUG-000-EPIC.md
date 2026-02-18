# HUG-000: Fundação Huginn (Transaction Orchestrator)

**Epic Type:** Foundation / Core Logic
**Versão:** 3.0.0
**Status:** Draft
**Autor:** Bifrost Payment Team
**Data de Criação:** 2026-02-17
**Escopo:** Stateless Payment Processing Engine

---

## 1. Objetivo Executivo

Implementar **Huginn**, o orquestrador stateless de transações do Bifrost. Huginn é responsável pela lógica de autorização, captura e estorno de transações de pagamento, seguindo regras JSON assinadas e integrado com múltiplos backends (BIN lookup via Mimir, autorização via OPA, persistência via Yggdrasil Sidecar).

Huginn é completamente **stateless** — qualquer dados necessários são buscados do Yggdrasil Sidecar via gRPC, garantindo escalabilidade horizontal infinita.

---

## 2. Contexto Técnico

### Posição na Arquitetura

```
                Terminal (Muninn)
                      ↓ (mTLS)
        ┌─────────────────────────────┐
        │  Huginn Gateway             │  ← TLS termination
        │  (Port 443)                 │
        └──────────────┬──────────────┘
                       ↓ (gRPC)
        ┌──────────────────────────────────┐
        │  Huginn Core (Stateless)        │  ← N replicas (HPA)
        │  - Authorize()                   │
        │  - Capture()                     │
        │  - Cancel()                      │
        │  - Rules Engine (JSON)           │
        └──────────────┬───────────────────┘
                       ↓ (gRPC localhost)
        ┌──────────────────────────────────┐
        │  Yggdrasil Sidecar (Local Pod)  │  ← Cache, persistence
        │  - Cache L1 (Caffeine)           │
        │  - YugabyteDB connector          │
        │  - Journal (append-only events)  │
        └──────────────┬───────────────────┘
                       ↓ (JDBC)
        ┌──────────────────────────────────┐
        │  YugabyteDB (Cell-specific DB)  │
        │  - Journal table (events)        │
        │  - Config cache                  │
        │  - Signed rules store            │
        └──────────────────────────────────┘
```

### Pilares Arquiteturais

| Pilar | Descrição | Implementação |
|-------|-----------|---------------|
| **Statelessness Puro** | Huginn NUNCA guarda estado entre requisições | Dados sempre buscados do Sidecar |
| **Rules-as-Data** | Lógica declarativa em JSON (não hardcoded) | JSON assinado via Svalinn |
| **Isolamento de Conectores** | Integrações externas em Pods separados (Bulkheads) | Go connectors (Cielo, Rede, Stone, etc.) |
| **Transações Atômicas** | Cada transação é indivisível (all-or-nothing) | Journal (WAL) no YugabyteDB |
| **Observabilidade Total** | 100% das transações rastreáveis | OpenTelemetry Traces + Metrics + Logs |

---

## 3. Escopo das Stories

| Story | Descrição | Estimativa | Prioridade |
|-------|-----------|-----------|-----------|
| **STORY-001** | **Core Engine** — Stateless motor de transações, máquina de estados, integração Sidecar | 55 SP | P0 |
| **STORY-002** | **API REST** — Endpoints Authorize, Capture, Reversal com idempotência | 34 SP | P0 |
| **STORY-003** | **Mimir Integration** — BIN lookup (card issuer) com fallback | 21 SP | P1 |
| **STORY-004** | **OPA Integration** — Policy-based authorization decisions | 34 SP | P1 |
| **STORY-005** | **Circuit Breaker** — Explicit circuit breaker para Sidecar | 21 SP | P1 |
| **STORY-006** | **Observabilidade** — TPS metrics, latency histograms, SLIs/SLOs | 34 SP | P1 |

---

## 4. Requisitos Globais

### Requisitos Funcionais

| ID | Requisito | Critério de Aceitação |
|----|-----------|----------------------|
| **FR-HUG-01** | Huginn DEVE processar transações ISO 8583 stateless | Nenhum estado em memória entre requisições |
| **FR-HUG-02** | Huginn DEVE integrar com Yggdrasil Sidecar via gRPC | Latência < 5ms (localhost) |
| **FR-HUG-03** | Huginn DEVE executar regras JSON assinadas | JSON validado via assinatura Svalinn |
| **FR-HUG-04** | Huginn DEVE suportar BIN lookup com fallback | Se Mimir offline, usa cache local |
| **FR-HUG-05** | Huginn DEVE ter circuit breaker para falhas persistentes | Abre após 5 erros consecutivos |
| **FR-HUG-06** | Huginn DEVE persistir transações atomicamente | WAL (Journal) garante durabilidade |

### Requisitos Não-Funcionais

| ID | Requisito | Target |
|----|-----------|--------|
| **NFR-HUG-01** | **Latência P99** | < 100ms (authorization) |
| **NFR-HUG-02** | **Throughput** | > 1.000 TPS por Pod |
| **NFR-HUG-03** | **Availability** | 99.99% uptime |
| **NFR-HUG-04** | **Memory Footprint** | < 512MB per Pod (JVM heap) |
| **NFR-HUG-05** | **Startup Time** | < 5 segundos (native build) |
| **NFR-HUG-06** | **Observability** | 100% das transações em traces OTLP |

---

## 5. Regras de Negócio (HUG Rules)

### RULE-HUG-01: Statelessness Absoluto

**Descrição:** Huginn NUNCA guarda estado mutável em memória entre requisições. Qualquer dado necessário DEVE ser:
- Injetado na requisição (headers, payload)
- Buscado do Yggdrasil Sidecar (cache L1 ou DB)

**Consequência:** Huginn é totalmente replaceable — qualquer replica pode processar qualquer transação.

---

### RULE-HUG-02: Todas as Transações via Yggdrasil

**Descrição:** TODA operação de I/O de dados DEVE passar pelo Yggdrasil Sidecar via gRPC localhost. Nenhuma conexão direta com YugabyteDB.

**Benefício:** Sidecar gerencia cache L1, batching de queries, fallback offline (SiP).

---

### RULE-HUG-03: BIN Lookup com Fallback

**Descrição:** BIN lookup para determinar card issuer DEVE tentar Mimir primeiro (< 5ms timeout). Se timeout/error, usar cache local.

**Lógica:**
```
1. Início: BIN = 411111 (Visa)
2. TRY: Mimir.GetBankInfo(411111) com timeout=5ms
3. SE timeout/erro:
     → Usar cache local (TTL 24h)
     → Log warning "BIN lookup failed, using cache"
     → Continuar transação
4. SE cache também vazio:
     → Usar default rules (pode negar transação se regras exigem BIN)
```

---

### RULE-HUG-04: Circuit Breaker para Sidecar

**Descrição:** Se Sidecar falha 5 requisições consecutivas, circuit breaker ABRE. Nova tentativa após 30s.

```
Estados:
- CLOSED: Normal, Sidecar respondendo
- OPEN: Sidecar não respondendo, rejeita novas requisições rápido
- HALF_OPEN: Tentando recuperar (próxima requisição testa)

Transitions:
- CLOSED → OPEN: Quando failureCount == 5
- OPEN → HALF_OPEN: Após timeout (30s)
- HALF_OPEN → CLOSED: Se requisição sucede
- HALF_OPEN → OPEN: Se requisição falha
```

---

## 6. Data Contracts

### TransactionRequest (gRPC)

```protobuf
message AuthorizeRequest {
  string pan = 1;                  // 4111111111111111 (masked in logs)
  int64 amount_cents = 2;          // 10000 = R$ 100,00
  string mcc = 3;                  // Merchant Category Code
  string merchant_id = 4;          // Mid
  string terminal_id = 5;          // Tid
  string processing_code = 6;      // ISO field 3
  string date_time = 7;            // ISO field 7
  string stan = 8;                 // ISO field 11
  map<string, string> metadata = 9; // Custom fields
}

message AuthorizeResponse {
  bool approved = 1;
  string response_code = 2;        // "00" (approved), "51" (declined), etc.
  string transaction_id = 3;       // Unique ID for reversal
  string reason = 4;               // "BIN not found in cache", etc.
  int64 latency_ms = 5;
}
```

### Rules JSON (Signed by Svalinn)

```json
{
  "version": "3.0.0",
  "rules": [
    {
      "id": "rule-visa-international",
      "condition": {
        "bin": { "issuers": ["visa", "visa_debit"] },
        "country": { "not_in": ["BR"] }
      },
      "decision": {
        "approve": false,
        "reason": "international_not_allowed"
      }
    },
    {
      "id": "rule-bin-not-found",
      "condition": {
        "bin": { "found": false }
      },
      "decision": {
        "approve": false,
        "reason": "bin_lookup_failed"
      }
    }
  ],
  "signature": "sig_svalinn_..." // Assinado por Svalinn
}
```

---

## 7. Critérios de Sucesso do Epic

Este Epic é considerado **COMPLETO** quando:

- [ ] STORY-001: Huginn Core processa transações end-to-end
- [ ] STORY-002: API REST Authorize/Capture/Reversal funcional
- [ ] STORY-003: Mimir integration com fallback testado
- [ ] STORY-004: OPA policies avaliadas corretamente
- [ ] STORY-005: Circuit breaker protege Sidecar
- [ ] STORY-006: Métricas e SLOs coletadas
- [ ] Smoke tests passando (HUG-smoke-test.sh)
- [ ] Load tests: > 1.000 TPS por Pod, P99 < 100ms
- [ ] Deploy em staging Kubernetes validado
- [ ] Documentation completa (gRPC contracts, runbook)

---

## 8. Referências Externas

| Ref | Descrição |
|-----|-----------|
| **ARCHITECTURE-OVERVIEW.md** | Visão geral Huginn e Bifrost Chain |
| **ADR-002** | Decisão: Statelessness Pure |
| **ADR-003** | Decisão: Sidecar Pattern para I/O |
| **gRPC-CONTRACTS.md** | Interface Huginn ↔ Sidecar |

---

**Próximas Ações:**
→ Detalhar STORY-001 (Core Engine)
→ Preparar skeleton Go/Java code
→ Setup Testcontainers (YugabyteDB)

