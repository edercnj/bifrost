# MIM-000 / STORY-005: CAPK Security & Staged Rollout

**Epic:** MIM-000 — Fundação Mimir
**Status:** Draft
**Priority:** P1
**Blocked By:** STORY-001, STORY-003
**Author:** Bifrost Payments Team

---

## Objetivo

Implementar **CAPK lifecycle management** com:
- **HSM Storage** (Svalinn): CAPKs armazenadas em Hardware Security Module
- **Staged Rollout** (RULE-MIM-02): canary → 10% → 50% → 100% com health checks
- **Key Rotation:** periodic rotation de certificados de CA
- **Audit Trail:** auditoria de cada mudança de estágio

---

## Contexto

**CAPKs (Certification Authority Public Keys)** são usadas pelo terminal para validar certificados de cartão offline. Cada CAPK é um par (RID, CA Index) e muda periodicamente por:
- Compromisso de chave privada
- Rotação preventiva (ex: annually)
- Atualização por bandeira (Visa, MC)

RULE-MIM-02 garante zero-downtime deployment via **staged rollout**:
1. **Canary (1%):** 1% dos terminais recebem nova CAPK
2. **Validação (24h):** verificar if erro rate > 0.1%
3. **Scaling 10% (24h)**
4. **Scaling 50% (24h)**
5. **GA 100%**

Rollback automático se erro > 0.1% em qualquer estágio.

---

## Especificação

### 1. CAPK Lifecycle State Machine

```mermaid
stateDiagram-v2
    [*] --> IMPORTED: Upload CAPK
    IMPORTED --> CANARY: Start Staging
    CANARY --> VALIDATING: Canary OK (1%)
    VALIDATING --> SCALING_10: 24h OK
    SCALING_10 --> SCALING_50: 24h OK
    SCALING_50 --> GA: 24h OK
    GA --> DEPRECATED: EOL
    DEPRECATED --> [*]

    CANARY --> ROLLBACK: Error > 0.1%
    VALIDATING --> ROLLBACK: Error > 0.1%
    SCALING_10 --> ROLLBACK: Error > 0.1%
    SCALING_50 --> ROLLBACK: Error > 0.1%
    ROLLBACK --> IMPORTED: Rollback Complete
```

### 2. Svalinn Integration

**API:** `POST /api/v1/svalinn/keys/capk/import`

```protobuf
message ImportCapkRequest {
    string rid = 1;
    string ca_public_key_index = 2;
    bytes ca_public_key = 3;
    bytes certificate_pem = 4;
    google.protobuf.Timestamp expiry = 5;
    string source_system = 6;  // "mimir"
}

message ImportCapkResponse {
    string hsm_key_id = 1;     // "svalinn://key-visa-capk-01-2026"
    string key_status = 2;     // "STORED"
    google.protobuf.Timestamp stored_at = 3;
}
```

### 3. REST API Endpoints

#### POST /api/v1/mimir/capks/import
Import nova CAPK via Svalinn HSM

**Request:**
```json
{
  "rid": "A0000000031010",
  "caPublicKeyIndex": "02",
  "certificatePem": "-----BEGIN CERTIFICATE-----\n...",
  "expiryDate": "2027-02-17T00:00:00Z",
  "sourceScheme": "VISA"
}
```

**Response (201 Created):**
```json
{
  "id": 2,
  "rid": "A0000000031010",
  "caPublicKeyIndex": "02",
  "hsmKeyId": "svalinn://key-visa-capk-02-2026",
  "lifecycleStage": "IMPORTED",
  "stagedRolloutPercent": 0,
  "status": "ACTIVE"
}
```

#### POST /api/v1/mimir/capks/{id}/rollout/start
Iniciar staged rollout

**Request:**
```json
{
  "targetStage": "CANARY",
  "canaryPercent": 1,
  "reason": "Q1 2026 CAPK rotation - Visa mandate"
}
```

**Response (200 OK):**
```json
{
  "id": 2,
  "lifecycleStage": "CANARY",
  "stagedRolloutPercent": 1,
  "stageStartTime": "2026-02-17T10:00:00Z",
  "expectedStageEndTime": "2026-02-18T10:00:00Z",
  "healthCheckStatus": "MONITORING"
}
```

#### GET /api/v1/mimir/capks/{id}/rollout/status
Status do rollout em tempo real

**Response (200 OK):**
```json
{
  "capkId": 2,
  "lifecycleStage": "VALIDATING",
  "stagedRolloutPercent": 10,
  "terminalsTargeted": 1000,
  "terminalsSuccessful": 998,
  "terminalsErrored": 2,
  "currentErrorRate": "0.002%",
  "thresholdErrorRate": "0.1%",
  "healthStatus": "HEALTHY",
  "nextAutoAdvanceAt": "2026-02-18T10:00:00Z",
  "auditTrail": [
    {
      "timestamp": "2026-02-17T10:00:00Z",
      "stage": "CANARY",
      "action": "STARTED",
      "percent": 1,
      "initiatedBy": "automation"
    },
    {
      "timestamp": "2026-02-18T10:00:00Z",
      "stage": "VALIDATING",
      "action": "ADVANCED",
      "percent": 10,
      "initiatedBy": "automation"
    }
  ]
}
```

#### POST /api/v1/mimir/capks/{id}/rollout/rollback
Forçar rollback (admin only)

**Request:**
```json
{
  "reason": "Error rate exceeded threshold",
  "approvedBy": "admin@bifrost.io"
}
```

**Response (200 OK):**
```json
{
  "capkId": 2,
  "lifecycleStage": "ROLLING_BACK",
  "rollbackStartTime": "2026-02-18T12:30:00Z",
  "estimatedRollbackTime": 120  // seconds
}
```

### 4. Health Check Logic

**File: `mimir-core/src/main/java/com/bifrost/mimir/capk/CapkHealthChecker.java`**

```java
@ApplicationScoped
public class CapkHealthChecker {

    @Inject OpenTelemetryMetrics metrics;
    @Inject CapkRepository capkRepository;

    private static final double ERROR_RATE_THRESHOLD = 0.001;  // 0.1%
    private static final Duration MONITORING_WINDOW = Duration.ofHours(24);

    /**
     * Check health of current rollout stage.
     * Query metrics from last 24h:
     * - Transaction error rate
     * - Authorization failures with this CAPK
     * - Terminal rejection rate
     */
    public CapkHealthStatus checkHealth(Long capkId) {
        var capk = capkRepository.findById(capkId);
        var queryStart = OffsetDateTime.now().minus(MONITORING_WINDOW);

        // Query Prometheus/OpenTelemetry
        var transactions = metrics.queryTransactionsByCapk(capkId, queryStart);
        var errors = transactions.stream()
            .filter(t -> !t.responseCode().equals("00"))
            .count();

        double errorRate = (double) errors / transactions.size();

        var status = new CapkHealthStatus(
            errorRate < ERROR_RATE_THRESHOLD ? "HEALTHY" : "UNHEALTHY",
            errorRate,
            ERROR_RATE_THRESHOLD,
            transactions.size()
        );

        if (status.isUnhealthy()) {
            logger.error("CAPK {} health check FAILED: error_rate={}", capkId, errorRate);
            // Trigger automatic rollback
            initiateAutoRollback(capkId, "Health check failed");
        }

        return status;
    }

    private void initiateAutoRollback(Long capkId, String reason) {
        // Publish event: CapkRollbackTriggered
        // mimir-core listens and automatically rolls back
    }
}
```

### 5. Database Schema Extensions

```sql
CREATE TABLE simulator.capk_rollout_audit (
    id BIGSERIAL PRIMARY KEY,

    capk_id BIGINT NOT NULL REFERENCES capk_certificates(id),

    -- Stage transitions
    from_stage VARCHAR(50),
    to_stage VARCHAR(50) NOT NULL,
    rollout_percent_from INTEGER,
    rollout_percent_to INTEGER NOT NULL,

    -- Trigger
    triggered_by VARCHAR(100) NOT NULL,  -- "automation" or user email
    trigger_reason TEXT NOT NULL,

    -- Health metrics at transition time
    error_rate_percent DECIMAL(5,2),
    terminal_count INTEGER,
    terminal_success_count INTEGER,
    terminal_error_count INTEGER,

    -- Timeline
    started_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMP WITH TIME ZONE,
    expected_completion TIMESTAMP WITH TIME ZONE,

    status VARCHAR(30) NOT NULL DEFAULT 'IN_PROGRESS',  -- IN_PROGRESS, COMPLETED, ROLLED_BACK

    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_capk_rollout_by_capk ON simulator.capk_rollout_audit (capk_id);
CREATE INDEX idx_capk_rollout_by_status ON simulator.capk_rollout_audit (status);
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: CAPK Staged Rollout (RULE-MIM-02)

  Scenario: Canary deployment 1% → Success
    Given new CAPK uploaded e stored em HSM
    When admin inicia rollout com canary=1%
    Then 1% de 100k terminais = 1000 terminais receive new CAPK
    And system monitora por 24h
    And após 24h sem erro > 0.1%, auto-advance para 10%

  Scenario: Canary deployment 1% → Failure, Rollback
    Given canary deployment active com 1%
    When error_rate = 0.15% (> threshold 0.1%)
    Then sistema detecta threshold breach
    And auto-inicia ROLLBACK
    And rollback completa em < 2 min
    E capk volta para IMPORTED state
    And alert enviado para ops

  Scenario: Health check queries Prometheus
    Given CAPK em stage VALIDATING (10%)
    When health checker roda
    Then queries `authorization_requests_by_capk` métrica
    And calcula error_rate = (failed / total)
    And compara contra threshold 0.1%

  Scenario: Audit trail registra cada transição
    Given CAPK progression: CANARY → VALIDATING → SCALING_10 → GA
    Then capk_rollout_audit contém 4 registros
    E cada registro tem:
      | from_stage | to_stage | timestamp | error_rate | terminal_count |

  Scenario: Manual rollback por SRE
    Given CAPK em stage SCALING_50
    When SRE executa POST /api/v1/mimir/capks/{id}/rollout/rollback
    Then lifecycle_stage muda para ROLLING_BACK
    E rollout_percent volta para 0
    E MandateAudit criado com motivo

  Scenario: CAPK expiry validation
    Given CAPK com expiry_date = "2026-02-17"
    When today is "2026-02-16"
    Then CAPK pode ser deployed (válido)

    When today muda para "2026-02-18"
    Then CAPK é automaticamente deprecated
    E sistema logging com WARNING
```

---

## Sub-tarefas

- [ ] **TASK-001:** Integração com Svalinn gRPC (ImportCapk)
- [ ] **TASK-002:** Implementar CapkHealthChecker (Prometheus queries)
- [ ] **TASK-003:** State machine (IMPORTED → CANARY → ... → GA)
- [ ] **TASK-004:** Scheduled health checks (job que roda a cada 1h)
- [ ] **TASK-005:** Auto-advance logic (se OK, advance ao próximo stage)
- [ ] **TASK-006:** Auto-rollback logic (se erro > 0.1%, rollback)
- [ ] **TASK-007:** REST endpoints (POST import, POST start, GET status, POST rollback)
- [ ] **TASK-008:** Flyway migration (capk_rollout_audit table)
- [ ] **TASK-009:** OpenTelemetry metrics (rollout_percent, error_rate)
- [ ] **TASK-010:** Testes (mock Svalinn, mock Prometheus)
- [ ] **TASK-011:** Integration tests (staged rollout scenario)

---

## Métricas & Alerts

| Métrica | Tipo | Alerta |
|---------|------|--------|
| `mimir.capk.rollout.percent` | Gauge | N/A |
| `mimir.capk.health.error_rate` | Gauge | > 0.1% → trigger rollback |
| `mimir.capk.rollout.duration` | Histogram | stage duration tracking |
| `mimir.capk.rollout.rollbacks` | Counter | Auto-rollback incidents |

---

## Referências

- [STORY-001 (EMV Tables)](./STORY-001.md)
- [STORY-003 (Parameter Load)](./STORY-003.md)
- [MIM-000 Epic](./MIM-000.md)
- Svalinn PKI Service: [Svalinn ARCHITECTURE](../../../svalinn/docs/ARCHITECTURE.md)
