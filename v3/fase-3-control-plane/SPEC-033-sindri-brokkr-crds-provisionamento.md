---
id: SPEC-033
title: "Sindri/Brokkr — CRDs e Máquinas de Estado de Provisionamento"
phase: 3
services: [sindri, brokkr]
depends_on: [SPEC-003, SPEC-030]
status: ready
sources:
  - v1/Bifrost/docs/components/bifrost-controller.md
  - v1/Bifrost/docs/bifrost-provisioning-plan.md
  - v1/Sindri/docs/components/sindri-controller.md
  - v1/Sindri/docs/components/sindri-core.md
  - v1/Sindri/docs/components/sindri-api.md
  - v1/Brokkr/docs/components/brokkr-controller.md
  - v1/Brokkr/docs/components/brokkr-core.md
  - v1/Brokkr/docs/components/brokkr-api.md
v2_refs:
  - v2/services/sindri.md
  - v2/services/brokkr.md
  - v2/flows/fluxos-cross-service.md
---

# SPEC-033 — Sindri/Brokkr — CRDs e Máquinas de Estado de Provisionamento

## 1. Objetivo

Especificar os Custom Resource Definitions (`Stamp` e `Cell`), suas máquinas de estado e os loops de reconciliação dos dois operadores Kubernetes da plataforma — **Sindri** (escopo global, provisiona Stamps a partir do Stamp-MGMT) e **Brokkr** (escopo local, materializa Cells dentro de cada Stamp). Define o Cell Template (namespace + PostgreSQL via CloudNativePG + quotas + NetworkPolicies) e os eventos `StampReady`/`CellUp` no Kafka Global que fecham o passo 3–4 do fluxo 11.2 do [SAD v2](../../v2/flows/fluxos-cross-service.md).

## 2. Valor de Negócio

- **Problema:** os documentos v2 de [Sindri](../../v2/services/sindri.md) e [Brokkr](../../v2/services/brokkr.md) declaram responsabilidades e CRDs, mas não especificam schemas, estados, finalizers nem o conteúdo do Cell Template. Sem isso, cada Cell seria montada manualmente — quebrando a premissa de Arquitetura Celular reprodutível.
- **Beneficiários:** SRE/plataforma (provisionamento declarativo e auditável), Vanir (capacidade consultável para Placement), Heimdall (topologia alimentada por eventos), merchants (Cell pronta em minutos após onboarding).
- **Métrica de sucesso:** Cell nova `Running` em < 5 min (P95) a partir do CR aplicado; drift de infraestrutura detectado e reconciliado em < 6h; zero Cells sem NetworkPolicy de isolamento.

## 3. Escopo

- **CRD `Stamp`** (`sindri.bifrost.io/v1`): spec (região, provider, size, capacidade alvo), máquina de estados e reconciler do Sindri via Crossplane + CAPI.
- **CRD `Cell`** (`brokkr.bifrost.io/v1`): spec (tenant/tier/recursos), máquina de estados, finalizers, admission webhooks (validating + mutating) e reconciler do Brokkr.
- **Cell Template:** namespace `cell-<tenant>-<n>`, cluster PostgreSQL 16 (CloudNativePG, 2 réplicas), Deployment do `huginn-core`, HPA, PDB, ResourceQuota/LimitRange, NetworkPolicies (default-deny + exceções), ConfigMaps/Secrets.
- **Eventos de ciclo de vida** no Kafka Global: `StampReady`/`StampDegraded` em `bifrost.infra.stamps` (Sindri) e `CellUp`/`CellDown` em `bifrost.infra.cells` (Brokkr), consumidos por Vanir e Heimdall.
- **API REST do Sindri** para capacidade e provisionamento (contrato do [v2](../../v2/services/sindri.md), jobs assíncronos).
- Ambos os operadores em **Go 1.22 / controller-runtime**, estruturados sobre o golden template da SPEC-002 (observabilidade, health, build).

## 4. Fora de Escopo

- Evacuação/drain de Stamp (estados `Draining` são declarados aqui; o fluxo completo está na [SPEC-035](SPEC-035-evacuacao-stamp-rehome.md)).
- Emissão do Validator ID do Stamp no boot — o gatilho é daqui, o fluxo criptográfico é da [SPEC-030](SPEC-030-svalinn-pki-componentes.md).
- Cell Splitting automático (isolar tenant ruidoso) — spec futura de capacity management; o CRD já reserva o campo `tier` para suportá-lo.
- Terraform/módulos de nuvem em si (VPC/EKS/GKE/AKS) — o plano multi-cloud do v1 (`bifrost-provisioning-plan.md`) permanece como blueprint de IaC; esta spec cobre a **orquestração** via operadores.
- Portal/CLI de operação — [SPEC-034](SPEC-034-bff-portal-operacional.md).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-003 | Infra base: Kafka Global, PostgreSQL Global (state store do Sindri), cluster K8s de referência. |
| Spec | SPEC-030 | Solicitação de identidades (Validator ID do Stamp, workload certs via Svalinn Issuer). |
| Serviço/Infra v2 | CloudNativePG Operator | PostgreSQL por Cell (ADR-028 do [SAD](../../v2/README.md)). |
| Serviço/Infra v2 | Crossplane + CAPI | Materialização multi-cloud de Stamps. |
| Serviço/Infra v2 | Thanos/Prometheus | Métricas agregadas para decisão de escala (soft). |

## 6. Arquitetura e Design

Re-mapeamento do v1: o `bifrost-controller` global e o `sindri-controller` do v1 são consolidados no **Sindri** (operador global no Stamp-MGMT); os controllers do v1 `brokkr-*` permanecem no **Brokkr** (um por Stamp, namespace `bifrost-system`). Comunicação por **REST + eventos Kafka** (sem gRPC); estado durável do Sindri em **PostgreSQL Global** (sem banco distribuído próprio como no v1).

```mermaid
graph TB
    subgraph MGMT ["Stamp-MGMT"]
        SIN["Sindri (Operator Go)<br/>Stamp Reconciler + Watchdog"]
        XP["Crossplane + CAPI"]
        PGG[("PostgreSQL Global<br/>stamp registry / leases")]
        K["Kafka Global (KRaft)"]
    end
    subgraph STAMP ["Stamp Regional (K8s)"]
        BRK["Brokkr (Operator Go)<br/>Cell Reconciler + Webhooks"]
        subgraph CELL ["Namespace cell-m123-01"]
            HUG["huginn-core (Deployment+HPA+PDB)"]
            CNPG[("PostgreSQL 16<br/>CloudNativePG, 2 réplicas")]
            NP["NetworkPolicies + ResourceQuota"]
        end
    end
    SIN -->|"CR Stamp → provisiona"| XP --> STAMP
    SIN -->|"StampReady → bifrost.infra.stamps"| K
    K -->|"HomeAssigned (Vanir, bifrost.masterdata.changes)"| BRK
    BRK -->|"aplica Cell Template (SSA)"| CELL
    BRK -->|"CellUp → bifrost.infra.cells"| K
```

### 6.1 CRD `Stamp` (Sindri — global)

Manifest completo (spec + status + conditions):

```yaml
apiVersion: sindri.bifrost.io/v1
kind: Stamp
metadata:
  name: stamp-br-south-1
  labels:
    bifrost.io/region: br-south-1
  finalizers:
    - stamp.sindri.bifrost.io/finalizer     # impede destroy sem drain aprovado
spec:
  region: br-south-1                        # imutável (validating webhook)
  provider: aws                             # aws | gcp | azure — imutável
  size: large                               # small | medium | large — perfil de node pools
  minCells: 1                               # >= 0
  maxCells: 40                              # >= minCells; base do cálculo de capacidade
  capacityCapPct: 85                        # acima disso → phase Capped
  network:
    cidr: "10.40.0.0/16"                    # default mutado a partir do provider profile
  bootstrap:
    brokkrVersion: "3.0.0"                  # versões dos componentes base instalados no bootstrap
    dragonfly: true
    observabilityStack: true                # prometheus agent + otel collector
  paused: false                             # true suspende reconciliação (break-glass)
status:
  phase: Ready                              # Provisioning | Bootstrapping | Ready | Capped | Draining | Failed | Terminated
  observedGeneration: 7
  clusterRef: "capi/stamp-br-south-1"       # referência ao Cluster CAPI materializado
  validatorId: "spiffe://bifrost.io/stamp/stamp-br-south-1/validator"
  capacity:
    cells: 17
    maxCells: 40
    usedPct: 42
  lastHeartbeatAt: "2026-08-20T14:00:00Z"   # heartbeat do Brokkr (Watchdog, SPEC-035)
  conditions:
    - type: Ready                           # Stamp aceita novas Cells
      status: "True"
      reason: BootstrapComplete
      message: "Base instalada; Validator ID emitido."
      lastTransitionTime: "2026-08-20T10:12:00Z"
    - type: Progressing                     # provisioning/bootstrap/upgrade em andamento
      status: "False"
      reason: Stable
      lastTransitionTime: "2026-08-20T10:12:00Z"
    - type: Degraded                        # componentes base com falha (não implica evacuação)
      status: "False"
      reason: AllComponentsHealthy
      lastTransitionTime: "2026-08-20T10:12:00Z"
    - type: CapacityAvailable               # False quando usedPct >= capacityCapPct
      status: "True"
      reason: BelowCap
      lastTransitionTime: "2026-08-20T10:12:00Z"
```

**Máquina de estados do Stamp** (herdada do `sindri-controller` v1, com bootstrap adaptado à stack v2 — CloudNativePG/Kafka):

```mermaid
stateDiagram-v2
    [*] --> Provisioning: CR criado (recursos de nuvem via Crossplane/CAPI)
    Provisioning --> Bootstrapping: Cluster K8s pronto
    Bootstrapping --> Ready: Base instalada (Brokkr, Dragonfly, ingress,\ncert-manager+Svalinn Issuer, observabilidade) + Validator ID emitido
    Ready --> Capped: usedPct >= capacityCapPct
    Capped --> Ready: usedPct < capacityCapPct
    Ready --> Draining: Evacuação/drain (SPEC-035)
    Capped --> Draining: Evacuação/drain (SPEC-035)
    Draining --> Ready: Restore (SPEC-035)
    Draining --> Terminated: Cells migradas + destroy aprovado (two-person rule)
    Provisioning --> Failed: Erro de IaC
    Bootstrapping --> Failed: Timeout de bootstrap (90 min)
    Failed --> Provisioning: Retry (backoff exponencial)
    Terminated --> [*]
```

| De | Para | Gatilho | Ações do reconciler | Evento Kafka |
| :-- | :-- | :-- | :-- | :-- |
| — | Provisioning | CR `Stamp` criado (`POST /stamps/provision`) | Cria claims Crossplane + Cluster CAPI; job `STAMP_CREATE` RUNNING | — |
| Provisioning | Bootstrapping | Cluster CAPI `ControlPlaneReady` | Instala base via Flux/Helm: Brokkr, Dragonfly, ingress, cert-manager + Svalinn Issuer, observabilidade | — |
| Bootstrapping | Ready | Componentes base saudáveis + Validator ID emitido ([SPEC-030](SPEC-030-svalinn-pki-componentes.md)) | UPSERT `stamp_registry` (READY); job SUCCEEDED; `CapacityAvailable=True` | `StampReady` |
| Ready | Capped | `usedPct >= capacityCapPct` | `CapacityAvailable=False`; Vanir deixa de indicar o Stamp em novos placements | `StampDegraded` (`reason: CAPACITY_CAP`) |
| Capped | Ready | `usedPct < capacityCapPct` | `CapacityAvailable=True` | `StampReady` (`reason: CAPACITY_RESTORED`) |
| Ready/Capped | Draining | `POST /stamps/{id}/drain` ou evacuação ([SPEC-035](SPEC-035-evacuacao-stamp-rehome.md)) | Taint nos nodes; recusa novas Cells | `StampDraining` |
| Draining | Ready | Restore aprovado (SPEC-035) | Remove taints; reintegra capacidade | `StampReady` |
| Draining | Terminated | Zero Cells ativas + destroy aprovado (two-person) | Finalizer: destrói claims Crossplane; job `STAMP_DESTROY` | `StampTerminated` |
| Provisioning/Bootstrapping | Failed | Erro de IaC / timeout 90 min | Job FAILED com detalhe; alerta P2 | — |
| Failed | Provisioning | Retry automático (backoff 1m→32m, máx. 6) ou manual | Reaplica claims idempotentemente | — |

Ao atingir `Ready`, o Sindri publica `StampReady` e registra o Stamp no catálogo (PostgreSQL Global) consultado pelo Vanir para Placement. **Leader election** do Sindri usa Leases do K8s no Stamp-MGMT; lock durável adicional em PG (`sindri_leader_lease`, `SELECT ... FOR UPDATE`, heartbeat 5s / takeover 15s) para operações destrutivas multi-cluster (herdado do v1).

### 6.2 CRD `Cell` (Brokkr — local)

Manifest completo (spec + status + conditions):

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: Cell
metadata:
  name: cell-m123-01
  namespace: bifrost-system                 # CRs de Cell vivem no namespace do operador
  labels:
    bifrost.io/tenant: merchant-123
    bifrost.io/tier: gold
  finalizers:
    - cell.brokkr.bifrost.io/finalizer
spec:
  tenant: merchant-123                      # imutável (validating webhook)
  tier: gold                                # gold | silver — dimensiona quotas (catálogo no StampConfig)
  version: "3.0.0"                          # versão do Cell Template/imagens
  expectedTps: 500                          # entrada do cálculo de quotas (CPU = TPS×0.002; RAM = TPS×5MB)
  resources:                                # defaults mutados a partir do StampConfig por tier
    replicas: 3                             # gerido pelo HPA após criação (SSA field ownership)
    huginn:
      cpu: "1000m"
      memory: "2Gi"
  database:
    instances: 2                            # CloudNativePG
    storage: 50Gi
    storageClass: nvme-local
  network:
    allowedAcquirerEndpoints:               # egress permitido além do baseline do template
      - acquirer-a.example.net:8583
  paused: false
status:
  phase: Running                            # Pending | Provisioning | Running | Degraded | Failed | Terminating
  observedGeneration: 12
  endpoints:
    http: "cell-m123-01.stamp-br-south-1.bifrost.internal"
  database:
    clusterName: "cell-m123-01-pg"
    readyInstances: 2
  conditions:
    - type: Ready                           # Deployment ready + CNPG healthy + NetworkPolicy aplicada
      status: "True"
      reason: AllComponentsReady
      message: "3/3 pods ready; CNPG cluster healthy."
      lastTransitionTime: "2026-08-20T12:07:30Z"
    - type: Progressing
      status: "False"
      reason: Stable
      lastTransitionTime: "2026-08-20T12:07:30Z"
    - type: Degraded                        # ex.: 1 réplica CNPG fora, pods em crash loop
      status: "False"
      reason: Healthy
      lastTransitionTime: "2026-08-20T12:07:30Z"
    - type: NetworkIsolated                 # NetworkPolicy default-deny presente (obrigatória p/ Ready)
      status: "True"
      reason: DefaultDenyApplied
      lastTransitionTime: "2026-08-20T12:05:00Z"
```

**Máquina de estados da Cell:**

```mermaid
stateDiagram-v2
    [*] --> Pending: CR criado (webhooks aprovaram)
    Pending --> Provisioning: Reconciler assume (finalizer adicionado)
    Provisioning --> Running: Deployment ready + CNPG healthy + NetworkPolicy aplicada
    Provisioning --> Failed: Timeout (10 min) ou erro terminal de template
    Running --> Degraded: Réplica CNPG fora / pods crash loop / probe falhando
    Degraded --> Running: Saúde restabelecida
    Degraded --> Failed: Degradação persistente (30 min)
    Failed --> Provisioning: Retry (backoff exponencial 5ms→1000s)
    Running --> Terminating: CR deletado
    Degraded --> Terminating: CR deletado
    Terminating --> [*]: Finalizer concluído (namespace removido)
```

| De | Para | Gatilho | Ações do reconciler | Evento Kafka |
| :-- | :-- | :-- | :-- | :-- |
| — | Pending | CR criado; validating webhook aprovou (tenant/tier/quota) | Mutating webhook aplica defaults do `StampConfig` | — |
| Pending | Provisioning | Reconciler faz claim | Adiciona finalizer; renderiza template `F(spec, template)`; aplica via SSA | — |
| Provisioning | Running | Deployment ready + CNPG `healthy` + `NetworkIsolated=True` | Atualiza `status.endpoints`; `Ready=True` | `CellUp` |
| Running | Degraded | Probe/CNPG parcialmente fora | `Degraded=True` com reason; alerta P1 se > 5 min | — |
| Degraded | Running | Saúde restabelecida | `Degraded=False` | — (sem `CellUp` duplicado: só na transição de não-Running→Running após `CellDown`) |
| Degraded | Failed | > 30 min degradada | Alerta P1; mantém recursos para diagnóstico | `CellDown` (`reason: FAILED`) |
| Provisioning | Failed | Timeout 10 min / erro terminal | Requeue com backoff | — |
| Failed | Provisioning | Retry automático ou `spec` corrigido | Reaplica manifests idempotentemente | — |
| Running/Degraded | Terminating | `kubectl delete cell` / offboard | Finalizer: drena ingress → backup final CNPG → remove targets de monitoramento → publica `CellDown` → remove namespace → remove finalizer | `CellDown` (`reason: DELETED`) |

**Loop de reconciliação do Brokkr** (level-triggered, idempotente, herdado do `brokkr-controller` v1):

1. Busca CR; se marcado para deleção → executa finalizer (ordem da tabela acima) e remove o finalizer.
2. Caso contrário: `Brokkr Core` calcula manifests como função pura `F(spec, template)` — quotas derivadas do tier (`CPU = TPS×0.002 core`, `RAM = TPS×5MB`, com LimitRange do namespace).
3. Aplica via **Server-Side Apply** (field ownership — HPA pode gerir `replicas` sem conflito).
4. Verifica prontidão (Deployment ready + Cluster CNPG `healthy` + NetworkPolicy presente); atualiza `status` e, na transição para `Running`, publica `CellUp`.

**Admission Webhooks** (herdados do `brokkr-api` v1; TLS via cert-manager + Svalinn Issuer): *validating* — imutabilidade de `tenant` e `tier` do catálogo, checagem de quota do Stamp (recusa se `CapacityAvailable=False`); *mutating* — defaults de recursos a partir do `StampConfig` por tier. `failurePolicy: Fail` (Cell inválida nunca entra no etcd); indisponibilidade do webhook bloqueia admissão de `Cell` (alerta P1), sem afetar Cells existentes.

### 6.3 Cell Template

| Recurso | Conteúdo |
| :-- | :-- |
| Namespace | `cell-<tenant>-<n>`, labels `bifrost.io/cell`, `bifrost.io/tenant`. |
| PostgreSQL | CR `Cluster` (CloudNativePG): PostgreSQL 16, `instances: 2`, storage NVMe, backup agendado para Object Storage, superuser desabilitado. |
| Workload | Deployment `huginn-core` + Service ClusterIP + HPA (CPU/TPS, min=`spec.resources.replicas`, max=3×) + PDB (`minAvailable: 1`). |
| Quotas | ResourceQuota + LimitRange por tier (gold: 2× os valores calculados; silver: 1×). |
| Rede | NetworkPolicies default-deny; permitido: ingress do gateway da Cell, egress para Dragonfly do Stamp, PG da própria Cell, Kafka Global e endpoints de adquirente em `spec.network.allowedAcquirerEndpoints`. Proibido: tráfego cross-Cell. |
| Config | ConfigMaps (dialect, timeouts) e Secrets via Vault (CSI/agent); certificados de workload via cert-manager + Svalinn Issuer. |

## 7. Contratos

### 7.1 REST (Sindri, OpenAPI 3.0)

Contrato do [v2](../../v2/services/sindri.md), com jobs assíncronos (provisionar leva minutos). mTLS de workload; operações destrutivas exigem two-person rule. Erros em Problem Details (RFC 7807).

#### GET `/api/v1/stamps`

Códigos: `200`.

```json
// Response 200
{
  "items": [
    { "stamp_id": "stamp-br-south-1", "region": "br-south-1", "provider": "aws", "phase": "Ready", "capacity": { "cells": 17, "max_cells": 40, "used_pct": 42 }, "updated_at": "2026-08-20T14:00:00Z" },
    { "stamp_id": "stamp-br-southeast-1", "region": "br-southeast-1", "provider": "gcp", "phase": "Capped", "capacity": { "cells": 38, "max_cells": 40, "used_pct": 95 }, "updated_at": "2026-08-20T14:00:00Z" }
  ]
}
```

#### GET `/api/v1/stamps/{id}/capacity`

Consumido pelo Vanir (Placement). Códigos: `200` · `404`.

```json
// Response 200
{ "stamp_id": "stamp-br-south-1", "phase": "Ready", "accepting_cells": true, "cells": 17, "max_cells": 40, "used_pct": 42, "as_of": "2026-08-20T14:00:00Z" }
```

#### POST `/api/v1/stamps/provision`

Códigos: `202` job aceito · `409 STAMP_ALREADY_EXISTS` · `422` validação (região/provider/size) · `403` sem aprovação dupla.

```json
// Request
{ "region": "br-northeast-1", "provider": "aws", "size": "large", "min_cells": 1, "max_cells": 40, "approvals": ["op-ana", "op-bruno"] }
```

```json
// Response 202
{ "job_id": "9e8d7c6b-5a49-4382-9170-fedcba098765", "kind": "STAMP_CREATE", "state": "PENDING", "stamp_id": "stamp-br-northeast-1", "status_url": "/api/v1/jobs/9e8d7c6b-5a49-4382-9170-fedcba098765" }
```

#### POST `/api/v1/stamps/{id}/drain`

Inicia Draining (fluxo completo na [SPEC-035](SPEC-035-evacuacao-stamp-rehome.md)). Códigos: `202` · `404` · `409 INVALID_PHASE` (não está Ready/Capped) · `403` two-person rule.

#### GET `/api/v1/jobs/{job_id}`

Códigos: `200` · `404`.

```json
// Response 200
{ "job_id": "9e8d7c6b-...", "kind": "STAMP_CREATE", "state": "RUNNING", "stamp_id": "stamp-br-northeast-1", "detail": { "step": "Bootstrapping", "progress_pct": 60 }, "created_at": "2026-08-20T13:00:00Z", "finished_at": null }
```

### 7.2 Eventos Kafka (AsyncAPI)

**Semântica: at-least-once.** Operadores publicam com o padrão publish + fallback: em falha do Kafka, o Sindri usa a tabela `kafka_fallback` (PG Global) e o Brokkr um buffer local persistido em ConfigMap/CR `status` com drenagem na reconexão; consumidores deduplicam por `event_id`. Ordering por chave de partição.

| Tópico | Chave | Evento | Publicador → Consumidores |
| :-- | :-- | :-- | :-- |
| `bifrost.infra.stamps` | `stamp_id` | `StampReady`, `StampDegraded`, `StampDraining`, `StampTerminated` | Sindri → Vanir (catálogo), Heimdall, Portal |
| `bifrost.infra.cells` | `cell_id` | `CellUp`, `CellDown` | Brokkr → Vanir, Heimdall (fluxo 11.2 passo 4) |
| `bifrost.masterdata.changes` | `merchant_id` | `HomeAssigned` ([SPEC-031](SPEC-031-vanir-onboarding-merchants.md)) | Vanir → Brokkr (gatilho de criação/reutilização de Cell) |

```json
// bifrost.infra.stamps — StampReady (chave: "stamp-br-south-1")
{
  "event_id": "a0b1c2d3-e4f5-4678-90ab-cdef01234567",
  "event_type": "StampReady",
  "timestamp": "2026-08-20T10:12:00Z",
  "trace_id": "00-9988aabb7766-cc55-01",
  "data": { "stamp_id": "stamp-br-south-1", "region": "br-south-1", "provider": "aws", "capacity": { "cells": 0, "max_cells": 40, "used_pct": 0 }, "validator_id": "spiffe://bifrost.io/stamp/stamp-br-south-1/validator", "reason": "BOOTSTRAP_COMPLETE" }
}
```

```json
// bifrost.infra.cells — CellUp (chave: "cell-m123-01")
{
  "event_id": "b1c2d3e4-f5a6-4789-01bc-def012345678",
  "event_type": "CellUp",
  "timestamp": "2026-08-20T12:07:30Z",
  "trace_id": "00-7766ccdd5544-ee33-01",
  "data": { "cell_id": "cell-m123-01", "stamp_id": "stamp-br-south-1", "tenant": "merchant-123", "tier": "gold", "phase": "Running", "endpoints": { "http": "cell-m123-01.stamp-br-south-1.bifrost.internal" }, "version": "3.0.0" }
}
```

```json
// bifrost.infra.cells — CellDown (chave: "cell-m123-01")
{
  "event_id": "c2d3e4f5-a6b7-489a-12cd-ef0123456789",
  "event_type": "CellDown",
  "timestamp": "2026-08-20T18:40:00Z",
  "trace_id": "00-5544eeff3322-aa11-01",
  "data": { "cell_id": "cell-m123-01", "stamp_id": "stamp-br-south-1", "tenant": "merchant-123", "phase": "Terminating", "reason": "DELETED" }
}
```

O Vanir permanece fonte de verdade do catálogo: ao consumir `CellUp`, materializa a topologia e emite `MasterDataChanged` quando aplicável.

### 7.3 ISO 8583

N/A — provisionamento de infraestrutura.

## 8. Modelo de Dados

Estado primário vive nos **CRs (etcd)**; o Sindri mantém registro durável no PostgreSQL Global (migrations Flyway `V033x__`):

```sql
CREATE TABLE stamp_registry (
    stamp_id     VARCHAR(36) PRIMARY KEY,
    region       VARCHAR(24) NOT NULL,
    provider     VARCHAR(12) NOT NULL,
    phase        VARCHAR(16) NOT NULL,      -- espelho do status.phase
    capacity_pct SMALLINT,
    cells_count  INTEGER NOT NULL DEFAULT 0,
    max_cells    INTEGER NOT NULL DEFAULT 40,
    validator_id VARCHAR(512),
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_stamp_phase CHECK (phase IN ('PROVISIONING','BOOTSTRAPPING','READY','CAPPED','DRAINING','FAILED','TERMINATED'))
);
CREATE INDEX idx_stamp_registry_phase ON stamp_registry (phase);

CREATE TABLE provisioning_jobs (
    job_id     UUID PRIMARY KEY,
    kind       VARCHAR(16) NOT NULL,        -- STAMP_CREATE | STAMP_DRAIN | STAMP_DESTROY
    stamp_id   VARCHAR(36),
    state      VARCHAR(16) NOT NULL,        -- PENDING | RUNNING | SUCCEEDED | FAILED
    approvals  JSONB,                       -- two-person rule (operadores distintos)
    detail     JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    finished_at TIMESTAMPTZ,
    CONSTRAINT ck_job_state CHECK (state IN ('PENDING','RUNNING','SUCCEEDED','FAILED'))
);
CREATE INDEX idx_jobs_stamp ON provisioning_jobs (stamp_id, created_at DESC);
CREATE INDEX idx_jobs_active ON provisioning_jobs (created_at) WHERE state IN ('PENDING','RUNNING');

CREATE TABLE sindri_leader_lease (
    lock_name  VARCHAR(40) PRIMARY KEY,
    holder     VARCHAR(64) NOT NULL,
    heartbeat  TIMESTAMPTZ NOT NULL         -- renovação a cada 5s; takeover após 15s
);

-- kafka_fallback: mesma estrutura da SPEC-030 (topic, key, payload, sent_at), schema sindri.
```

Retenção: `provisioning_jobs` 1 ano (auditoria de mudanças de infraestrutura); `stamp_registry` é estado vivo.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Cell `Running` a partir do CR (P95) | < 5 min |
| Stamp `Ready` a partir do provision (P95) | < 60 min |
| Reconcile latency (evento → ação) P99 | < 30s |
| Latência de admission webhook (P99) | < 200ms |
| Detecção/correção de drift | ciclo de 6h (herdado do v1) |
| Disponibilidade da API de capacidade | 99.9% (Vanir degrada para cache 5 min) |
| Propagação `CellUp` → Heimdall (P99) | < 5s |

## 10. Segurança

- **RBAC K8s mínimo:** Sindri com ClusterRole restrita a `sindri.bifrost.io/*`, Crossplane claims e leitura de nodes; Brokkr restrito a namespaces `cell-*` + seus CRDs; nenhum operador lê Secrets de outra Cell.
- **Webhooks com TLS** emitido via cert-manager/Svalinn Issuer ([SPEC-030](SPEC-030-svalinn-pki-componentes.md)); `failurePolicy: Fail`.
- **Isolamento de tenant:** NetworkPolicy default-deny é parte obrigatória do template — Cell sem policy não atinge `Running` (condition `NetworkIsolated` exigida pelo reconciler).
- **Two-person rule** para operações destrutivas (`drain`, `destroy`): exigem `approvals` com dois operadores distintos registrados no job, conforme modelo de ameaças da SPEC-004.
- Credenciais de nuvem do Crossplane no Vault; nunca em CRs ou ConfigMaps.

## 11. Observabilidade

- **Métricas:** `sindri_active_stamps{region,phase}`, `sindri_global_capacity_pct`, `sindri_provision_duration_seconds`, `sindri_drift_events_total`, `sindri_job_failures_total`, `brokkr_cells{phase}`, `brokkr_reconcile_total{result}`, `brokkr_reconcile_duration_seconds`, `brokkr_render_duration_ms`, `brokkr_webhook_denials_total{rule}`, `cnpg_cluster_status` (por Cell).
- **Alertas:** reconcile em erro contínuo > 15 min (P2); Cell `Failed`/`Degraded` > 5 min (P1); Stamp `Bootstrapping` > 90 min (P2); drift não corrigido (P2); webhook indisponível (P1 — bloqueia admissão).
- **Eventos K8s** padrão (`SyncSuccess`/`SyncFailed`) + logs JSON com `stamp_id`/`cell_id`/`trace_id`; dashboards **Bifrost Global** e **Capacity Planning** ([`v2/operations/dashboards.md`](../../v2/operations/dashboards.md)).

## 12. Critérios de Aceite

```gherkin
Cenário: Provisionamento de Cell a partir do HomeAssigned
  Dado um Stamp em phase Ready com capacidade disponível
  Quando o evento HomeAssigned do merchant "M-123" é consumido pelo Brokkr em bifrost.masterdata.changes
  Então um CR Cell "cell-m123-01" é criado com o Cell Template
  E o namespace contém Deployment huginn-core, Cluster CloudNativePG com 2 instâncias,
    HPA, PDB, ResourceQuota e NetworkPolicies default-deny
  E a Cell atinge phase Running em menos de 5 minutos
  E o evento CellUp é publicado em bifrost.infra.cells com chave "cell-m123-01"

Cenário: Imutabilidade do tenant da Cell
  Dado uma Cell Running com spec.tenant "merchant-123"
  Quando um operador tenta alterar spec.tenant para "merchant-999"
  Então o validating webhook rejeita a alteração
  E o contador brokkr_webhook_denials_total é incrementado

Cenário: Finalizer garante limpeza ordenada
  Dado uma Cell Running com tráfego ativo
  Quando o CR Cell é deletado
  Então o finalizer drena o tráfego, dispara backup final do PostgreSQL
    e publica CellDown em bifrost.infra.cells antes da remoção do namespace
  E nenhum recurso órfão permanece no Stamp

Cenário: Stamp atinge Ready e é anunciado
  Dado um POST /api/v1/stamps/provision aceito com job_id e dois aprovadores
  Quando o cluster é criado e o bootstrap (Brokkr, Dragonfly, ingress, Svalinn Issuer) conclui
  E o Validator ID do Stamp é emitido pelo Svalinn
  Então o Stamp transita Provisioning → Bootstrapping → Ready
  E o evento StampReady é publicado em bifrost.infra.stamps
  E GET /api/v1/stamps/{id}/capacity passa a responder accepting_cells=true para o Vanir

Cenário: Stamp Capped não aceita novas Cells
  Dado um Stamp com capacidade acima do limite (phase Capped, CapacityAvailable=False)
  Quando o Brokkr recebe HomeAssigned apontando para esse Stamp
  Então a criação da Cell é recusada e o evento é reencaminhado ao Vanir para replacement
  E nenhum CR Cell é criado no Stamp Capped

Cenário: Reconciliação idempotente após restart do operador
  Dado 10 Cells Running e o pod do Brokkr reiniciado
  Quando o operador reassume via leader election
  Então a reconciliação completa não gera nenhuma mudança (no-op)
  E nenhum evento CellUp duplicado é publicado

Cenário: Kafka indisponível não bloqueia provisionamento
  Dado que o Kafka Global está indisponível
  Quando uma Cell atinge phase Running
  Então o CellUp é retido no buffer local do Brokkr
  E é publicado na reconexão com o mesmo event_id, sendo deduplicado pelos consumidores

Cenário: Webhook indisponível bloqueia admissão sem afetar Cells existentes
  Dado o webhook do Brokkr fora do ar (failurePolicy: Fail)
  Quando um novo CR Cell é submetido
  Então a admissão é rejeitada pelo API server e o alerta P1 de webhook dispara
  E as Cells Running existentes continuam servindo tráfego normalmente
```

## 13. Plano de Entrega

| Fatia | Tamanho | Conteúdo | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1 — CRD Cell + Brokkr mínimo** | G | CRD `Cell`, reconciler com template parcial (namespace + Deployment + quotas), status/conditions, finalizer básico | SPEC-003 (cluster K8s de referência); esqueleto de operador Go (SPEC-002) | CR → namespace+Deployment reconciliados em envtest; conditions Ready/Progressing corretas; delete limpa recursos |
| **S2 — Cell Template completo** | G | CloudNativePG, NetworkPolicies default-deny, HPA/PDB, finalizer completo (backup final), webhooks validating/mutating | S1 concluída; CloudNativePG instalado no cluster de referência | Cell Running < 5 min em cluster efêmero de CI; `NetworkIsolated` obrigatória testada; imutabilidade de tenant testada |
| **S3 — Eventos** | M | `CellUp`/`CellDown` em `bifrost.infra.cells` + consumo de `HomeAssigned` de `bifrost.masterdata.changes`; buffer local + dedupe | S2 em staging; tópicos criados; Vanir publicando `HomeAssigned` (SPEC-031 S4) | Fluxo HomeAssigned→Cell→CellUp→Heimdall demonstrado em staging; cenário kafka-down automatizado |
| **S4 — CRD Stamp + Sindri** | G | CRD `Stamp`, reconciler com Crossplane/CAPI (dev: cluster kind/k3d como "cloud"), máquina de estados, `StampReady` em `bifrost.infra.stamps`, registro em PG | SPEC-003; Crossplane instalado; Validator ID emissível (SPEC-030 S5) | Provisioning→Bootstrapping→Ready demonstrado com kind; `stamp_registry` espelhando phases; leader lease PG testado |
| **S5 — API REST do Sindri** | M | Capacidade, provision/drain com jobs assíncronos, two-person rule | S4 concluída | 202/409/403 testados; `GET /capacity` integrado ao Placement do Vanir em staging; jobs auditáveis por 1 ano |

- **DoR global:** SPEC-003 entregue (K8s + Kafka + PG Global); golden template Go (SPEC-002) com esqueleto de operador; CloudNativePG instalado no cluster de referência.
- **DoD global:** cenários Gherkin automatizados (envtest + cluster efêmero em CI); fluxo 11.2 passos 3–4 demonstrado ponta a ponta; RBAC revisado; dashboards e alertas publicados.

## 14. Referências

- **Fontes v1:** `v1/Bifrost/docs/components/bifrost-controller.md` (CRDs, conditions, máquina de manutenção) · `v1/Sindri/docs/components/` (`sindri-controller.md` — estados do Stamp e leader lease; `sindri-core.md` — camadas Intent/Translation/Execution e drift; `sindri-api.md` — jobs assíncronos) · `v1/Brokkr/docs/components/` (`brokkr-controller.md` — CRD Cell, finalizers, SSA; `brokkr-core.md` — cálculo de quotas e Cell Stamp; `brokkr-api.md` — webhooks) · `v1/Bifrost/docs/bifrost-provisioning-plan.md` (blueprint multi-cloud).
- **Documentos v2:** [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/services/brokkr.md`](../../v2/services/brokkr.md) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.2) · [`v2/operations/dashboards.md`](../../v2/operations/dashboards.md) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
