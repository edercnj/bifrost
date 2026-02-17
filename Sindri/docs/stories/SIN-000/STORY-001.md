# SIN-000 / STORY-001: Controller (Go + Crossplane/CAPI + State Machine)

**Epic:** SIN-000 — Fundação Sindri
**Status:** Draft
**Priority:** P0 (Blocker)
**Blocked By:** None
**Author:** Platform Engineering Team

---

## Objetivo

Implementar **sindri-controller**, um Kubernetes Operator em Go 1.22 que:
- Monitora utilização regional via Thanos (métricas globais)
- Detecta saturação de Stamps (> 90% utilização)
- Auto-dispara ProvisioningJob para criar novo Stamp
- Implementa **state machine** (CREATING → RUNNING → SCALING → DRAINING → HALTED → DELETING)
- Usa **Crossplane** + **CAPI** para provisão multi-cloud agnóstica

**RULE-SIN-01:** Zero vendor lock-in — abstrair AWS/Azure/GCP via Crossplane

---

## Contexto

O sindri-controller é o **coração** da orquestração de infraestrutura. Ele:
1. **Monitora** capacidade via Prometheus/Thanos (pull-based)
2. **Detecta** saturação regional
3. **Planeja** novo Stamp via Terraform
4. **Aplica** via Crossplane CRDs (K8s-native)
5. **Bootstraps** novo Stamp com Brokkr
6. **Registra** mudanças em YugabyteDB (auditoria)

---

## Especificação

### 1. CRD: InfrastructureStamp

**File: `config/crd/bases/infrastructure_stamps.yaml`**

```yaml
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: infrastructurestamps.sindri.bifrost.io
spec:
  group: sindri.bifrost.io
  names:
    kind: InfrastructureStamp
    plural: infrastructurestamps
  scope: Cluster
  versions:
  - name: v1alpha1
    served: true
    storage: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            properties:
              region:
                type: string
                description: "Cloud region (us-east-1, westeurope, us-central1)"
              cloudProvider:
                type: string
                enum: [AWS, AZURE, GCP]
              tshirtSize:
                type: string
                enum: [S, M, L, XL]
              desiredNodes:
                type: integer
                minimum: 3
              maxCells:
                type: integer
                description: "Max capacity for this stamp"
          status:
            type: object
            properties:
              phase:
                type: string
                enum: [CREATING, RUNNING, SCALING, DRAINING, HALTED, DELETING, FAILED]
              currentNodes:
                type: integer
              currentCells:
                type: integer
              utilizationPercent:
                type: number
              lastStatusChange:
                type: string
                format: date-time
```

### 2. Controller Logic (Go)

**File: `controller/stamp_controller.go`**

```go
package controller

import (
    "context"
    "fmt"
    "time"

    corev1 "k8s.io/api/core/v1"
    ctrl "sigs.k8s.io/controller-runtime"
    "sigs.k8s.io/controller-runtime/pkg/client"

    sindri "bifrost.io/sindri/api/v1alpha1"
    "bifrost.io/sindri/pkg/prometheus"
    "bifrost.io/sindri/pkg/terraform"
    "bifrost.io/sindri/pkg/database"
)

type StampReconciler struct {
    client.Client
    prometheusClient prometheus.Client
    terraformMgr     terraform.Manager
    auditDB          database.AuditLog
}

// Reconcile implements the reconciliation loop for InfrastructureStamp
func (r *StampReconciler) Reconcile(ctx context.Context, req ctrl.Request) (ctrl.Result, error) {
    var stamp sindri.InfrastructureStamp

    if err := r.Get(ctx, req.NamespacedName, &stamp); err != nil {
        return ctrl.Result{}, client.IgnoreNotFound(err)
    }

    // State machine transitions
    switch stamp.Status.Phase {
    case "CREATING":
        return r.handleCreating(ctx, &stamp)
    case "RUNNING":
        return r.handleRunning(ctx, &stamp)
    case "SCALING":
        return r.handleScaling(ctx, &stamp)
    case "DRAINING":
        return r.handleDraining(ctx, &stamp)
    default:
        return ctrl.Result{RequeueAfter: 1 * time.Minute}, nil
    }
}

func (r *StampReconciler) handleRunning(ctx context.Context, stamp *sindri.InfrastructureStamp) (ctrl.Result, error) {
    // Fetch utilization from Prometheus
    utilization, err := r.prometheusClient.GetRegionUtilization(ctx, stamp.Spec.Region)
    if err != nil {
        return ctrl.Result{Requeue: true}, err
    }

    stamp.Status.UtilizationPercent = utilization

    // RULE-SIN-01: Detect saturation threshold
    if utilization > 90.0 {
        // Auto-trigger new Stamp provision
        newStamp := r.createNextStamp(stamp)
        if err := r.Create(ctx, newStamp); err != nil {
            return ctrl.Result{}, fmt.Errorf("failed to create next stamp: %w", err)
        }

        // Log to audit
        r.auditDB.LogChange(ctx, database.AuditEntry{
            Action:    "PROVISION_TRIGGERED",
            Timestamp: time.Now(),
            Details: map[string]interface{}{
                "reason":      "Regional utilization > 90%",
                "utilization": utilization,
                "new_stamp":   newStamp.Name,
            },
        })
    }

    if err := r.Status().Update(ctx, stamp); err != nil {
        return ctrl.Result{}, err
    }

    return ctrl.Result{RequeueAfter: 5 * time.Minute}, nil
}

func (r *StampReconciler) handleCreating(ctx context.Context, stamp *sindri.InfrastructureStamp) (ctrl.Result, error) {
    // Wait for Crossplane to provision infrastructure
    // Poll Crossplane status
    if stamp.isInfraReady(ctx, r.Client) {
        // Infrastructure ready, trigger bootstrap
        if err := r.bootstrapStamp(ctx, stamp); err != nil {
            return ctrl.Result{}, err
        }

        // Transition to RUNNING
        stamp.Status.Phase = "RUNNING"
        if err := r.Status().Update(ctx, stamp); err != nil {
            return ctrl.Result{}, err
        }
    }

    return ctrl.Result{RequeueAfter: 30 * time.Second}, nil
}

func (r *StampReconciler) createNextStamp(current *sindri.InfrastructureStamp) *sindri.InfrastructureStamp {
    return &sindri.InfrastructureStamp{
        ObjectMeta: metav1.ObjectMeta{
            Name:      fmt.Sprintf("%s-stamp-%d", current.Spec.Region, time.Now().Unix()),
            Namespace: "default",
        },
        Spec: sindri.InfrastructureStampSpec{
            Region:        current.Spec.Region,
            CloudProvider: current.Spec.CloudProvider,
            TshirtSize:    current.Spec.TshirtSize,
            DesiredNodes:  current.Spec.DesiredNodes,
            MaxCells:      current.Spec.MaxCells,
        },
        Status: sindri.InfrastructureStampStatus{
            Phase: "CREATING",
        },
    }
}

func (r *StampReconciler) bootstrapStamp(ctx context.Context, stamp *sindri.InfrastructureStamp) error {
    // Trigger Brokkr to bootstrap
    // Create ConfigMap with Brokkr configuration
    // ConfigMap will be picked up by Brokkr operator
    return nil
}
```

### 3. Crossplane Integration

**File: `config/crossplane/aws-stamp-composition.yaml`**

```yaml
apiVersion: apiextensions.crossplane.io/v1
kind: Composition
metadata:
  name: aws-infrastructure-stamp
spec:
  compositeTypeRef:
    apiVersion: composite.bifrost.io/v1alpha1
    kind: CompositeStamp
  resources:
  - name: vpc
    base:
      apiVersion: ec2.aws.upbound.io/v1beta1
      kind: VPC
      spec:
        cidrBlock: "10.0.0.0/16"
        forProvider:
          region: us-east-1
          tags:
            Name: bifrost-stamp

  - name: eks-cluster
    base:
      apiVersion: eks.aws.upbound.io/v1beta1
      kind: Cluster
      spec:
        forProvider:
          region: us-east-1
          roleArn: "arn:aws:iam::ACCOUNT:role/eks-role"
          vpcConfig:
            subnetIds: []  # Patched from VPC

  - name: yugabyte-cluster
    base:
      apiVersion: postgresql.sql.crossplane.io/v1alpha1
      kind: ProviderConfig
      # Deploy YugabyteDB StatefulSet post-EKS
```

### 4. Kubernetes Deployment

**File: `k8s/base/sindri/controller-deployment.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: sindri-controller
spec:
  replicas: 1  # Leader election via YugabyteDB
  selector:
    matchLabels:
      app: sindri-controller
  template:
    metadata:
      labels:
        app: sindri-controller
    spec:
      serviceAccountName: sindri-controller
      containers:
      - name: controller
        image: bifrost/sindri-controller:v3.0.0
        imagePullPolicy: IfNotPresent
        env:
        - name: PROMETHEUS_URL
          value: "http://prometheus:9090"
        - name: THANOS_URL
          value: "http://thanos-querier:9090"
        - name: YUGABYTE_URL
          valueFrom:
            secretKeyRef:
              name: yugabyte-credentials
              key: connection-string
        ports:
        - containerPort: 8080
          name: metrics
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Sindri Controller State Machine

  Scenario: Auto-trigger provisioning on utilization
    Given regional utilization = 92%
    When controller polls Thanos metrics
    Then detects threshold breach (> 90%)
    And creates new InfrastructureStamp CRD
    And logs to YugabyteDB audit table
    And status = CREATING

  Scenario: State transition CREATING → RUNNING
    Given InfrastructureStamp in CREATING state
    When Crossplane provisions EKS + VPC
    And infrastructure health checks pass
    Then controller transitions to RUNNING
    And bootstraps Brokkr operator

  Scenario: State transition RUNNING → SCALING
    Given InfrastructureStamp in RUNNING state
    When utilization between 70-90%
    And new Cells deployed to this Stamp
    Then auto-triggers SCALING state
    And adds new nodes to K8s cluster

  Scenario: Leader election via YugabyteDB
    Given 2 controller instances running
    When instance A acquires lease
    Then instance B waits passively
    And if A fails, B immediately acquires lease
    And single reconciliation loop always active

  Scenario: Crossplane CRD creation
    Given ProvisioningJob approved
    When controller executes
    Then Crossplane CompoundStamp CRD published
    And CloudProvider resource (EC2, VNet, etc) created
    And status tracked in K8s Event
```

---

## Sub-tarefas

- [ ] **TASK-001:** Setup Go project (go mod, Kubebuilder)
- [ ] **TASK-002:** Implement InfrastructureStamp CRD + validation
- [ ] **TASK-003:** Implement StampReconciler (state machine)
- [ ] **TASK-004:** Prometheus client integration (Thanos queries)
- [ ] **TASK-005:** Crossplane composition templates (AWS, Azure, GCP)
- [ ] **TASK-006:** YugabyteDB audit logging
- [ ] **TASK-007:** Bootstrap trigger (Brokkr integration)
- [ ] **TASK-008:** Leader election (YugabyteDB-based)
- [ ] **TASK-009:** Kubernetes RBAC + ServiceAccount
- [ ] **TASK-010:** Unit + integration tests
- [ ] **TASK-011:** E2E test (full provisioning flow)

---

## Referências

- [SIN-000 Epic](./SIN-000.md)
- Kubebuilder: https://book.kubebuilder.io/
- Crossplane: https://docs.crossplane.io/
- Controller-Runtime: https://pkg.go.dev/sigs.k8s.io/controller-runtime
