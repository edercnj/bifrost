---
id: sindri-architecture
title: Sindri — Arquitetura Global do Provisionador de Infraestrutura
type: Architecture-Global
version: 3.0.0
compatibility: ["vanir-v3.0", "bifrost-v3.0", "heimdall-v3.0"]
tech_stack: ["Java 21", "Go 1.22", "Crossplane 1.15.2", "Terraform 1.9.4", "Stamp API (CAPI) 1.7.2", "Prometheus 2.50.1", "Thanos 0.35.1", "YugabyteDB 2.20.2"]
status: Final
---

# Sindri: Global Infrastructure Provisioner

**Tipo:** Global Infrastructure Provisioner / Multi-Stamp Orchestrator
**Responsabilidade:** Provisionar Stamps Kubernetes, Redes e Bancos de Dados quando a capacidade regional se esgota
**Escopo:** Control Plane Global (Multi-Region, Multi-Cloud)

## 1. Posição na Plataforma

Sindri situa-se no **topo da hierarquia arquitetural do Bifrost**:

```
┌─────────────────────────────────────────────┐
│   SINDRI (Global Control Plane)             │  ← Você está aqui
│   Provisiona Stamps (infra física)          │
└────────────────┬────────────────────────────┘
                 │
    ┌────────────┴────────────┐
    │                         │
    ▼                         ▼
  Stamp 1                   Stamp 2
  (Regional Cluster)        (Regional Cluster)
  │                         │
  ├─ Brokkr (Local Ops) ├─ Brokkr (Local Ops)
  ├─ Business Services  ├─ Business Services
  └─ PostgreSQL         └─ PostgreSQL
```

Veja [../../../PLATFORM-ARCHITECTURE.md](../../../PLATFORM-ARCHITECTURE.md) para contexto completo da plataforma.

## 2. Componentes da Arquitetura

### 2.1 Sindri Controller (The Architect)

**Stack:** Go 1.22 + Operator Pattern
**Responsabilidade:** Loop de controle global que monitora capacidade regional, decide quando escalar e orquestra pipelines de infraestrutura

```
Thanos (Métricas Globais)
    ↓
Sindri Controller ← monitora occupancy
    ↓
Crossplane + CAPI ← provisiona recursos
    ↓
YugabyteDB Global ← persiste estado
```

**Funções:**
- Monitorar ocupação agregada de todos os Brokkrs por região (via Thanos Federation)
- Decidir quando iniciar provisionamento ("Trigger": se Ocupação Regional > 80%)
- Orquestrar pipeline de criação ("The Forge") com máquina de estados (Draft → Provisioning → Bootstrapping → Ready → Draining → Destroyed)
- Manter Leader Election via YugabyteDB (Raft consensus, TTL de 30s)
- Implementar elasticidade infinita com limites de custo

### 2.2 Sindri API (The Interface)

**Stack:** Java 21 + Quarkus
**Responsabilidade:** Porta de entrada para gestão de infraestrutura via SREs e CLI

**Endpoints gRPC:**
- `ForceRotation(stamp_id, reason)` → inicia rotação Blue/Green
- `ApplyPolicy(InfrastructurePolicy)` → aplica políticas de escala
- `EmergencyHalt()` → para imediatamente provisionamento

**Implementação:** Valida quotas, enfileira jobs, expõe métricas de provisionamento

### 2.3 Persistência via Yggdrasil Sidecar

**Stack:** Java 21 + Quarkus (Universal Data Agent)
**Responsabilidade:** Abstrai conexão com YugabyteDB Global, gerencia autenticação e retries

**Fluxo:**
```
Sindri Controller → localhost:50051 (gRPC) → Yggdrasil Sidecar
                                                    ↓
                                            YugabyteDB Global
                                                    ↓
                                        (Tabelas BLOB: sindri.terraform_state)
```

### 2.4 Stack Tecnológico Detalhado

| Domínio | Componente | Tecnologia | Justificativa |
|---------|-----------|-----------|---------------|
| Orquestração de Nuvem | Crossplane | v1.15+ | Gerencia recursos (VPC, NAT, EKS) via manifestos K8s |
| Ciclo de Vida do K8s | Cluster API (CAPI) | v1.7+ | Cria/escala/atualiza clusters declarativamente |
| Loop de Controle | Sindri Controller | Go 1.22 | Monitora capacidade, dispara provisionamento |
| API de Gestão | Sindri API | Java 21/Quarkus | Interface REST/gRPC para SREs |
| Persistência de Estado | Yggdrasil Sidecar | Java 21/Quarkus | Centraliza conexão com YugabyteDB Global |
| Agregação de Métricas | Thanos | v0.35+ | Visão global de ocupação regional |
| Leader Election | YugabyteDB Global | v2.20+ | Eleição distribuída com Raft |

## 3. Fluxos Principais

### 3.1 The Forge: Pipeline de Criação de Stamp

```mermaid
sequenceDiagram
    participant Metrics as "📊 Thanos"
    participant Sindri as "🔥 Controller"
    participant Cloud as "☁️ Cloud API"
    participant K8s as "⚙️ Novo Stamp"
    participant Brokkr as "🔨 Brokkr Local"

    loop Monitoramento (a cada 30s)
        Sindri->>Metrics: GetRegionalCapacity(region="br-east")
        Metrics-->>Sindri: 92% Ocupado
    end

    rect rgb(240, 248, 255)
        Note over Sindri: Trigger: Capacidade > 80%
        Sindri->>Cloud: CreateVPC() + CreateEKS()
        Cloud-->>Sindri: Kubeconfig OK
    end

    rect rgb(255, 250, 230)
        Note over K8s: Fase 2: Instalação de Dados
        Sindri->>K8s: Deploy(yugabyte-operator)
        K8s->>K8s: Provisionando YugabyteDB...
    end

    rect rgb(230, 255, 230)
        Note over Sindri: Fase 3: Bootstrap
        Sindri->>K8s: Helm Install(Brokkr, Ingress, Prometheus)
        K8s-->>Brokkr: Start Process
        Brokkr->>Sindri: Heartbeat("Ready & Empty")
    end

    Sindri->>Metrics: RegisterNewCapacity(+50 Cells)
```

**Estados do Stamp:**
1. **Draft** → Planejado mas não existe
2. **Provisioning** → Criando VPC, EKS (15 min)
3. **Bootstrapping** → Instalando YugabyteDB, Brokkr, Prometheus
4. **Ready** → Aceitando novas Cells
5. **Draining** → Evacuando cargas, para de aceitar novas Cells
6. **Destroyed** → Recursos removidos

### 3.2 Integração com Brokkr, Vanir e Heimdall

```mermaid
sequenceDiagram
    participant Vanir as "Vanir (Placement)"
    participant Sindri as "🔥 Sindri"
    participant Brokkr as "🔨 Brokkr Local"
    participant Heimdall as "🌍 Heimdall Global"

    Vanir->>Sindri: CheckStampCapacity(tenant)
    Sindri->>Sindri: Avalia capacidade
    alt Há capacidade disponível
        Sindri->>Brokkr: Create Cell/Namespace
        Brokkr-->>Sindri: Cell criada em Stamp-X
    else Sem capacidade
        Sindri->>Sindri: Inicia The Forge
        Sindri-->>Vanir: Stamp criado (em 15 min)
    end

    Sindri->>Heimdall: UpdateTopology(nova capacidade)
    Heimdall-->>Vanir: Rotas atualizadas
```

### 3.3 Stamp Rotation (Blue/Green)

**Cenário:** Atualizar Kubernetes de v1.29 para v1.30

```mermaid
sequenceDiagram
    participant Sindri as "🔥 Sindri"
    participant API as "☁️ Cloud"
    participant Old as "Stamp V1 (Blue)"
    participant New as "Stamp V2 (Green)"

    rect rgb(230, 255, 230)
        Note over Sindri, New: Fase 1: Criação
        Sindri->>API: CreateStamp(version="1.30")
        API-->>Sindri: Stamp V2 OK
        Sindri->>New: Bootstrap Brokkr
        New-->>Sindri: Ready to Serve
    end

    rect rgb(255, 250, 230)
        Note over Sindri, Old: Fase 2: Drenagem
        Sindri->>Old: SetState(DRAINING)
        Old->>Old: Stop Accepting New Cells
        Old->>New: Migrate Traffic (GSLB)
        loop Até Cell Count = 0
            Old->>Sindri: Check Progress
        end
    end

    rect rgb(255, 230, 230)
        Note over Sindri: Fase 3: Destruição
        Sindri->>Old: Verify(CellCount == 0)
        Note over Sindri: Grace Period: 1h
        Sindri->>API: DestroyStamp(V1)
        API-->>Sindri: Resources Deleted
    end
```

**Garantias de Segurança:**
- YugabyteDB do Stamp V1 é **DESTRUÍDO** junto com cluster
- Apenas destruir quando: CellCount == 0 E Replication Lag = 0 por 1 min
- Stamp V2 nasce com YugabyteDB **NOVO e VAZIO**

## 4. Modelo de Dados (CRDs e Recursos)

### 4.1 InfrastructurePolicy

Define regras de escala para uma região:

```yaml
apiVersion: sindri.io/v1alpha1
kind: InfrastructurePolicy
metadata:
  name: policy-brazil-south
spec:
  region: aws-sa-east-1
  stampTemplate: stamp-size-m
  scaling:
    minStamps: 2               # HA: mínimo 2 (RTO zero se um cair)
    maxStamps: 10              # Teto de custo
    scaleUpThreshold: 80       # % occupação
  maintenance:
    window: "Sun:02:00-06:00"
    strategy: "BlueGreen"
```

### 4.2 StampStatus (Read-Only)

Reflete estado atual da frota:

```yaml
status:
  totalStamps: 3
  totalCapacity: 150 Cells
  usedCapacity: 112 Cells (74%)
  stampsPerStatus:
    stamp-br-01:
      state: Ready
      version: "1.29"
      cellCount: 50
    stamp-br-02:
      state: Ready
      version: "1.29"
      cellCount: 50
    stamp-br-03:
      state: Provisioning
      version: "1.30"
      cellCount: 0
```

### 4.3 Composição de um Stamp (Unidade Física)

```
📦 Infrastructure Stamp
├── 🌐 Rede (Network Layer)
│   ├── VPC dedicada
│   ├── 3 Subnets Privadas
│   ├── 3 Subnets Públicas
│   └── NAT Gateways redundantes
├── ⚙️ Compute (Compute Layer)
│   ├── EKS/AKS Kubernetes (v1.29+)
│   ├── Node Groups Auto-Scaling (3-50 nós)
│   └── Base Apps:
│       ├── Brokkr Operator
│       ├── Ingress Controller
│       ├── SPIRE Agent (mTLS)
│       ├── Fluentd (Logs)
│       ├── Keycloak (IAM)
│       └── Prometheus Stack (HA Local)
└── 💾 Dados (Data Layer)
    └── YugabyteDB (3-9 nós i3.xlarge)
```

## 5. Configuração

### 5.1 Variáveis de Ambiente (Controller)

```properties
# Credenciais Cloud
AWS_ACCOUNT_ID=123456789
AWS_REGION=us-east-1
CLOUD_CREDENTIALS_PATH=/var/secrets/aws

# Estado Global
YUGABYTE_ENDPOINT=yb-global-1.bifrost:5433
YUGABYTE_CA_CERT=/var/secrets/yb-ca.crt

# Decisão de Escala
REGION_OCCUPANCY_THRESHOLD_PERCENT=80
MIN_STAMPS_PER_REGION=2
MAX_STAMPS_PER_REGION=10
PROVISIONING_TIMEOUT_MINUTES=30

# Leader Election
LEADER_ELECTION_TTL_SECONDS=30
LEADER_ELECTION_RENEW_DEADLINE_SECONDS=10

# Observabilidade
THANOS_QUERY_ENDPOINT=http://thanos-querier:10902
OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4317
```

### 5.2 Configuração de T-Shirt Sizing

| Tamanho | Nós K8s | BD (YugabyteDB) | Capacidade |
|---------|---------|-----------------|-----------|
| **S** | 3 (m5.xlarge) | 3 (i3.xlarge) | ~10 Cells |
| **M** | 10 (m5.2xlarge) | 5 (i3.2xlarge) | ~30 Cells |
| **L** | 50 (m5.4xlarge) | 9 (i3.4xlarge) | ~100 Cells |

## 6. Resiliência e High Availability

### 6.1 Leader Election Distribuída

O Sindri rodando em múltiplas regiões usa **YugabyteDB Global com Raft consensus**:

```
┌─────────────────────────────────────┐
│ Global Control Plane                 │
│                                      │
│  ┌──────────────┐                    │
│  │ Region: US   │ ← Leader (Writes)  │
│  │ Sindri A     │                    │
│  └──────────────┘                    │
│         ↑ Heartbeat                  │
│         │ (a cada 10s)              │
│  ┌──────┴─────────┐                  │
│  │  Region: BR    │                  │
│  │  Sindri B      │ ← Follower       │
│  │  (Standby)     │                  │
│  └────────────────┘                  │
│                                      │
│  YugabyteDB Global (3 Nós, Raft)    │
│  sindri_leader_lease table           │
└─────────────────────────────────────┘
```

**Mecanismo:**
1. Sindri A adquire Lease (tabela `sindri_leader_lease`, TTL=30s)
2. Renova heartbeat a cada 10s
3. Se falhar por 3 batidas (30s), Sindri B detecta expiração
4. Sindri B adquire Lease atomicamente e assume controle
5. **RPO = 0** (replicação síncrona)

### 6.2 Genesis (Bootstrap do Primeiro Stamp)

```mermaid
graph TD
    Engineer(("👷 Humans")) -->|Terraform Local| Mgmt1["Genesis Stamp (Manual)"]
    Mgmt1 -.->|Installs| YB1[("YB Global (Seed)")]
    Mgmt1 -.->|Installs| Sindri1["🔥 Sindri V1"]

    Sindri1 --> |Provisions| Mgmt2["Production Stamp MGMT-01"]
    Mgmt2 -.->|Joins| YB2[("YB Global (Prod)")]
    Mgmt2 -.->|Runs| Sindri2["🔥 Sindri V2"]

    YB1 <-->|Replication| YB2
    Sindri1 -.->|"Transfers Lease"| Sindri2
    Engineer --> |"3. Destroys"| Mgmt1

    style Mgmt1 fill:#ffe0b2
    style Mgmt2 fill:#c8e6c9
```

## 7. Governança e Operação

### 7.1 Políticas de Limite (Budget Cap)

Antes de criar novo Stamp:

```
Trigger: Capacity > 80%
    ↓
Check: Max Stamps (Count < maxStamps per region?)
    ↓
Check: Budget API (Cost < Budget?)
    ↓
✅ Provisioning Approved OU ❌ Blocked
```

### 7.2 Multi-Cloud Strategy

```yaml
apiVersion: sindri.bifrost.io/v1
kind: Stamp
metadata:
  name: stamp-br-east-01
spec:
  size: M
  cloud:
    provider: aws              # aws | gcp | azure
    region: sa-east-1
  kubernetes:
    version: "1.29"
    nodeGroups:
      - name: workers
        instanceType: auto     # Resolvido para m5.2xlarge (AWS)
        scaling:
          min: 10
          max: 50
  database:
    type: yugabytedb
    nodes: 5
```

**Providers Suportados:**

| Provider | Status | K8s | BD | Notas |
|----------|--------|-----|----|----|
| AWS | ✅ Production | EKS 1.29+ | YugabyteDB | Provider primário |
| GCP | ⚠️ Beta | GKE 1.29+ | YugabyteDB | Sem RDS fallback |
| Azure | ⚠️ Alpha | AKS 1.29+ | YugabyteDB | Testing in progress |
| On-Prem | 🔄 Roadmap | Kubernetes vanilla | YugabyteDB | Enterprise future |

### 7.3 Emergency Evacuation

Se uma região inteira falhar:

```bash
# 1. Marcar todos os Stamps como Unhealthy
sindri evacuate --region us-east-1

# 2. Remove rotas DNS imediatamente (Heimdall)
# 3. Tráfego desviado para outras regiões

# 4. Quando região retorna
sindri restore --region us-east-1
# Health checks progressivos reativam Stamps
```

## 8. Observabilidade

### 8.1 Métricas de Provisionamento

| Métrica | Tipo | Descrição |
|---------|------|-----------|
| `sindri_stamp_provisioning_seconds` | Histogram | Tempo total (Cloud + Bootstrap) |
| `sindri_cloud_api_errors_total` | Counter | Falhas AWS/Azure/GCP API |
| `sindri_global_capacity_usage_ratio` | Gauge | % de ocupação global |
| `sindri_stamp_health_status` | Gauge | Status saúde (0=Down, 1=Up) |
| `sindri_active_stamps` | Gauge | Contagem por região |

### 8.2 Logs Estruturados (JSON)

```json
{
  "timestamp": "2026-02-16T10:00:00Z",
  "level": "info",
  "component": "sindri-controller",
  "event": "stamp_created",
  "stamp_id": "stamp-br-04",
  "provider": "aws",
  "region": "sa-east-1",
  "duration_seconds": 850,
  "trace_id": "abc123def456"
}
```

## 9. ADRs Relacionadas

| ID | Título | Resumo |
|----|--------|--------|
| [ADR-SIN-001](../../adrs/ADR-SIN-001.md) | Stamp Isolation | Unidade de escala é o Stamp (isolado), não o nó |
| [ADR-SIN-002](../../adrs/ADR-SIN-002.md) | Crossplane Core | Universal Cloud API para AWS/Azure/GCP |
| [ADR-SIN-003](../../adrs/ADR-SIN-003.md) | Immutable Stamps | Clusters nunca atualizados in-place (Blue/Green) |
| [ADR-SIN-004](../../adrs/ADR-SIN-004.md) | Global Control Plane | Sindri separado das transações (plano de dados) |
| [ADR-SIN-005](../../adrs/ADR-SIN-005.md) | The Forge Protocol | Máquina de estados determinística para criação |
| [ADR-SIN-006](../../adrs/ADR-SIN-006.md) | Thanos Aggregation | Métricas globais para decisão de scaling |
| [ADR-SIN-007](../../adrs/ADR-SIN-007.md) | YugabyteDB Global | Banco NewSQL distribuído geograficamente |
| [ADR-SIN-008](../../adrs/ADR-SIN-008.md) | Two-Person Rule | Operações destrutivas exigem aprovação dupla |
| [ADR-SIN-009](../../adrs/ADR-SIN-009.md) | Java API / Go Ops | API Java (enterprise), Controller Go (cloud-native) |

## 10. Referências

- **Platform Architecture:** [../../../PLATFORM-ARCHITECTURE.md](../../../PLATFORM-ARCHITECTURE.md)
- **Security:** [../../rules/21-security.md](../../rules/21-security.md)
- **Kubernetes:** [../../rules/23-kubernetes.md](../../rules/23-kubernetes.md)
- **Operators (Go):** [../../rules/20-k8s-operators.md](../../rules/20-k8s-operators.md)
- **Java Coding:** [../../rules/02-java-coding.md](../../rules/02-java-coding.md)
- **Stories:** [../stories/SIN-000/](../stories/SIN-000/)

---

**Última Atualização:** 2026-02-16
**Autor:** Technical Writer (AI)
**Status:** Final — Produção
