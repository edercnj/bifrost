---
id: SPEC-033
title: "Sindri/Brokkr — CRDs e Máquinas de Estado de Provisionamento"
phase: 3
services: [sindri, brokkr]
depends_on: [SPEC-003, SPEC-030]
status: proposed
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
- **Eventos de ciclo de vida** no Kafka Global: `StampReady`/`StampDegraded` (Sindri) e `CellUp`/`CellDown` (Brokkr), consumidos por Vanir e Heimdall.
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

Re-mapeamento do v1: o `bifrost-controller` global e o `sindri-controller` do v1 são consolidados no **Sindri** (operador global no Stamp-MGMT); os controllers do v1 `brokkr-*` permanecem no **Brokkr** (um por Stamp, namespace `bifrost-system`). Comunicação por **REST + eventos Kafka** (sem gRPC); estado durável do Sindri em **PostgreSQL Global** (sem YugabyteDB).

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
    SIN -->|"StampReady"| K
    K -->|"HomeAssigned (Vanir)"| BRK
    BRK -->|"aplica Cell Template (SSA)"| CELL
    BRK -->|"CellUp"| K
```

### 6.1 CRD `Stamp` (Sindri — global)

```yaml
apiVersion: sindri.bifrost.io/v1
kind: Stamp
metadata: { name: stamp-br-south-1 }
spec:
  region: br-south-1
  provider: aws            # aws | gcp | azure
  size: large              # perfil de node pools / capacidade alvo
  minCells: 1
  maxCells: 40
status:
  phase: Ready             # ver máquina de estados
  capacity: { usedPct: 42, cells: 17 }
  conditions: [{type: Ready, status: "True"}]
```

**Máquina de estados do Stamp** (herdada do `sindri-controller` v1, com bootstrap adaptado à stack v2 — CloudNativePG/Kafka, sem Yugabyte):

```mermaid
stateDiagram-v2
    [*] --> Provisioning: CR criado (recursos de nuvem via Crossplane/CAPI)
    Provisioning --> Bootstrapping: Cluster K8s pronto
    Bootstrapping --> Ready: Base instalada (Brokkr, Dragonfly, ingress,\ncert-manager+Svalinn Issuer, observabilidade) + Validator ID emitido
    Ready --> Capped: Capacidade > limite (não aceita novas Cells)
    Capped --> Ready: Capacidade liberada
    Ready --> Draining: Evacuação (SPEC-035)
    Capped --> Draining: Evacuação (SPEC-035)
    Draining --> Terminated: Cells migradas + destroy aprovado
    Provisioning --> Failed: Erro de IaC (retry com backoff)
    Failed --> Provisioning: Retry
    Terminated --> [*]
```

Ao atingir `Ready`, o Sindri publica `StampReady` e registra o Stamp no catálogo (PostgreSQL Global) consultado pelo Vanir para Placement. **Leader election** do Sindri usa Leases do K8s no Stamp-MGMT; lock durável adicional em PG (`sindri_leader_lease`, `SELECT ... FOR UPDATE`) para operações destrutivas multi-cluster (herdado do v1).

### 6.2 CRD `Cell` (Brokkr — local)

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: Cell
metadata:
  name: cell-m123-01
  finalizers: [cell.brokkr.bifrost.io/finalizer]
spec:
  tenant: merchant-123      # imutável (validating webhook)
  tier: gold                # gold | silver — dimensiona quotas
  version: "3.0.0"
  resources:
    replicas: 3
    huginn: { cpu: 1000m, memory: 2Gi }
  database:
    instances: 2            # CloudNativePG
    storage: 50Gi
status:
  phase: Running            # Pending | Provisioning | Running | Degraded | Failed | Terminating
  observedGeneration: 12
  endpoints: { http: "cell-m123-01.stamp-br-south-1.bifrost.internal" }
```

**Loop de reconciliação do Brokkr** (level-triggered, idempotente, herdado do `brokkr-controller` v1):

1. Busca CR; se marcado para deleção → executa finalizer (drena tráfego no ingress, aciona backup final do PG via CloudNativePG, remove targets de monitoramento, publica `CellDown`) e remove o finalizer.
2. Caso contrário: `Brokkr Core` calcula manifests como função pura `F(spec, template)` — quotas derivadas do tier (`CPU = TPS×0.002 core`, `RAM = TPS×5MB`, com LimitRange do namespace).
3. Aplica via **Server-Side Apply** (field ownership — HPA pode gerir `replicas` sem conflito).
4. Verifica prontidão (Deployment ready + Cluster CNPG `healthy`); atualiza `status` e, na transição para `Running`, publica `CellUp`.

**Admission Webhooks** (herdados do `brokkr-api` v1): *validating* — imutabilidade de `tenant`, tier existente no catálogo, checagem de quota do Stamp; *mutating* — defaults de recursos a partir do `StampConfig`.

### 6.3 Cell Template

| Recurso | Conteúdo |
| :-- | :-- |
| Namespace | `cell-<tenant>-<n>`, labels `bifrost.io/cell`, `bifrost.io/tenant`. |
| PostgreSQL | CR `Cluster` (CloudNativePG): PostgreSQL 16, `instances: 2`, storage NVMe, backup agendado para Object Storage, superuser desabilitado. |
| Workload | Deployment `huginn-core` + Service ClusterIP + HPA (CPU/TPS) + PDB (`minAvailable: 1`). |
| Quotas | ResourceQuota + LimitRange por tier. |
| Rede | NetworkPolicies default-deny; permitido: ingress do gateway da Cell, egress para Dragonfly do Stamp, PG da própria Cell, Kafka Global e endpoints de adquirente permitidos. Proibido: tráfego cross-Cell. |
| Config | ConfigMaps (dialect, timeouts) e Secrets via Vault (CSI/agent); certificados de workload via cert-manager + Svalinn Issuer. |

## 7. Contratos

- **REST (Sindri, OpenAPI 3.0)** — contrato do [v2](../../v2/services/sindri.md), com jobs assíncronos (provisionar leva minutos):

| Endpoint | Método | Descrição |
| :-- | :-- | :-- |
| `/api/v1/stamps` | GET | Lista Stamps + phase + capacidade. |
| `/api/v1/stamps/{id}/capacity` | GET | Capacidade (consumido pelo Vanir/Placement). |
| `/api/v1/stamps/provision` | POST | Cria CR `Stamp`; retorna `202 {job_id}`. |
| `/api/v1/stamps/{id}/drain` | POST | Inicia Draining (detalhado na SPEC-035). |
| `/api/v1/jobs/{job_id}` | GET | Status do job de provisionamento. |

- **Eventos Kafka (AsyncAPI):**

| Tópico | Chave | Evento | Publicador → Consumidores |
| :-- | :-- | :-- | :-- |
| `bifrost.infra.stamps` | `stamp_id` | `StampReady`, `StampDegraded`, `StampDraining`, `StampTerminated` | Sindri → Vanir (catálogo), Heimdall, Portal |
| `bifrost.topology.cells` | `cell_id` | `CellUp`, `CellDown` (payload: `cell_id`, `stamp_id`, `tenant`, `endpoints`, `phase`) | Brokkr → Vanir, Heimdall (fluxo 11.2 passo 4) |
| `bifrost.topology.placements` | `merchant_id` | `HomeAssigned` | Vanir → Brokkr (gatilho de criação/reutilização de Cell) |

  O Vanir permanece fonte de verdade do catálogo: ao consumir `CellUp`, materializa a topologia e emite `MasterDataChanged` quando aplicável. Operadores publicam com o mesmo padrão Kafka publish + fallback (buffer local em PG/CR status quando Kafka indisponível).

- **ISO 8583:** N/A — provisionamento de infraestrutura.

## 8. Modelo de Dados

Estado primário vive nos **CRs (etcd)**; o Sindri mantém registro durável no PostgreSQL Global:

```sql
CREATE TABLE stamp_registry (
    stamp_id     VARCHAR(36) PRIMARY KEY,
    region       VARCHAR(24) NOT NULL,
    provider     VARCHAR(12) NOT NULL,
    phase        VARCHAR(16) NOT NULL,      -- espelho do status.phase
    capacity_pct SMALLINT,
    cells_count  INTEGER NOT NULL DEFAULT 0,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE provisioning_jobs (
    job_id     UUID PRIMARY KEY,
    kind       VARCHAR(16) NOT NULL,        -- STAMP_CREATE | STAMP_DRAIN | STAMP_DESTROY
    stamp_id   VARCHAR(36),
    state      VARCHAR(16) NOT NULL,        -- PENDING | RUNNING | SUCCEEDED | FAILED
    detail     JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    finished_at TIMESTAMPTZ
);

CREATE TABLE sindri_leader_lease (
    lock_name  VARCHAR(40) PRIMARY KEY,
    holder     VARCHAR(64) NOT NULL,
    heartbeat  TIMESTAMPTZ NOT NULL         -- renovação a cada 5s; takeover após 15s
);
```

Retenção: `provisioning_jobs` 1 ano (auditoria de mudanças de infraestrutura); `stamp_registry` é estado vivo.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Cell `Running` a partir do CR (P95) | < 5 min |
| Stamp `Ready` a partir do provision (P95) | < 60 min |
| Reconcile latency (evento → ação) P99 | < 30s |
| Detecção/correção de drift | ciclo de 6h (herdado do v1) |
| Disponibilidade da API de capacidade | 99.9% (Vanir degrada para cache 5 min) |

## 10. Segurança

- **RBAC K8s mínimo:** Sindri com ClusterRole restrita a `sindri.bifrost.io/*`, Crossplane claims e leitura de nodes; Brokkr restrito a namespaces `cell-*` + seus CRDs; nenhum operador lê Secrets de outra Cell.
- **Webhooks com TLS** emitido via cert-manager/Svalinn Issuer ([SPEC-030](SPEC-030-svalinn-pki-componentes.md)).
- **Isolamento de tenant:** NetworkPolicy default-deny é parte obrigatória do template — Cell sem policy não atinge `Running` (validação no reconciler).
- **Two-person rule** para operações destrutivas (`drain`, `destroy`): exigem aprovação registrada no job (dois operadores distintos), conforme modelo de ameaças da SPEC-004.
- Credenciais de nuvem do Crossplane no Vault; nunca em CRs ou ConfigMaps.

## 11. Observabilidade

- **Métricas:** `sindri_active_stamps{region,phase}`, `sindri_global_capacity_pct`, `sindri_provision_duration_seconds`, `sindri_drift_events_total`, `sindri_job_failures_total`, `brokkr_cells{phase}`, `brokkr_reconcile_total{result}`, `brokkr_reconcile_duration_seconds`, `brokkr_render_duration_ms`, `brokkr_webhook_denials_total{rule}`, `cnpg_cluster_status` (por Cell).
- **Alertas:** reconcile em erro contínuo > 15 min (P2); Cell `Failed`/`Degraded` > 5 min (P1); Stamp `Bootstrapping` > 90 min (P2); drift não corrigido (P2); webhook indisponível (P1 — bloqueia admissão).
- **Eventos K8s** padrão (`SyncSuccess`/`SyncFailed`) + logs JSON com `stamp_id`/`cell_id`/`trace_id`; dashboards **Bifrost Global** e **Capacity Planning** ([`v2/operations/dashboards.md`](../../v2/operations/dashboards.md)).

## 12. Critérios de Aceite

```gherkin
Cenário: Provisionamento de Cell a partir do HomeAssigned
  Dado um Stamp em phase Ready com capacidade disponível
  Quando o evento HomeAssigned do merchant "M-123" é consumido pelo Brokkr
  Então um CR Cell "cell-m123-01" é criado com o Cell Template
  E o namespace contém Deployment huginn-core, Cluster CloudNativePG com 2 instâncias,
    HPA, PDB, ResourceQuota e NetworkPolicies default-deny
  E a Cell atinge phase Running em menos de 5 minutos
  E o evento CellUp é publicado em bifrost.topology.cells

Cenário: Imutabilidade do tenant da Cell
  Dado uma Cell Running com spec.tenant "merchant-123"
  Quando um operador tenta alterar spec.tenant para "merchant-999"
  Então o validating webhook rejeita a alteração
  E o contador brokkr_webhook_denials_total é incrementado

Cenário: Finalizer garante limpeza ordenada
  Dado uma Cell Running com tráfego ativo
  Quando o CR Cell é deletado
  Então o finalizer drena o tráfego, dispara backup final do PostgreSQL
    e publica CellDown antes da remoção do namespace
  E nenhum recurso órfão permanece no Stamp

Cenário: Stamp atinge Ready e é anunciado
  Dado um POST /api/v1/stamps/provision aceito com job_id
  Quando o cluster é criado e o bootstrap (Brokkr, Dragonfly, ingress, Svalinn Issuer) conclui
  E o Validator ID do Stamp é emitido pelo Svalinn
  Então o Stamp transita Provisioning → Bootstrapping → Ready
  E o evento StampReady é publicado em bifrost.infra.stamps
  E GET /api/v1/stamps/{id}/capacity passa a responder para o Vanir

Cenário: Stamp Capped não aceita novas Cells
  Dado um Stamp com capacidade acima do limite (phase Capped)
  Quando o Brokkr recebe HomeAssigned apontando para esse Stamp
  Então a criação da Cell é recusada e o evento é reencaminhado ao Vanir para replacement
  E nenhum CR Cell é criado no Stamp Capped

Cenário: Reconciliação idempotente após restart do operador
  Dado 10 Cells Running e o pod do Brokkr reiniciado
  Quando o operador reassume via leader election
  Então a reconciliação completa não gera nenhuma mudança (no-op)
  E nenhum evento CellUp duplicado é publicado
```

## 13. Plano de Entrega

1. **Fatia 1 — CRD Cell + Brokkr mínimo:** CRD, reconciler com template parcial (namespace + Deployment + quotas), status/conditions.
2. **Fatia 2 — Cell Template completo:** CloudNativePG, NetworkPolicies, HPA/PDB, finalizers, webhooks.
3. **Fatia 3 — Eventos:** `CellUp`/`CellDown` no Kafka + consumo de `HomeAssigned`; integração com Vanir/Heimdall em staging.
4. **Fatia 4 — CRD Stamp + Sindri:** reconciler com Crossplane/CAPI (dev: cluster kind/k3d como "cloud"), máquina de estados, `StampReady`, registro em PG.
5. **Fatia 5 — API REST do Sindri:** capacidade, provision/drain com jobs, two-person rule.

- **DoR:** SPEC-003 entregue (K8s + Kafka + PG Global); golden template Go (SPEC-002) com esqueleto de operador; CloudNativePG instalado no cluster de referência.
- **DoD:** cenários Gherkin automatizados (envtest + cluster efêmero em CI); fluxo 11.2 passos 3–4 demonstrado ponta a ponta; RBAC revisado; dashboards e alertas publicados.

## 14. Referências

- **Fontes v1:** `v1/Bifrost/docs/components/bifrost-controller.md` (CRDs, conditions, máquina de manutenção) · `v1/Sindri/docs/components/` (`sindri-controller.md` — estados do Stamp e leader lease; `sindri-core.md` — camadas Intent/Translation/Execution e drift; `sindri-api.md` — jobs assíncronos) · `v1/Brokkr/docs/components/` (`brokkr-controller.md` — CRD Cell, finalizers, SSA; `brokkr-core.md` — cálculo de quotas e Cell Stamp; `brokkr-api.md` — webhooks) · `v1/Bifrost/docs/bifrost-provisioning-plan.md` (blueprint multi-cloud).
- **Documentos v2:** [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/services/brokkr.md`](../../v2/services/brokkr.md) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.2) · [`v2/operations/dashboards.md`](../../v2/operations/dashboards.md) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
