# MUN-000 / STORY-006: Topology Map Consumer

**Epic:** MUN-000 — Fundação Muninn | **Status:** Draft | **Estimativa:** 1 semana | **Bloqueado por:** STORY-002

## 1. Objetivo

Implementar **topology map consumer** — módulo que consome mapas de topologia assinados do Heimdall e os valida antes de usar. O SDK deve:
1. Fetch topologia do Heimdall a cada 6h ou quando expirada
2. Validar assinatura RSA-2048 do mapa
3. Cache local com TTL
4. Refresh automático no background
5. Fallback para mapa cached se Heimdall indisponível

---

## 2. Especificação

### 2.1 Topology Map Contract

```protobuf
message TopologyMap {
  string merchant_id = 1;
  string version = 2;                // "3.0.0"
  int64 issued_at = 3;               // Unix timestamp
  int64 expires_at = 4;              // issued_at + 6h

  string home_cell = 5;              // "ubc-br-1"
  repeated string spare_cells = 6;   // ["ubc-br-2", "ubc-us-1"]
  map<string, string> endpoints = 7; // {"ubc-br-1": "https://ubc-br-1.bifrost.io"}

  string signature_algorithm = 8;    // "RSA_2048_SHA256"
  bytes signature = 9;               // Heimdall RSA signature
  string signed_by = 10;             // "Heimdall v3.0.0"
}
```

### 2.2 Validation Flow

```
1. Fetch from Heimdall (or use cached)
   ↓
2. Deserialize protobuf
   ↓
3. Check expiration: expires_at > now?
   ↓
4. Verify RSA signature (use Heimdall public key)
   ↓
5. If OK: cache + use
   If FAIL: use old cache or PANIC_MODE
```

### 2.3 Background Refresh

```
Every 6 hours:
  1. Check if cached map expired
  2. If yes: fetch new map from Heimdall
  3. Validate signature
  4. Update cache
  5. On failure: keep using old map (graceful degradation)
  6. Log: "Topology map refreshed (v3.0.0, expires 2026-02-24)"
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Topology Map Consumption

Scenario: Valid topology map - cached and used
  Given Heimdall returns a signed topology map
    And signature is valid (RSA-2048 verified)
    And TTL is 6 hours
  When SDK validates
  Then map is stored in local cache
    And used for routing decisions
    And RULE-MUN-04 is satisfied

Scenario: Invalid signature - reject
  Given a topology map with tampered signature
  When SDK validates
  Then signature verification fails
    And map is REJECTED
    And old cached map is used (fallback)
    And error is logged

Scenario: Expired map - fetch new one
  Given cached map expired (expires_at < now)
  When background refresh task runs
  Then SDK fetches new map from Heimdall
    And validates signature
    And updates cache

Scenario: Heimdall unavailable - use fallback
  Given Heimdall is unreachable (503)
  When SDK tries to fetch new map
  Then fetch fails gracefully
    And old cached map is used (still valid)
    And transactional flow not impacted
    And log shows "Topology fetch failed, using cached"

Scenario: Version mismatch - still accept
  Given a topology map with version="3.1.0" (future)
  When SDK validates
  Then map is accepted (forward-compatible)
    And used for routing
```

---

## 4. Sub-tarefas

- [ ] 4.1: Implement TopologyMap protobuf
- [ ] 4.2: Heimdall client (fetch topology API)
- [ ] 4.3: RSA-2048 signature validation
- [ ] 4.4: Local cache storage (SQLite or file)
- [ ] 4.5: Background refresh scheduler (6h interval)
- [ ] 4.6: Fallback logic (use old cache on error)
- [ ] 4.7: Testes de validação (valid/invalid/expired/tampered)
- [ ] 4.8: Integration with STORY-001 (Router uses topology)

---

## 5. Referência: RULE-MUN-04

> **Topology Map Validation**
>
> All topology maps from Heimdall MUST be validated:
> - RSA-2048 signature verification
> - TTL check (expires_at > now)
> - Cached locally for 6 hours
> - Refresh automatically if expired
> - Fallback to old cache if Heimdall unavailable
