# SIN-000 / STORY-002 through STORY-006: Sindri Infrastructure Stories

---

# STORY-002: API (Job Queue + Two-Person Rule)

**Epic:** SIN-000 — Fundação Sindri
**Status:** Draft
**Priority:** P1
**Blocked By:** STORY-001

## Objetivo

Implementar **sindri-api**, REST API para gestão de ProvisioningJobs com:
- **Redis Job Queue** para enfileirar infraestrutura
- **Two-Person Rule** (RULE-SIN-02): mudanças críticas requerem 2 aprovações
- **Job Approval Flow:** pending → approved_by_person_1 → approved_by_person_2 → queued
- **Emergency Controls:** halt, resume, status

## API Endpoints

### POST /api/v1/sindri/provisioning-jobs
Submeter novo job (pessoa A)

```json
{
  "jobType": "CREATE_STAMP",
  "region": "us-east-1",
  "cloudProvider": "AWS",
  "tshirtSize": "L",
  "reason": "Regional expansion - Q1 2026"
}
```

**Response (201):**
```json
{
  "jobId": "uuid-123",
  "status": "PENDING_APPROVAL_1",
  "approvals": []
}
```

### POST /api/v1/sindri/provisioning-jobs/{jobId}/approve
Aprovar job (pessoa B, validar 2ª aprovação)

```json
{
  "approverEmail": "person-b@bifrost.io",
  "reason": "Reviewed Terraform plan, infrastructure cost acceptable"
}
```

### Queue Implementation

**Technology:** Redis + Resque pattern

```python
# Python-compatible task queue
class ProvisioningJobQueue:
    def enqueue(self, job_id, stamp_config):
        """Push to Redis queue after 2nd approval"""
        redis.rpush("queue:provisioning", json.dumps({
            "job_id": job_id,
            "stamp_config": stamp_config,
            "enqueued_at": now()
        }))

    def dequeue(self):
        """Controller pops from queue"""
        return redis.lpop("queue:provisioning")
```

## Sub-tarefas

- [ ] Implementar REST endpoints (Quarkus)
- [ ] Redis job queue integration
- [ ] Two-Person approval logic (RULE-SIN-02)
- [ ] Database audit (approval trail)
- [ ] OpenAPI documentation

---

# STORY-003: Emergency Halt

**Epic:** SIN-000 — Fundação Sindri
**Status:** Draft
**Priority:** P0 (Critical)
**Blocked By:** STORY-001

## Objetivo

Implementar **emergency halt procedure** que pausa toda infraestrutura em < 5 minutos com:
- **Graceful draining:** Remove Cells, pausa workloads
- **Resource suspension:** Scale down nodes, stop YugabyteDB
- **Zero cost:** All infrastructure halted
- **Recovery:** Resume all resources when halt lifted

## Estados

```
RUNNING → DRAINING (remove new workloads, graceful shutdown)
       → HALTED (all paused, 0 costs)
       → RESUMING (bootstrap Stamps, drain routes to remaining)
       → RUNNING
```

## API Endpoint

### POST /api/v1/sindri/stamps/{stampId}/emergency-halt
Trigger emergency halt (30 seconds to approve)

```json
{
  "reason": "Security incident - immediate halt required",
  "requestedBy": "ops@bifrost.io"
}
```

## Implementation

```go
func (h *HaltHandler) ExecuteEmergencyHalt(ctx context.Context, stampID string) error {
    // 1. DRAINING (0-2 min): Remove new Cells, graceful shutdown
    h.setStampPhase(stampID, "DRAINING")
    h.removeNewCells(ctx, stampID)  // Pause scheduler
    h.drainExistingCells(ctx, stampID)  // Wait for graceful termination

    // 2. HALTED (2-5 min): Scale down infrastructure
    h.setStampPhase(stampID, "HALTED")
    h.scaleDownNodes(ctx, stampID, 0)  // All nodes down
    h.pauseYugabyteDB(ctx, stampID)  // Pause DB cluster

    // Metrics: cost goes to 0
    h.auditDB.Log("EMERGENCY_HALT_EXECUTED", stampID)

    return nil
}
```

## Sub-tarefas

- [ ] State machine transitions (RUNNING → DRAINING → HALTED)
- [ ] Graceful Cell draining (PreStop hooks)
- [ ] Node scale-down orchestration
- [ ] YugabyteDB pause/resume
- [ ] Recovery procedure
- [ ] E2E test (full halt + resume)

---

# STORY-004: Cost/FinOps Integration

**Epic:** SIN-000 — Fundação Sindri
**Status:** Draft
**Priority:** P2
**Blocked By:** STORY-001, STORY-002

## Objetivo

Implementar **T-shirt cost model** e **cost alerts** via:
- **T-shirt Pricing:** S=$2000/mo, M=$5000/mo, L=$10000/mo, XL=$20000/mo
- **Cost Tracking:** Real-time AWS/Azure/GCP bill aggregation
- **Alerts:** Slack notification if > budget
- **Cost Attribution:** Per Stamp, per region, per cost center

## Data Model

```sql
CREATE TABLE stamps_cost_tracking (
    stamp_id VARCHAR(100),
    tshirt_size VARCHAR(10),
    budget_monthly DECIMAL(10, 2),
    actual_cost DECIMAL(10, 2),
    alert_threshold DECIMAL(5, 2) DEFAULT 1.1,  -- 110%
    alerted_at TIMESTAMP,
    ...
);
```

## API Endpoint

### GET /api/v1/sindri/stamps/{stampId}/cost-analysis

```json
{
  "stampId": "us-east-1-stamp-001",
  "tshirtSize": "M",
  "budgetMonthly": 5000,
  "actualCost": 5350,
  "utilization": "107%",
  "alertTriggered": true,
  "recommendation": "Scale down or use emergency halt"
}
```

## Sub-tarefas

- [ ] Cloud provider billing integration (AWS CostExplorer, Azure Cost Management)
- [ ] Daily cost aggregation job
- [ ] Alert logic (> 110% threshold)
- [ ] Slack integration
- [ ] Cost attribution (stamp, region, cost-center)
- [ ] FinOps dashboard (Grafana)

---

# STORY-005: Multi-Cloud Provisioning

**Epic:** SIN-000 — Fundação Sindri
**Status:** Draft
**Priority:** P1
**Blocked By:** STORY-001, STORY-002

## Objetivo

Implementar **abstração multi-cloud** (AWS/Azure/GCP) via Crossplane com **zero vendor lock-in** (RULE-SIN-01):

## Architecture

```
InfrastructureStamp CRD
    ↓
Crossplane Composition (abstracts provider)
    ├→ AWS Provider (ComputeInstance EC2, Network VPC, etc)
    ├→ Azure Provider (VirtualMachine, VNet)
    └→ GCP Provider (ComputeInstance, VPC)
    ↓
Terraform (IaC management)
```

## Crossplane XRD: CompositeStamp

```yaml
apiVersion: apiextensions.crossplane.io/v1
kind: CompositeResourceDefinition
metadata:
  name: compositestamp.composite.bifrost.io
spec:
  group: composite.bifrost.io
  names:
    kind: CompositeStamp
  claimNames:
    kind: InfrastructureStamp
  versions:
  - name: v1alpha1
    served: true
    referenceable: true
    schema:
      openAPIV3Schema:
        properties:
          spec:
            type: object
            properties:
              cloudProvider:
                type: string
                enum: [AWS, AZURE, GCP]
              region:
                type: string
```

## Provider-Specific Compositions

- `compositions/aws-stamp-composition.yaml`: EKS + VPC + RDS proxy
- `compositions/azure-stamp-composition.yaml`: AKS + VNet + CosmosDB proxy
- `compositions/gcp-stamp-composition.yaml`: GKE + VPC + CloudSQL proxy

**Key Constraint:** All databases → YugabyteDB (managed externally), NOT cloud-managed services

## Sub-tarefas

- [ ] Define CompositeStamp XRD
- [ ] Implement AWS composition (EKS, VPC, subnets, security groups)
- [ ] Implement Azure composition (AKS, VNet, NSG)
- [ ] Implement GCP composition (GKE, VPC, firewall)
- [ ] Terraform backend provisioning (S3, Azure Storage, GCS)
- [ ] Integration tests (provision on each cloud)

---

# STORY-006: Observability & SLIs/SLOs

**Epic:** SIN-000 — Fundação Sindri
**Status:** Draft
**Priority:** P2
**Blocked By:** All above

## Objetivo

Implementar **observabilidade completa** de provisionamento com:
- **OpenTelemetry Metrics:** provisioning time, failure rate, cost
- **SLIs/SLOs:** P99 < 30min, success > 99%, audit 100%
- **Dashboards:** Grafana (provisioning status, cost tracking)
- **Alerts:** Prometheus (failures, timeouts, cost overruns)

## Métricas Obrigatórias

```
sindri.stamp.provisioning.duration (Histogram)
  attributes: [cloud_provider, tshirt_size]
  buckets: [1, 5, 10, 15, 20, 25, 30] (minutes)

sindri.stamp.provisioning.success (Counter)
  attributes: [cloud_provider, result]

sindri.stamp.cost.actual (Gauge)
  attributes: [stamp_id, cloud_provider, region]

sindri.job.approval.time (Histogram)
  description: Time from submission to 2nd approval

sindri.emergency.halt.duration (Histogram)
  buckets: [10, 20, 30, 40, 50, 60] (seconds)

sindri.audit.log.entries (Counter)
  attributes: [action]
```

## SLOs

| SLI | SLO | Method |
|-----|-----|--------|
| Provisioning P99 Time | < 30 min | histogram_quantile(0.99, ...) |
| Success Rate | > 99% | success / total |
| Emergency Halt Time | < 5 min | measured directly |
| Audit Coverage | 100% | all_changes_logged |
| Two-Person Rule | 100% | critical_changes_approval_count |

## Dashboards

**Dashboard 1: Provisioning Status**
- Timeline of recent provisions (success/failure)
- Current provisioning jobs (% complete)
- Provider breakdown (AWS/Azure/GCP %)

**Dashboard 2: Cost Tracking**
- Budget vs actual per stamp
- Cost trend (weekly/monthly)
- Cost per tshirt size

**Dashboard 3: Operational Health**
- Provisioning P99 latency
- Emergency halt success rate
- Audit trail completeness

## Sub-tarefas

- [ ] Implement OpenTelemetry metrics instrumentation
- [ ] Prometheus recording rules (SLI derivations)
- [ ] Prometheus alert rules (latency, failures, costs)
- [ ] Grafana dashboard 1 (Provisioning Status)
- [ ] Grafana dashboard 2 (Cost Tracking)
- [ ] Grafana dashboard 3 (Operational Health)
- [ ] Jaeger tracing (provisioning flow spans)
- [ ] SLO reporting (monthly dashboard)

---

## Cross-Story Dependencies

```
STORY-001 (Controller)
  ↓
STORY-002 (API + Job Queue)
  ├→ STORY-003 (Emergency Halt)
  ├→ STORY-004 (FinOps)
  ├→ STORY-005 (Multi-Cloud)
  └→ STORY-006 (Observability)
```

---

## Referências

- [SIN-000 Epic](./SIN-000.md)
- Crossplane Docs: https://docs.crossplane.io/
- Terraform: https://www.terraform.io/
- Redis Queue: https://github.com/resque/resque
- OpenTelemetry: https://opentelemetry.io/
