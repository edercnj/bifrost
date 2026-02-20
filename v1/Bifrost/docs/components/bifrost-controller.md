---
id: bifrost-controller
title: Bifrost Controller
type: Component-Architecture
version: 3.0.0
compatibility: ["bifrost-v3.0"]
tech_stack: ["Go 1.22", "Kubernetes Operator SDK", "controller-runtime"]
domain: Platform-Operations
owners: ["Bifrost Platform Team"]
status: Final
---

# Bifrost Controller

O **Bifrost Controller** é o **Operador Global** que reside no `Stamp-MGMT`
(Plano de Controle). Ele é responsável pelo Gerenciamento de Ciclo de Vida da
plataforma em si, aplicando políticas através de todos os Stamps regionais e
coordenando operações complexas entre componentes.

## 1. Arquitetura Interna

O controlador segue o **Kubernetes Operator Pattern**, observando recursos
customizados (CRs) e reconciliando o estado real para o estado desejado.

### 1.1 Visão Modular

```mermaid
flowchart TD
    subgraph Bifrost_Controller ["Bifrost Controller (Go)"]
        Mgr["Manager (controller-runtime)"]

        %% Event Flow
        API_Server[("K8s API Server")]
        WorkQueue[("WorkQueue")]

        subgraph Reconcilers
            PlatformRec[BifrostPlatform Reconciler]
            MaintRec[MaintenanceWindow Reconciler]
            PolicyRec[GlobalPolicy Reconciler]
        end

        subgraph External_Clients
            SindriClient[Sindri gRPC]
            HeimdallClient[Heimdall gRPC]
        end

        API_Server -- "Watch Event" --> Mgr
        Mgr -- "Enqueue Request" --> WorkQueue
        WorkQueue -- "Pop Item" --> Reconcilers

        Reconcilers --> External_Clients
        Reconcilers -- "Update Status" --> API_Server
    end
```

### 1.2 Modelo de Concorrência

- **Workqueues**: Filas de trabalho padrão do K8s com rate limiting.
- **Workers**: Número configurável de workers concorrentes por Controlador
  (padrão: 2).
- **Eleição de Líder**: Usa Kubernetes Leases para garantir HA (execução
  ativo-passivo).

---

### 1.3 Requisitos de RBAC (Permissões)

O Controlador opera com privilégios de `ClusterRole`.

| API Group             | Resource                      | Verbs                            | Justificativa                              |
| :-------------------- | :---------------------------- | :------------------------------- | :----------------------------------------- |
| `ops.bifrost.io`      | `*`                           | `*`                              | Gerenciar CRDs da Plataforma.              |
| `apps`                | `statefulsets`, `deployments` | `get`, `list`, `watch`, `update` | Orquestrar Rolling Updates de componentes. |
| `core`                | `nodes`                       | `get`, `list`, `watch`           | Mapear topologia física.                   |
| `core`                | `secrets`                     | `get`                            | Ler credenciais de acesso ao Sindri/DBs.   |
| `coordination.k8s.io` | `leases`                      | `create`, `update`               | Leader Election para Alta Disponibilidade. |

---

## 2. Especificações da API (CRDs)

### 2.1 BifrostPlatform (Singleton)

Define o estado global da plataforma.

```yaml
apiVersion: ops.bifrost.io/v1alpha1
kind: BifrostPlatform
metadata:
  name: global-config
spec:
  version: "3.0.0"
  featureFlags:
    enablePoA: true
    enableAuditLog: true

  maintenance:
    allowedWindows: ["Sat 02:00-06:00 UTC"]

  observability:
    prometheusEndpoint: "http://thanos-query:9090"

status:
  health: "Healthy" # Healthy | Degraded | Critical
  activeStamps: 15
  globalTps: 4500
  conditions:
  conditions:
    - type: "Ready"
      status: "True"
      reason: "AllStampsHealthy"
      message: "15/15 Stamps are reporting healthy status."
    - type: "Degraded"
      status: "False"
    - type: "Progressing"
      status: "False"
```

#### 2.1.1 Tipos de Condição (Status Conditions)

- **Ready**: Plataforma operacional e atendendo tráfego.
- **Degraded**: Um ou mais componentes críticos (Sindri/Vanir) falharam.
  Operation intervention needed.
- **Progressing**: Mudança de configuração (Rollout) em andamento.
- **Maintenance**: Plataforma em modo de manutenção programada.

### 2.2 GlobalPolicy

Define políticas aplicadas a TODOS os Stamps (ex: regras de Firewall, limites).

```yaml
apiVersion: ops.bifrost.io/v1alpha1
kind: GlobalPolicy
metadata:
  name: limit-transactions-br
spec:
  targetRegions: ["br-.*"]
  rules:
    - type: "RateLimit"
      params:
        maxTps: 5000
    - type: "CircuitBreaker"
      params:
        errorThreshold: 10%
```

---

## 3. Lógica & Máquinas de Estado

### 3.1 Loop de Reconciliação da Plataforma

O loop principal que garante que a plataforma corresponda à configuração.

```mermaid
flowchart TD
    Start(Evento de Reconciliação) --> CheckPaused{Está Pausado?}
    CheckPaused -- Sim --> End
    CheckPaused -- Não --> SyncStamps[Sincroniza Configs via Sindri]

    SyncStamps --> SyncPolicies[Propaga Políticas para Heimdall/Vanir]

    SyncPolicies --> CheckHealth[Agrega Saúde da Observabilidade]

    CheckHealth --> UpdateStatus[Atualiza Status do CR]
    UpdateStatus --> End(Requeue 30s)
```

### 3.2 Manipulador de Janela de Manutenção

Lógica para coordenar atualizações sem downtime.

**Máquina de Estados:**
`Scheduled` -> `Active` -> `Draining` -> `Upgrading` -> `Verifying` ->
`Completed`

1. **Active**: Janela abre.
2. **Draining**: Controlador instrui Sindri/Brokkr a drenar Células/Stamps alvo
   (Blue/Green).
3. **Upgrading**: Aplica novas versões.
4. **Verifying**: Roda testes de fumaça usando sondas do `bifrost-cli`.
5. **Completed**: Restaura tráfego.

```mermaid
stateDiagram-v2
    [*] --> Scheduled

    state "Scheduled" as Sch
    state "Active (Window Open)" as Active
    state "Maintenance Logic" as Maint {
        state "Draining Traffic" as Drain
        state "Apply Upgrades" as Upgrade
        state "Smoke Tests" as Verify

        [*] --> Drain
        Drain --> Upgrade: Cells Drained
        Upgrade --> Verify: Rollout Complete
        Verify --> [*]: Tests Passed
    }

    Sch --> Active: TimeToStart
    Active --> Maint
    Maint --> Completed: Success
    Maint --> Failed: Timeout/Error

    Completed --> [*]
    Failed --> [*]
```

---

## 4. Configuração

| Variável       | Tipo     | Padrão        | Descrição                        |
| :------------- | :------- | :------------ | :------------------------------- |
| `METRICS_ADDR` | String   | `:8080`       | Target de métricas Prometheus    |
| `PROBE_ADDR`   | String   | `:8081`       | Probes Liveness/Readiness        |
| `LEADER_ELECT` | Bool     | `true`        | Habilita Eleição de Líder        |
| `SYNC_PERIOD`  | Duration | `5m`          | Período de reconciliação forçada |
| `SINDRI_ADDR`  | Host     | `sindri:9090` | Endpoint gRPC do Sindri          |

---

## 5. Observabilidade

### 5.1 Métricas

| Nome da Métrica                      | Tipo      | Descrição                               |
| :----------------------------------- | :-------- | :-------------------------------------- |
| `bifrost_ops_reconcile_total`        | Counter   | Total de reconciliações por tipo de CR  |
| `bifrost_ops_reconcile_errors_total` | Counter   | Reconciliações falhas                   |
| `bifrost_ops_resource_health`        | Gauge     | Status de saúde agregado (0=Down, 1=Up) |
| `bifrost_ops_maintenance_duration`   | Histogram | Duração das janelas de manutenção       |

### 5.2 Eventos (K8s)

O controlador emite eventos padrão do K8s:

- `Type: Normal, Reason: SyncSuccess, Message: "Config sincronizada para 12
  stamps"`
- `Type: Warning, Reason: SyncFailed, Message: "Sindri indisponível"`

## 6. Registros de Decisão Arquitetural (ADRs)

| ID          | Título                      | Decisão Resumida                                                                  |
| :---------- | :-------------------------- | :-------------------------------------------------------------------------------- |
| ADR-OPS-001 | Kubernetes Operator Pattern | Uso de CRDs para definir o estado desejado da plataforma global.                  |
| ADR-OPS-002 | Controller Runtime (Go)     | Framework padrão para construção de controllers robustos.                         |
| ADR-OPS-003 | Centralized Policy          | Políticas globais (Firewall, RateLimit) definidas em um único ponto e propagadas. |
| ADR-OPS-004 | Maintenance Windows         | CRD dedicado para coordenar janelas de manutenção complexas sem downtime.         |
