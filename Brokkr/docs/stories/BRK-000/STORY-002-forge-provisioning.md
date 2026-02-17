# BRK-000 / STORY-002: The Forge (Provisioning Pipeline)

**Epic:** BRK-000 — Fundação Brokkr
**Story Type:** Core Implementation / Atomicity
**Status:** Draft
**Autor:** Platform Engineering
**Estimativa:** 34 story points
**Prioridade:** P0 (Blocker para STORY-003)
**Blocked By:** STORY-001

---

## 1. Objetivo

Implementar **The Forge** (`brokkr-forge`), um pipeline de provisionamento transacional que cria Cells de forma **atomicamente segura**. Se qualquer etapa falhar, TUDO é desfeito (rollback automático). Isso garante que o cluster nunca fica em estado inconsistente.

---

## 2. Contexto

### Por que "The Forge"?

Na mitologia nórdica, Brokkr (o ferreiro) usa sua forja para criar artefatos com precisão absoluta. Analogamente, The Forge é o "motor de produção" que cria Cells idênticas, replicáveis e testadas.

### Operações Transacionais

A Forge DEVE executar estas operações na sequência **exata**:

1. **Namespace Creation** — Cria namespace isolado para a Cell
2. **Database User Creation** — DDL no YugabyteDB (createuser, grants)
3. **PersistentVolumeClaim** — Storage para dados Cell-specific
4. **Kubernetes Secrets** — Credenciais DB, TLS certs, API keys
5. **ConfigMap** — Arquivo de configuração (cell.yaml)
6. **Deployment** — Pod Huginn + sidecar Yggdrasil
7. **Service + Endpoints** — Expõe endpoints internos

**Rollback:** Se etapa N falha, deletar N-1...1 em ordem reversa.

---

## 3. Data Contracts

### Forge Request

```json
{
  "cellName": "cell-001",
  "namespace": "bifrost-infrastructure",
  "templateVersion": "3.0.0",
  "image": "gcr.io/bifrost/huginn:3.0.0@sha256:abc...",
  "capacity": {
    "tpsMax": 10000,
    "concurrentSockets": 1000
  },
  "database": {
    "username": "cell_001_user",
    "database": "cell_001_db",
    "password": "auto-generated-uuid" // ou from Secret
  },
  "sidecar": {
    "image": "gcr.io/bifrost/yggdrasil:3.0.0@sha256:xyz...",
    "cacheSize": "512Mi"
  }
}
```

### Forge Response (Success)

```json
{
  "status": "success",
  "cellName": "cell-001",
  "createdAt": "2026-02-17T10:30:00Z",
  "endpoints": {
    "huginn": "cell-001.bifrost-infrastructure.svc.cluster.local:8080",
    "yggdrasil": "127.0.0.1:50051" // local sidecar
  },
  "artifacts": {
    "namespace": "cell-001",
    "dbUser": "cell_001_user",
    "pvc": "cell-001-data",
    "deployment": "cell-001-huginn"
  }
}
```

### Forge Response (Failure with Rollback)

```json
{
  "status": "failed",
  "cellName": "cell-001",
  "failedStep": 3, // PersistentVolumeClaim creation
  "failureReason": "insufficient storage: requested 10Gi, available 5Gi",
  "rollbackSteps": [2, 1], // Deletou Secret (step 2), Deployment (step 1)
  "createdArtifacts": {  // Artifacts that WERE NOT rolled back (for manual cleanup)
    "namespace": "cell-001"
  },
  "rollbackErrors": []
}
```

---

## 4. State Machine — Forge Lifecycle

```mermaid
stateDiagram-v2
    [*] --> Validating: Request received

    Validating --> Validated: Input validation passed
    Validating --> Failed: Validation failed

    Validated --> CreatingNamespace: Start provisioning

    CreatingNamespace --> NamespaceCreated: Namespace created
    CreatingNamespace --> RollingBack: Error creating Namespace

    NamespaceCreated --> CreatingDBUser: Proceed to DB
    CreatingDBUser --> DBUserCreated: User created + grants applied
    CreatingDBUser --> RollingBackDB: Error creating DB user

    RollingBackDB --> RolledBackNamespace: Namespace deleted
    RolledBackNamespace --> Failed

    DBUserCreated --> CreatingPVC: Proceed to storage
    CreatingPVC --> PVCCreated: PVC created
    CreatingPVC --> RollingBackPVC: Error creating PVC

    RollingBackPVC --> RolledBackDB: DB user revoked
    RolledBackDB --> RolledBackNamespace

    PVCCreated --> CreatingSecrets: Proceed to secrets
    CreatingSecrets --> SecretsCreated: Secrets created
    CreatingSecrets --> RollingBackSecrets: Error creating secrets

    RollingBackSecrets --> RolledBackPVC

    SecretsCreated --> CreatingConfigMap: Proceed to config
    CreatingConfigMap --> ConfigMapCreated: ConfigMap created
    CreatingConfigMap --> RollingBackConfig: Error creating ConfigMap

    RollingBackConfig --> RolledBackSecrets

    ConfigMapCreated --> CreatingDeployment: Proceed to deployment
    CreatingDeployment --> DeploymentCreated: Deployment created
    CreatingDeployment --> RollingBackDeployment: Error creating deployment

    RollingBackDeployment --> RolledBackConfig

    DeploymentCreated --> CreatingService: Proceed to networking
    CreatingService --> ServiceCreated: Service created
    CreatingService --> RollingBackService: Error creating service

    RollingBackService --> RolledBackDeployment

    ServiceCreated --> Success: All steps completed
    RolledBackNamespace --> [*]
    Failed --> [*]
    Success --> [*]
```

---

## 5. Transações SQL (YugabyteDB)

### DDL Transacional

```sql
BEGIN;

-- Step: Create user with strong password
CREATE USER cell_001_user WITH PASSWORD 'generated-uuid-password';

-- Step: Create database
CREATE DATABASE cell_001_db OWNER cell_001_user;

-- Step: Grant privileges
GRANT CONNECT ON DATABASE cell_001_db TO cell_001_user;
GRANT CREATE ON DATABASE cell_001_db TO cell_001_user;

-- Step: Create schema within database (in new session)
-- (Executed in separate transaction due to PostgreSQL limitation)

COMMIT;
```

**Error Handling:**
- Se qualquer DDL falha → ROLLBACK automático
- Vault/Secret armazena credenciais
- Credentials rotation via separate mechanism (future)

---

## 6. Cronograma Detalhado (Pseudocódigo)

```go
// forge/provisioner.go
type Provisioner struct {
    kubeClient kubernetes.Interface
    ygClient   yugabytego.Client  // Custom Go driver for YugabyteDB
    vaultClient vault.Client
    logger     logr.Logger
}

// ProvisionCell executes the Forge pipeline atomically
func (p *Provisioner) ProvisionCell(ctx context.Context, req ForgeRequest) (*ForgeResponse, error) {
    txId := uuid.New().String()
    p.logger.Info("Starting provisioning", "txId", txId, "cell", req.CellName)

    // Transaction log for rollback tracking
    txLog := &TransactionLog{
        ID: txId,
        Steps: []StepResult{},
    }

    // STEP 1: Namespace Creation
    if err := p.createNamespace(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 1, err)  // Rollback all created steps
    }
    txLog.LogStep(1, "Namespace", req.Namespace, "success", "")

    // STEP 2: Database User Creation + Grants
    if err := p.createDatabaseUser(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 2, err)  // Rollback steps 1..2
    }
    txLog.LogStep(2, "DatabaseUser", req.Database.Username, "success", "")

    // STEP 3: PersistentVolumeClaim
    if err := p.createPVC(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 3, err)
    }
    txLog.LogStep(3, "PVC", req.CellName+"-data", "success", "")

    // STEP 4: Kubernetes Secrets
    if err := p.createSecrets(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 4, err)
    }
    txLog.LogStep(4, "Secret", req.CellName+"-secrets", "success", "")

    // STEP 5: ConfigMap
    if err := p.createConfigMap(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 5, err)
    }
    txLog.LogStep(5, "ConfigMap", req.CellName+"-config", "success", "")

    // STEP 6: Deployment
    if err := p.createDeployment(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 6, err)
    }
    txLog.LogStep(6, "Deployment", req.CellName+"-huginn", "success", "")

    // STEP 7: Service + Endpoints
    if err := p.createService(ctx, req, txLog); err != nil {
        return p.rollback(ctx, txLog, 7, err)
    }
    txLog.LogStep(7, "Service", req.CellName+"-service", "success", "")

    p.logger.Info("Provisioning completed successfully", "txId", txId, "cell", req.CellName)
    return &ForgeResponse{
        Status: "success",
        CellName: req.CellName,
        // ...
    }, nil
}

// rollback deletes resources in reverse order
func (p *Provisioner) rollback(ctx context.Context, txLog *TransactionLog, failedStep int, err error) (*ForgeResponse, error) {
    p.logger.Error(err, "Provisioning failed, rolling back", "txId", txLog.ID, "failedStep", failedStep)

    rollbackSteps := make([]int, failedStep-1)
    for i := failedStep - 1; i >= 1; i-- {
        rollbackSteps = append(rollbackSteps, i)
    }

    for _, step := range rollbackSteps {
        switch step {
        case 6:  // Deployment
            p.deleteDeployment(ctx, txLog)
        case 5:  // ConfigMap
            p.deleteConfigMap(ctx, txLog)
        case 4:  // Secret
            p.deleteSecret(ctx, txLog)
        case 3:  // PVC
            p.deletePVC(ctx, txLog)
        case 2:  // Database User
            p.revokeDatabaseUser(ctx, txLog)
        case 1:  // Namespace
            p.deleteNamespace(ctx, txLog)
        }
    }

    return &ForgeResponse{
        Status: "failed",
        FailedStep: failedStep,
        FailureReason: err.Error(),
        RollbackSteps: rollbackSteps,
    }, err
}
```

---

## 7. Validação e Testes

### Validação de Entrada

```gherkin
Scenario: Validate image digest before provisioning
  Given a ForgeRequest with image = "gcr.io/bifrost/huginn:3.0.0" (no @sha256:)
  When Provisioner validates input
  Then it rejects with error "image must contain @sha256:..."

Scenario: Validate storage availability
  Given a ForgeRequest with 10Gi requested PVC
  And cluster has only 5Gi available
  When Provisioner validates input
  Then it rejects with error "insufficient storage"

Scenario: Validate database credentials
  Given a ForgeRequest with username = "invalid-@-chars"
  When Provisioner validates input
  Then it rejects with error "username contains invalid characters"
```

### Testes de Provisioning

```gherkin
Scenario: Successful provisioning end-to-end
  Given a valid ForgeRequest
  When Provisioner.ProvisionCell() is called
  Then all 7 steps execute successfully
  And ForgeResponse.Status = "success"
  And all artifacts are created and ready

Scenario: Failure in step 3 triggers rollback
  Given a ForgeRequest
  And PVC creation will fail (insufficient storage)
  When Provisioner.ProvisionCell() is called
  Then steps 1-2 complete successfully
  Then step 3 (PVC) fails
  Then rollback deletes step 2 (DB user) successfully
  Then rollback deletes step 1 (Namespace) successfully
  And ForgeResponse.Status = "failed", FailedStep = 3, RollbackSteps = [2, 1]

Scenario: Rollback failure does not prevent cleanup attempt
  Given a provisioning failure at step 5 (ConfigMap)
  And step 2 (DB user deletion) fails during rollback
  When Provisioner executes rollback
  Then it continues attempting rollback of steps 1-4
  And logs all rollback errors for manual investigation
  And returns ForgeResponse with status = "failed" + rollbackErrors []
```

---

## 8. Error Handling & Observability

### Error Categories

| Category | Examples | Remediation |
|----------|----------|------------|
| **Validation** | Invalid image, insufficient storage | Reject request, return 400 |
| **Transient** | Network timeout to YugabyteDB | Retry with exponential backoff |
| **Permanent** | Invalid credentials, quota exceeded | Manual intervention, alert ops |
| **Partial Failure** | Step 5 fails mid-rollback | Log errors, create incident, manual cleanup |

### Observability

```yaml
# OpenTelemetry Span: Forge Provisioning
Span: "forge.provision_cell"
Attributes:
  forge.cell_name: "cell-001"
  forge.request_id: "uuid-123"
  forge.step: 1-7
  forge.step_duration_ms: 2500
  forge.status: "success" | "failed" | "rolling_back"

# Metrics
forge.provisioning_duration_seconds (histogram)
  labels: [step, status]

forge.rollback_triggered (counter)
  labels: [failed_step, reason]

# Logs (JSON)
{
  "timestamp": "2026-02-17T10:30:00Z",
  "level": "INFO",
  "message": "Provisioning step completed",
  "forge": {
    "cell_name": "cell-001",
    "request_id": "uuid-123",
    "step": 3,
    "step_name": "PersistentVolumeClaim",
    "duration_ms": 2500,
    "status": "success"
  }
}
```

---

## 9. Checklist de Implementação

- [ ] TransactionLog structure defined
- [ ] Provisioner.ProvisionCell() implemented
- [ ] Step 1: createNamespace() + test
- [ ] Step 2: createDatabaseUser() + test (YugabyteDB DDL)
- [ ] Step 3: createPVC() + test
- [ ] Step 4: createSecrets() + test (Vault integration)
- [ ] Step 5: createConfigMap() + test
- [ ] Step 6: createDeployment() + test
- [ ] Step 7: createService() + test
- [ ] rollback() logic implemented + tested
- [ ] Error handling comprehensive
- [ ] OpenTelemetry integration (spans, metrics, logs)
- [ ] Integration tests with envtest + Testcontainers(YugabyteDB)
- [ ] Load tests (parallel provisioning of 10+ Cells)

---

**Próxima Story:** STORY-003 (Cell Splitting)

