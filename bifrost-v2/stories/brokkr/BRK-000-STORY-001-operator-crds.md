# BRK-000 / STORY-001: Operator CRDs (Cell, CellSet)

**Epic:** BRK-000 — Fundação Brokkr
**Story Type:** Technical Foundation / API Design
**Status:** Draft
**Autor:** Platform Engineering
**Estimativa:** 21 story points
**Prioridade:** P0 (Blocker para STORY-002, STORY-003)

---

## 1. Objetivo

Definir e implementar os Custom Resource Definitions (CRDs) para `Cell` e `CellSet`, que são os blocos de construção da orquestração do Brokkr. Implementar o reconciliador inicial que responde a mudanças nestes recursos, incluindo a lógica de finalizer com 5-minuto timeout para graceful shutdown.

---

## 2. Contexto Técnico

### O que é Cell?

Uma **Cell** é a unidade lógica de isolamento e escala no Bifrost. Cada Cell contém:

- Um Huginn (orquestrador de transações) — Deployment Go + Java
- Um Yggdrasil Sidecar (proxy de dados)
- Um usuário de banco de dados dedicado (YugabyteDB)
- Uma sub-rede isolada (Kubernetes Namespace)
- Limites de quota (CPU, memória, conexões)

```
Cell {
  id: "cell-001"
  state: "healthy" | "degraded" | "provisioning" | "terminating"
  capacity: { tpsMax: 10000, concurrentSockets: 1000 }
  version: "3.0.0"
  image: "gcr.io/bifrost/huginn:3.0.0-sha256-abc123" (signed)
}
```

### O que é CellSet?

Uma **CellSet** é uma coleção lógica de Cells com políticas de escala associadas. Define thresholds e limites de um grupo de Cells.

```
CellSet {
  name: "prod-us-east"
  replicas: 2  # número desejado de Cells
  template: { Spec de Cell }
  autoscaler: {
    tpsThreshold: 8000
    cpuThreshold: 80%
    cooldownSeconds: 300
    maxCells: 50  # Stamp Cap
  }
}
```

---

## 3. Requisitos Funcionais

| ID | Requisito | Detalhamento |
|----|-----------|-------------|
| **FR-001** | CRD `Cell` deve ser criável via `kubectl apply` | Validação de schema, defaults, mutagenic webhooks |
| **FR-002** | CRD `CellSet` deve suportar escala declarativa | `.spec.replicas` dispara criação/deleção de Cells |
| **FR-003** | Reconciliador deve responder em < 30s a mudanças | Leader election if HA, idempotência garantida |
| **FR-004** | Finalizer com 5-min timeout para drain gracioso | Fecha conexões TCP existentes antes de deletar |
| **FR-005** | Status subresource reflete estado atual | `.status.phase`, `.status.conditions`, `.status.observedGeneration` |
| **FR-006** | Webhooks de validação (ValidatingWebhook) | Previne CRDs mal-formadas antes de persistência |

---

## 4. Data Contracts

### Cell CRD — Spec

```yaml
apiVersion: bifrost.io/v1beta1
kind: Cell
metadata:
  name: cell-001
  namespace: bifrost-infrastructure
  labels:
    app.kubernetes.io/name: bifrost
    app.kubernetes.io/component: cell
    cell-id: "001"
spec:
  # Versão de template que esta Cell utiliza
  templateVersion: "3.0.0"

  # Imagem Huginn a usar (DEVE estar assinada via Sigstore)
  image: "gcr.io/bifrost/huginn:3.0.0-sha256-abc123@sha256:..."
  imagePullPolicy: "IfNotPresent"

  # Capacidade desejada
  capacity:
    tpsMax: 10000          # Transações por segundo máximo
    concurrentSockets: 1000  # Conexões TCP simultâneas
    cpuRequest: "500m"
    cpuLimit: "2000m"
    memoryRequest: "512Mi"
    memoryLimit: "1Gi"

  # Configuração de banco de dados
  database:
    # User no YugabyteDB que será criado por The Forge
    username: "cell_001_user"
    # Database (schema) específico desta Cell
    database: "cell_001_db"
    # Replicas YugabyteDB (defaul: 3)
    replicationFactor: 3

  # Configuração de Yggdrasil Sidecar
  sidecar:
    image: "gcr.io/bifrost/yggdrasil:3.0.0-sha256-xyz789@sha256:..."
    cacheSize: "512Mi"
    logLevel: "INFO"

  # Timeouts
  shutdownTimeoutSeconds: 300  # Graceful shutdown timeout (RULE-BRK-01)

  # Paused cells não processam tráfego (para debugging)
  paused: false

  # Rótulos customizados (user-supplied)
  customLabels:
    team: "payment-platform"
    cost-center: "eng-ops"
```

### Cell CRD — Status

```yaml
status:
  # Estado atual da Cell
  # Values: Provisioning, Ready, Healthy, Degraded, Terminating, Failed
  phase: "Ready"

  # Conditions (array de situações)
  conditions:
  - type: "NamespaceReady"
    status: "True"
    observedGeneration: 2
    lastTransitionTime: "2026-02-17T10:30:00Z"
    reason: "NamespaceCreated"
    message: "Namespace cell-001 created successfully"

  - type: "DatabaseReady"
    status: "True"
    observedGeneration: 2
    lastTransitionTime: "2026-02-17T10:31:00Z"
    reason: "UserCreated"
    message: "Database user cell_001_user created and grants applied"

  - type: "DeploymentReady"
    status: "True"
    observedGeneration: 2
    lastTransitionTime: "2026-02-17T10:32:00Z"
    reason: "PodsReady"
    message: "All pods are running and ready"

  # Observações operacionais
  observedGeneration: 2  # Qual generation de Spec foi reconciliada

  # Endpoints descobertos
  endpoints:
  - address: "10.1.0.5"
    port: 8080
    ready: true

  # Contadores internos
  transactionsProcessed: 1234567
  lastHeartbeat: "2026-02-17T10:35:42Z"

  # Se em estado Terminating, registra o progress
  terminationProgress:
    activeConnections: 12  # Ainda há 12 conexões TCP ativas
    deadline: "2026-02-17T10:39:00Z"  # Quando timeout expira
```

### CellSet CRD — Spec

```yaml
apiVersion: bifrost.io/v1beta1
kind: CellSet
metadata:
  name: prod-us-east
  namespace: bifrost-infrastructure
spec:
  # Número desejado de Cells
  replicas: 2

  # Template para cada Cell criada por este CellSet
  cellTemplate:
    metadata:
      labels:
        cell-set: "prod-us-east"
    spec:
      templateVersion: "3.0.0"
      image: "gcr.io/bifrost/huginn:3.0.0-sha256-abc123@sha256:..."
      capacity:
        tpsMax: 10000
        concurrentSockets: 1000
      # ... resto do spec

  # Políticas de escala automática
  autoscaler:
    enabled: true

    # Métricas para trigger de Mitose
    metrics:
      - type: "TPS"
        threshold: 8000  # Se TPS > 8000, dispara mitose
        evaluationWindow: "60s"  # Janela de avaliação

    - type: "CPU"
        threshold: 80  # Se CPU > 80%, dispara mitose
        evaluationWindow: "120s"

    # Limites de scaling
    minCells: 1      # Mínimo
    maxCells: 50     # Stamp Cap — NUNCA escala além disso

    # Cool-down para evitar oscilações
    scaleUpCooldownSeconds: 300      # Espera 5 min antes de nova scale-up
    scaleDownCooldownSeconds: 900    # Espera 15 min antes de scale-down
```

### CellSet CRD — Status

```yaml
status:
  # Replicas atuais vs. desejadas
  replicas: 2
  availableReplicas: 2
  readyReplicas: 2

  # Autoscaling internal state
  autoscaler:
    lastScaleUpTime: "2026-02-17T09:00:00Z"
    lastScaleDownTime: null
    currentTPS: 7500
    currentCPUUsage: 75

    # Recomendação do autoscaler (informativo)
    recommendedReplicas: 3  # Baseado em métricas atuais

  # Cells gerenciadas por este CellSet
  managedCells:
  - name: "prod-us-east-0"
    phase: "Ready"
    tpsObserved: 3800
  - name: "prod-us-east-1"
    phase: "Ready"
    tpsObserved: 3700

  observedGeneration: 1
  lastUpdateTime: "2026-02-17T10:35:42Z"
```

---

## 5. Diagrama de Sequência — Reconciliação de Cell

```mermaid
sequenceDiagram
    participant User as User (kubectl apply)
    participant API as Kubernetes API
    participant Watch as Watch/Informer
    participant Reconciler as Brokkr Reconciler
    participant YDB as YugabyteDB
    participant K8s as Kubernetes Resources

    User->>API: Apply Cell resource
    API->>Watch: Cell created event
    Watch->>Reconciler: EnqueueKey("cell-001")

    Note over Reconciler: Reconciliation Loop
    Reconciler->>API: Get("cell-001")
    API-->>Reconciler: Cell object

    alt Cell.DeletionTimestamp == nil (Create/Update case)
        Reconciler->>Reconciler: Check if finalizer present
        Note over Reconciler: finalizer = "brokkr.bifrost.io/cell-cleanup"

        alt Finalizer missing
            Reconciler->>API: Patch(add finalizer)
            API-->>Reconciler: Updated
            Reconciler->>Reconciler: Requeue for next reconcile
        end

        Note over Reconciler: Reconciliation step 1: Ensure Namespace
        Reconciler->>K8s: Create/Update Namespace "cell-001"
        K8s-->>Reconciler: Namespace ready

        Note over Reconciler: Reconciliation step 2: Ensure DB User
        Reconciler->>YDB: CreateUser("cell_001_user")
        YDB-->>Reconciler: User created / already exists

        Note over Reconciler: Reconciliation steps 3-7 omitted for brevity

        Reconciler->>API: Update status.phase = "Ready"
        API-->>Reconciler: Status updated

    else Cell.DeletionTimestamp != nil (Delete case)
        Note over Reconciler: Graceful Shutdown with Finalizer

        alt Finalizer still present
            Reconciler->>Reconciler: Start drainWithTimeout(300s)

            loop Wait for active connections to close
                Reconciler->>K8s: Check active connections
                K8s-->>Reconciler: activeConnections = N
                alt N > 0 AND timeout not expired
                    Reconciler->>Reconciler: sleep(5s), check again
                else N == 0 OR timeout expired
                    break Exit loop
                end
            end

            Reconciler->>K8s: Gracefully terminate Deployment
            K8s-->>Reconciler: Pods terminating

            Reconciler->>API: Patch(remove finalizer)
            API-->>Reconciler: Finalizer removed

        end

        Note over API: Now Kubernetes can delete Cell resource
        API->>API: Delete Cell object
    end
```

---

## 6. State Machine — Cell Lifecycle

```mermaid
stateDiagram-v2
    [*] --> Provisioning: kubectl apply Cell

    Provisioning --> Ready: All provisioning steps succeed
    Provisioning --> Failed: Any provisioning step fails

    Ready --> Healthy: Pods healthy + endpoints responding
    Healthy --> Degraded: Health checks failing
    Degraded --> Healthy: Health checks recover

    Degraded --> Terminating: kubectl delete Cell
    Healthy --> Terminating: kubectl delete Cell
    Ready --> Terminating: kubectl delete Cell
    Provisioning --> Terminating: kubectl delete Cell (before ready)
    Failed --> Terminating: kubectl delete Cell

    Terminating --> TerminatingGracePeriod: Finalizer starts 5-min timeout
    TerminatingGracePeriod --> [*]: Finalizer removed, K8s deletes resource

    note right of Terminating
        If timeout (5 min) expires:
        Force-kill remaining connections
        Remove finalizer immediately
    end note
```

---

## 7. Validação (ValidatingWebhook)

Implementar ValidatingWebhook que rejeita CRDs mal-formadas antes de persistência:

### Cell Validations

- ✅ `spec.templateVersion` DEVE estar em lista de versões suportadas
- ✅ `spec.image` DEVE conter `@sha256:...` (image digest obrigatório)
- ✅ `spec.capacity.tpsMax` DEVE estar entre 100 e 100.000
- ✅ `spec.capacity.concurrentSockets` DEVE estar entre 10 e 100.000
- ✅ `spec.database.replicationFactor` DEVE estar entre 1 e 9
- ✅ `spec.shutdownTimeoutSeconds` DEVE estar entre 30 e 600 (5-10 minutos)

### CellSet Validations

- ✅ `spec.replicas` DEVE estar entre `minCells` e `maxCells`
- ✅ `spec.autoscaler.maxCells` DEVE estar entre 1 e Stamp Cap (configurável, default 50)
- ✅ `spec.autoscaler.minCells` DEVE ser <= `spec.autoscaler.maxCells`
- ✅ `spec.autoscaler.scaleUpCooldownSeconds` >= 60
- ✅ `spec.autoscaler.scaleDownCooldownSeconds` >= 300

---

## 8. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Cell CRD Creation and Reconciliation
  As a Platform Engineer
  I want to define Cells declaratively via CRD
  So that Brokkr automatically provisions infrastructure

Scenario: Create a valid Cell
  Given a Kubernetes cluster with Brokkr operator
  And a valid Cell manifest
  When I apply the manifest with kubectl
  Then the Cell resource is persisted in etcd
  And Brokkr reconciler processes it
  And status.phase becomes "Provisioning"

Scenario: Cell reaches Ready state after provisioning
  Given a Cell in "Provisioning" state
  When all provisioning steps succeed (Namespace, DB User, Deployment)
  Then status.phase becomes "Ready"
  And status.conditions shows NamespaceReady=True, DatabaseReady=True, DeploymentReady=True

Scenario: Finalizer prevents immediate deletion
  Given a Cell in "Ready" state
  When I delete the Cell (kubectl delete)
  Then the Cell resource is marked for deletion (DeletionTimestamp set)
  And the finalizer "brokkr.bifrost.io/cell-cleanup" is present
  And Kubernetes does NOT delete the resource immediately

Scenario: Graceful shutdown with finalizer timeout
  Given a Cell marked for deletion with active connections
  When the Brokkr reconciler detects terminating state
  Then it starts a 5-minute timeout
  And waits for active connections to close gracefully
  And if timeout expires, force-kills remaining connections
  And then removes the finalizer
  And Kubernetes deletes the resource

Scenario: Validation webhook rejects invalid image digest
  Given a Cell manifest with image = "gcr.io/bifrost/huginn:3.0.0" (no digest)
  When I apply the manifest
  Then ValidatingWebhook rejects it with error "image must contain @sha256:..."
  And the resource is NOT persisted

Feature: CellSet Reconciliation and Auto-scaling
  As a Platform Engineer
  I want CellSets to maintain desired replica count
  So that Cells are automatically created/deleted

Scenario: CellSet creates Cells to match replicas
  Given a CellSet with spec.replicas=2
  When the CellSet is applied
  Then Brokkr creates 2 Cell resources (prod-us-east-0, prod-us-east-1)
  And each Cell is reconciled independently

Scenario: CellSet reduces replicas
  Given a CellSet with 3 existing Cells and spec.replicas=2
  When I update spec.replicas to 2
  Then one Cell is marked for deletion
  And the other 2 remain healthy

Scenario: Autoscaler respects Stamp Cap
  Given a CellSet with spec.autoscaler.maxCells=50
  And current replicas=50
  And TPS metric exceeds threshold
  When the autoscaler evaluates scaling decision
  Then it does NOT create additional Cells
  And status.autoscaler.recommendedReplicas stays at 50
```

---

## 9. Arquitetura de Go Code

### Estrutura de Diretórios

```
brokkr/
├── config/crd/
│   ├── bases/
│   │   ├── bifrost.io_cells.yaml       # CRD Cell
│   │   └── bifrost.io_cellsets.yaml    # CRD CellSet
│   └── samples/
│       ├── cell-example.yaml
│       └── cellset-example.yaml
├── api/v1beta1/
│   ├── cell_types.go                   # Go types para Cell CRD
│   ├── cellset_types.go                # Go types para CellSet CRD
│   ├── cell_webhook.go                 # ValidatingWebhook + MutatingWebhook
│   └── cellset_webhook.go
├── controllers/
│   ├── cell_controller.go              # Reconciler para Cell
│   ├── cellset_controller.go           # Reconciler para CellSet
│   └── common/
│       ├── finalizer.go                # Lógica de finalizer com timeout
│       └── conditions.go               # Helpers para status conditions
└── main.go                              # Entry point + setup
```

### Exemplos de Código (Pseudocódigo Go)

```go
// cell_controller.go — Reconciliation loop
func (r *CellReconciler) Reconcile(ctx context.Context, req ctrl.Request) (ctrl.Result, error) {
    var cell bifrostv1beta1.Cell
    if err := r.Get(ctx, req.NamespacedName, &cell); err != nil {
        return ctrl.Result{}, client.IgnoreNotFound(err)
    }

    // Check if being deleted (RULE-BRK-01)
    if !cell.DeletionTimestamp.IsZero() {
        return r.handleDeletion(ctx, &cell)  // Graceful shutdown + finalizer
    }

    // Ensure finalizer is present
    if !controllerutil.ContainsFinalizer(&cell, FinalizerName) {
        controllerutil.AddFinalizer(&cell, FinalizerName)
        if err := r.Update(ctx, &cell); err != nil {
            return ctrl.Result{}, err
        }
        return ctrl.Result{Requeue: true}, nil
    }

    // Reconciliation steps (RULE-BRK-02: Atomic provisioning)
    if err := r.ensureNamespace(ctx, &cell); err != nil {
        setCondition(&cell, "NamespaceReady", metav1.ConditionFalse, err.Error())
        return r.Status().Update(ctx, &cell), err
    }
    setCondition(&cell, "NamespaceReady", metav1.ConditionTrue, "Namespace ready")

    if err := r.ensureDatabaseUser(ctx, &cell); err != nil {
        setCondition(&cell, "DatabaseReady", metav1.ConditionFalse, err.Error())
        return r.Status().Update(ctx, &cell), err
    }
    setCondition(&cell, "DatabaseReady", metav1.ConditionTrue, "DB user ready")

    if err := r.ensureDeployment(ctx, &cell); err != nil {
        setCondition(&cell, "DeploymentReady", metav1.ConditionFalse, err.Error())
        return r.Status().Update(ctx, &cell), err
    }
    setCondition(&cell, "DeploymentReady", metav1.ConditionTrue, "Deployment ready")

    cell.Status.Phase = "Ready"
    return ctrl.Result{}, r.Status().Update(ctx, &cell)
}

// Graceful shutdown with finalizer timeout (RULE-BRK-01)
func (r *CellReconciler) handleDeletion(ctx context.Context, cell *bifrostv1beta1.Cell) (ctrl.Result, error) {
    if !controllerutil.ContainsFinalizer(cell, FinalizerName) {
        return ctrl.Result{}, nil  // Already cleaned up
    }

    cell.Status.Phase = "Terminating"
    r.Status().Update(ctx, cell)

    deadline := time.Now().Add(time.Duration(cell.Spec.ShutdownTimeoutSeconds) * time.Second)

    // Wait for active connections to close gracefully
    for {
        activeConnections := r.getActiveConnections(ctx, cell)
        if activeConnections == 0 {
            break  // All closed, proceed with deletion
        }

        if time.Now().After(deadline) {
            log.Info("Shutdown timeout expired, force-killing connections", "cell", cell.Name)
            r.forceKillConnections(ctx, cell)
            break
        }

        time.Sleep(5 * time.Second)
    }

    // Remove finalizer to allow K8s to delete
    controllerutil.RemoveFinalizer(cell, FinalizerName)
    return ctrl.Result{}, r.Update(ctx, cell)
}
```

---

## 10. Checklist de Implementação

- [ ] YAML manifests para Cell e CellSet CRDs gerados
- [ ] Go types (cell_types.go, cellset_types.go) implementados
- [ ] Reconciler principal (cell_controller.go) funcional
- [ ] Reconciler secundário (cellset_controller.go) funcional
- [ ] ValidatingWebhook implementado e testado
- [ ] Finalizer com 5-minuto timeout testado
- [ ] Unit tests para reconciliadores
- [ ] Integration tests com Kubernetes (envtest)
- [ ] Example manifests fornecidos (samples/)
- [ ] Documentation (API docs, examples) completa

---

## 11. Dependências

- **Go 1.22+**
- **Kubernetes Operator SDK 1.31+**
- **kubebuilder** (para scaffolding inicial)
- **controller-gen** (para gerar CRDs from Go types)

---

## 12. Próximas Stories

→ **STORY-002:** The Forge implementa atomicity de provisioning
→ **STORY-003:** Cell Splitting (Mitose)

---

**Autores:** Platform Engineering Team
**Última Atualização:** 2026-02-17
