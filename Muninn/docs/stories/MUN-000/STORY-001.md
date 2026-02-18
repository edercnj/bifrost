# MUN-000 / STORY-001: Runtime + Router (CSLB)

**Epic:** MUN-000 — Fundação Muninn
**Status:** Draft
**Prioridade:** P0 (Crítico)
**Estimativa:** 2 semanas
**Autor:** Eder
**Bloqueado por:** —

---

## 1. Objetivo

Implementar o **muninn-router** — o motor de Client-Side Load Balancing (CSLB) que permite ao SDK decidir para qual célula (UBC) enviar requisições, implementando jitter, backoff exponencial e failover automático. Isto elimina a necessidade de Load Balancers centralizados.

---

## 2. Contexto

Atualmente, arquiteturas tradicionais usam load balancers centralizados (F5, AWS ALB) para distribuir tráfego entre servidores. Isto cria:
- **SPOF** (Single Point of Failure) no LB
- **Latência do primeiro salto** (path até o LB)
- **Overhead de capacidade** (escalar o LB é caro)

O CSLB **move a inteligência para o cliente**: o SDK consulta um mapa de topologia (fornecido por Heimdall), seleciona a melhor célula baseado em critérios (latência, disponibilidade), e envia diretamente. Se a célula falhar, o SDK tenta a próxima (failover).

---

## 3. Especificação

### 3.1 Componentes Envolvidos

**muninn-router:**
- `TopologyMap` (record): mapa de células (Home + Spares) com endpoints
- `RouterEngine` (class): lógica de seleção (home-first, jitter, failover)
- `RetryPolicy` (enum): backoff exponencial com jitter

**Dados de entrada:**
- Topology map (from Heimdall): `{"home_cell": "ubc-br-1", "spare_cells": ["ubc-br-2", "ubc-us-1"]}`
- Histórico de falhas (in-memory): quais células falharam

**Dados de saída:**
- `RoutingDecision`: célula selecionada + URL endpoint + retry parameters

### 3.2 Data Contracts

```protobuf
// muninn.proto (v3)

message TopologyMap {
  string merchant_id = 1;
  string home_cell = 2;           // e.g., "ubc-br-1"
  repeated string spare_cells = 3; // e.g., ["ubc-br-2", "ubc-us-1"]
  map<string, string> endpoints = 4; // cell_name -> "https://ubc-br-1.bifrost.io"
  int64 ttl_seconds = 5;          // Válido por quanto tempo
  int64 cached_at_timestamp = 6;  // Quando foi cachedo locally
}

message RoutingDecision {
  string selected_cell = 1;
  string endpoint_url = 2;
  int32 retry_count = 3;          // Quantas tentativas já fez
  RetryStrategy retry_strategy = 4;
}

enum RetryStrategy {
  RETRY_FIRST_SPARE = 0;
  RETRY_ALL_SPARES = 1;
  PANIC_MODE = 2;
}
```

### 3.3 Algoritmo de Seleção (CSLB)

```
function selectCell(merchant_id, current_topology) {
  // 1. Preferred: Home Cell (sticky session)
  if (isHealthy(home_cell)) {
    return selectWithJitter(home_cell, JITTER_PERCENT=10);
  }

  // 2. Fallback: First available Spare
  for each spare in spare_cells {
    if (isHealthy(spare)) {
      recordFailover(home_cell, spare);
      return selectWithJitter(spare, JITTER_PERCENT=5);
    }
  }

  // 3. Panic: Se todas as células falharam, ativar panic mode
  activatePanicMode("ALL_CELLS_UNREACHABLE");
  return selectFromOfflineJournal();
}

function selectWithJitter(cell, jitter_percent) {
  // Adiciona jitter (randomness) para evitar "thundering herd"
  delay_ms = random(0, BASE_LATENCY_MS * jitter_percent / 100);
  wait(delay_ms);
  return cell;
}
```

### 3.4 Retry com Backoff

```
Tentativa 1: Imediato
Tentativa 2: 100ms + jitter (0-50ms)
Tentativa 3: 300ms + jitter (0-150ms)
Tentativa 4: 900ms + jitter (0-450ms)
Max: 4 tentativas, max 2 segundos total
```

**Fórmula:** `delay = (BASE_DELAY_MS * 3^attempt) + random(0, BASE_DELAY_MS * 3^attempt / 2)`

### 3.5 Diagrama de Sequência (Mermaid)

```mermaid
sequenceDiagram
  participant App as App (Swift/Kotlin)
  participant SDK as muninn-router
  participant Heimdall as Heimdall<br/>(Topology)
  participant HomeCell as Home Cell<br/>(UBC-BR-1)
  participant SpareCell as Spare Cell<br/>(UBC-BR-2)

  App->>SDK: submitTransaction(payload)

  rect rgb(200, 200, 255)
    note over SDK: 1. Consultar topology map (cache ou Heimdall)
    SDK->>Heimdall: getTopologyMap(merchant_id)
    Heimdall-->>SDK: {home: "ubc-br-1", spares: ["ubc-br-2"]}
  end

  rect rgb(200, 255, 200)
    note over SDK: 2. Tentar Home Cell com jitter
    SDK->>SDK: delay(jitter)
    SDK->>HomeCell: POST /transaction (mTLS)
  end

  alt Home Cell responde em < 5s
    HomeCell-->>SDK: 200 OK
    SDK-->>App: ✓ Transaction ID
  else Home Cell timeout (5s)
    note over SDK: 3. Failover para Spare
    SDK->>SpareCell: POST /transaction (mTLS)
    SpareCell-->>SDK: 200 OK
    SDK->>SDK: recordFailover(home→spare)
    SDK-->>App: ✓ Transaction ID
  else Spare também falha
    note over SDK: 4. Panic Mode + Journal
    SDK->>SDK: activatePanicMode()
    SDK->>SDK: persistToJournal(payload, idempotency_key)
    SDK-->>App: ⚠️ OFFLINE: stored for retry
  end
```

### 3.6 State Machine (Células)

```mermaid
stateDiagram-v2
  [*] --> HEALTHY: App inicia

  HEALTHY --> DEGRADED: 1 falha
  HEALTHY --> DOWN: 3 falhas consecutivas

  DEGRADED --> HEALTHY: Health check OK
  DEGRADED --> DOWN: 2 falhas adicionais

  DOWN --> PROBING: 30s timeout
  PROBING --> HEALTHY: Health check OK
  PROBING --> DOWN: Health check falha

  DOWN --> [*]: Permanent removal (após 72h)
```

---

## 4. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Client-Side Load Balancing (CSLB)

Scenario: Home cell disponível - usar home cell
  Given um SDK com topology map válido
    And home cell "ubc-br-1" está saudável
  When submeto uma transação
  Then o SDK envia para "ubc-br-1"
    And adiciona jitter (0-10% do delay base)

Scenario: Home cell timeout - failover para spare
  Given topology map com home="ubc-br-1", spares=["ubc-br-2"]
  When "ubc-br-1" não responde em 5s
  Then o SDK tenta "ubc-br-2"
    And registra failover em log (trace)
    And incrementa métrica muninn.cslb.failover_rate

Scenario: Retry com backoff exponencial
  Given uma transação com retry máximo=4
  When há falha de conectividade
  Then os delays são: 0ms, ~100ms, ~300ms, ~900ms
    And cada delay tem jitter ±50%
    And tempo total < 2 segundos

Scenario: Seleção justa (thundering herd prevention)
  Given 100 clientes tentando acessar home cell
  When submetem simultaneamente
  Then os delayss dos jitters são distribuídos
    And não há spike abrupto (thundering herd)

Scenario: Topology map expirado
  Given um mapa cached com TTL=1h
    And já passaram 2h
  When submeto uma transação
  Then o SDK consulta Heimdall por novo mapa
    And usa o novo mapa para seleção
    And atualiza cache local
```

---

## 5. Sub-tarefas

- [ ] 5.1: Definir protobuf para TopologyMap, RoutingDecision, RetryPolicy
- [ ] 5.2: Implementar RouterEngine.selectCell() em C++ (core compartilhado)
- [ ] 5.3: Implementar RetryPolicy com backoff exponencial + jitter
- [ ] 5.4: Wrapper Kotlin (Android) com Android Keystore integration
- [ ] 5.5: Wrapper Swift (iOS) com Secure Enclave integration
- [ ] 5.6: Testes unitários (RouterEngine) com 95% coverage
- [ ] 5.7: Testes de integração (e2e com mock Heimdall)
- [ ] 5.8: Benchmarks de performance (latência de seleção < 5ms)
- [ ] 5.9: Documentação (routing algorithm, configuration)
- [ ] 5.10: Demo com múltiplas células (docker-compose)

---

## 6. Dependências

- **Bloqueia:** STORY-003 (Journal precisa saber qual célula foi selecionada)
- **Bloqueia:** STORY-004 (Panic Mode usa router)
- **Depende de:** Heimdall 3.0.0 (topology API)
- **Integra com:** STORY-002 (mTLS precisa de router para definir endpoint)

---

## 7. Referências

- [ARCHITECTURE-OVERVIEW.md](../ARCHITECTURE-OVERVIEW.md) — Muninn Router
- [ADR-SDK-002](../adr/ADR-SDK-002-cslb.md) — Decision: Client-Side Load Balancing
- [RFC 7234](https://tools.ietf.org/html/rfc7234) — HTTP Caching (topology map)
- [Exponential backoff strategy](https://en.wikipedia.org/wiki/Exponential_backoff)
