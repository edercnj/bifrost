# Brokkr: Operador Local de Células

**Módulo:** Brokkr
**Tipo:** Kubernetes Operator (Go 1.22+)
**Versão:** 3.0.0
**Propósito:** Gerenciador local de ciclo de vida de Cells (Unidades de Negócio) dentro de um Infrastructure Stamp.

---

## Posição na Plataforma

O Brokkr é o "zelador autônomo" de um **Infrastructure Stamp** (Cluster Kubernetes + YugabyteDB). Opera como Operador Local subordinado ao **Sindri** (Operador Global), implementando a **Arquitetura Celular** de Bifrost:

```
┌─ Global Scope ──────────────────┐
│  Sindri (Global Operator)       │
│  Cria Stamps físicos            │
│                                 │
│  ┌─ Local Scope (Stamp) ───────┐│
│  │ Brokkr (Local Operator)      ││
│  │ Cria Cells lógicas           ││
│  │ ├─ Cell-01 (Huginn + DB)    ││
│  │ ├─ Cell-02 (Huginn + DB)    ││
│  │ └─ Cell-03 (Huginn + DB)    ││
│  └──────────────────────────────┘│
└─────────────────────────────────┘
```

**Restrição crítica:** O Brokkr gerencia APENAS células dentro de um Stamp. Não tem visibilidade nem permissão sobre outros Stamps (blast radius limitado). Para provisionar novos Stamps, apenas o Sindri pode atuar.

---

## Componentes

### 1. Brokkr Operator (Controller Manager)

**Localização:** Deployment no namespace `bifrost-system`
**Responsabilidade:** Loop principal de reconciliação. Monitora CRDs `Cell` e `CellAutoscaler`, orquestra sub-componentes, garante convergência de estado.

**Stack:** Go 1.22+ | Operator SDK 1.31+ | Kubebuilder | controller-runtime

**Funções Chave:**
- Observa mudanças em `Cell` e `CellAutoscaler` (watch)
- Invoca reconciliadores para garantir estado desejado (Spec) = estado atual
- Gerencia Finalizers para limpeza de recursos ao deletar Cells
- Mantém Status subresource atualizado com condições (Ready, Provisioning, Failed)

### 2. Brokkr Reconciler (Brain)

**Tipo:** Componente lógico interno do Operator
**Responsabilidade:** Cérebro decisório. Executa lógica de decisão: compara métricas (TPS/CPU) com políticas (Thresholds), verifica Safety Rails (Cooldown, Stamp Cap), decide se Mitose é necessária.

**Algoritmo de Decisão (Mitose):**
```
1. Detecta trigger (métrica exceede threshold)
2. Verifica Stamp Cap (máx. cells atingido?)
3. Verifica Cool-down (tempo desde última escala?)
4. Valida janela estável (pico sustentado > 60s?)
5. Se tudo OK → Autoriza Mitose
6. Senão → Log e aguarda próxima avaliação
```

### 3. Brokkr Forge (Builder)

**Tipo:** Pacote/biblioteca interna
**Responsabilidade:** Motor de provisionamento transacional. Cria Namespaces, provisiona usuários/schemas no YugabyteDB, cria Secrets e Deployments de forma **atômica** (tudo-ou-nada).

**Fluxo Atômico:**
- Identidade: Cria Namespace `bifrost-cell-NN`
- Dados: Cria Role, Schema e credenciais no YugabyteDB
- Compute: Deploy StatefulSets (Huginn + Yggdrasil sidecar)
- Rede: Cria Services, Ingress, VirtualService (Istio)
- Publicação: Registra no Heimdall apenas após Readiness Probe OK

### 4. Brokkr Metrics Server

**Tipo:** Sidecar/library embarcado no Operator
**Responsabilidade:** Expõe métricas customizadas de operação (erros, duração de Mitose, saturação do Stamp) para o Prometheus em `/metrics:8080`.

**Métricas Críticas:**
- `brokkr_reconcile_duration_seconds` — latência de loop
- `brokkr_provisioning_errors_total` — falhas de criação
- `brokkr_active_ubcs` — células ativas agora
- `brokkr_stamp_saturation_ratio` — % de ocupação vs. Cap

---

## Fluxos Principais

### Fluxo 1: Escala Automática (Mitose)

```mermaid
sequenceDiagram
    participant Prometheus
    participant Brokkr Reconciler
    participant K8s API
    participant YugabyteDB
    participant Heimdall

    loop Monitoring (10s)
        Brokkr Reconciler->>Prometheus: Query TPS > threshold?
        Prometheus-->>Brokkr Reconciler: Cell-01: 350 TPS (Alert)
    end

    Note over Brokkr Reconciler: Safety checks (Cooldown, Cap) passed

    Brokkr Reconciler->>K8s API: Create Namespace(Cell-02)
    Brokkr Reconciler->>YugabyteDB: Create User/Schema
    YugabyteDB-->>Brokkr Reconciler: OK
    Brokkr Reconciler->>K8s API: Create Secret + Deployments
    K8s API-->>Brokkr Reconciler: Running

    loop Health Check
        Brokkr Reconciler->>K8s API: Watch Pod Status (Cell-02)
        K8s API-->>Brokkr Reconciler: Ready
    end

    Brokkr Reconciler->>Heimdall: Register_Topology(Cell-02)
    Heimdall-->>Brokkr Reconciler: Topology Updated
    Note over Brokkr Reconciler: Cell-02 Active. Entering Cooldown.
```

### Fluxo 2: Estratégias de Dados

**Fresh Start (Padrão):**
- Nova Cell nasce vazia
- Heimdall roteia novos clientes/transações para esta unidade
- Uso: crescimento orgânico, picos de demanda

**Cell Splitting (Avançado):**
- Detecta hotspot (Tenant saturando uma Cell)
- Brokkr provisiona Cell nova + emite evento `CellReady` no RabbitMQ
- Vanir (Placement Engine) consome evento, decide realocação
- Heimdall atualiza mapa global de roteamento
- YugabyteDB compartilhado = zero cópia de dados, consistência imediata

### Fluxo 3: Reconciliação Contínua (Self-Healing)

```
Estado Desejado (CRDs)
         ↓
  [Brokkr Reconciler]
         ↓
Observa Estado Atual (K8s API) ← Usuário deleta Service acidentalmente
         ↓
  [Diff Detectado]
         ↓
  Recria Service conforme Spec
```

---

## Modelo de Dados (CRDs)

### Cell (Unidade de Negócio)

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: Cell
metadata:
  name: cell-merchant-123
  namespace: bifrost-system
spec:
  tenant: "merchant-123"      # Identificador único do tenant
  version: "3.0.0"             # Versão de Huginn
  tier: "Gold"                 # Afeta quotas/isolamento
  region: "sa-east-1"         # Localização geográfica
  resources:
    replicas: 3
    components:
      huginn:
        cpu: "1000m"
        memory: "2Gi"
      sidecar:
        cpu: "500m"
        memory: "1Gi"
status:
  phase: "Running"             # Provisioning | Running | Failed | Terminating
  observedGeneration: 12
  conditions:
    - type: Ready
      status: "True"
      lastTransitionTime: "2026-02-16T10:00:00Z"
  endpoints:
    grpc: "cell-123.bifrost.svc:50051"
```

**Ciclo de Vida da Célula:**
```
Provisioning → Active → Draining → Terminated
      ↓         ↓         ↓
  Fallha   Escala OK   Rebalanceamento
```

### CellAutoscaler (Política de Escala)

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: CellAutoscaler
metadata:
  name: regional-policy-br
  namespace: bifrost-system
spec:
  targetRef:
    kind: Cell
  metrics:
    - type: TPS
      threshold: 300          # Transações/segundo
    - type: Resource
      resource: cpu
      targetAverageUtilization: 80
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60  # Anti-flapping
      policies:
        - type: Pods
          value: 1
          periodSeconds: 600  # Cool-down: max 1 cell a cada 10 min
    maxCellsPerStamp: 50      # Stamp Cap (trava física)
```

---

## Configuração

| Variável | Tipo | Padrão | Descrição |
|----------|------|--------|-----------|
| `ENABLE_LEADER_ELECTION` | Bool | `true` | HA: apenas uma réplica reconcilia |
| `MAX_CONCURRENT_RECONCILES` | Int | `5` | Threads paralelas de worker |
| `WEBHOOK_PORT` | Port | `9443` | Validating/Mutating webhooks |
| `METRICS_PORT` | Port | `8080` | Prometheus `/metrics` |

**Helm Values (Exemplo):**
```yaml
brokkr:
  replicas: 2              # HA: 2 instances com leader election
  image: bifrost/brokkr:v3.0.0
  resources:
    requests:
      memory: 256Mi
      cpu: 250m
    limits:
      memory: 512Mi
      cpu: 500m
  prometheus:
    enabled: true
    serviceMonitor: true   # Prometheus Operator
```

---

## ADRs Relacionadas

- **ADR-OPS-001:** Loop de Reconciliação do Brokkr
- **ADR-OPS-002:** Estratégia de Observabilidade do Operador
- **ADR-OPS-003:** Especificação CRD Cell
- **ADR-OPS-004:** Especificação CRD CellAutoscaler
- **ADR-OPS-005:** Eventos de Ciclo de Vida (RabbitMQ)

---

## Segurança e Resilência

### Safety Rails (Proteção contra Over-provisioning)

1. **Stamp Cap:** Limite máximo de cells (ex: 50). Brokkr para Mitose ao atingir.
2. **Cool-down Period:** 10 minutos de silêncio após escala para estabilizar carga.
3. **Anti-Flapping:** Exige sustentação > 60s antes de autorizar escala.
4. **Fail-Static:** Se Prometheus falhar (cegueira total), Brokkr congela escala. **Impacto:** Sem elasticidade, mas transações (Huginn) continuam normalmente.

### RBAC

Brokkr roda com ServiceAccount privilegiado (`ClusterRole`):
- Gerenciar Namespaces
- Criar/Editar/Deletar Deployments, Services, Secrets, Ingresses
- **NUNCA** acesso a dados de negócio (conteúdo de tabelas)

### Self-Healing

Se recurso é deletado acidentalmente (Service, ConfigMap), próximo reconciliation loop detecta e recria conforme Spec. Recuperação automática em < 30s.

---

## Observabilidade

### Logs Estruturados (JSON)

```json
{
  "level": "info",
  "ts": 1678889991.532,
  "logger": "controllers.Cell",
  "msg": "Reconciling Cell",
  "reconcile_id": "7829-d829-1928",
  "cell_name": "cell-01",
  "event": "ScalingUp",
  "details": {
    "current_tps": 350,
    "threshold": 300
  }
}
```

### Eventos Kubernetes

Cada operação (ScalingUp, ProvisioningFailed, etc.) gera `kubernetes.io/events` visível via `kubectl get events`.

### Métricas Prometheus

Expostas em `/metrics:8080`:
- Latência de reconciliação
- Taxa de erros de provisionamento
- Células ativas vs. Cap
- Saturação do Stamp

---

## Referências

- **EPIC-001:** Visão Global da Plataforma Bifrost
- **STORY-BRK-001:** Operador e CRDs
- **STORY-BRK-002:** Forge e Provisionamento
- **STORY-BRK-003:** Cell Splitting
- **Regra 20:** Desenvolvimento de Operadores Kubernetes (Go)
- **Regra 05:** Arquitetura Celular & Hexagonal
- **Security Docs:** `/bifrost-v2/security/brokkr-security.md`

---

## Dependências Críticas

| Serviço | Criticidade | Falha | Mitigação |
|---------|------------|-------|-----------|
| **Prometheus** | CRÍTICA | Perda de auto-scaling | Fail-Static: congela escala |
| **YugabyteDB** | ALTA | Falha de provisionamento | Retry automático |
| **K8s API** | CRÍTICA | Incapacidade total | N/A (falha de Stamp) |
| **Heimdall** | MÉDIA | Cell invisível ao cliente | Retry com backoff |
| **Ingress Controller** | ALTA | Falha de exposição | Retry automático |

---

**Versão Atual:** 3.0.0 (Bifrost Chain Architecture)
**Última Atualização:** 2026-01-08
**Compatibilidade:** Heimdall v3.0, Sindri v3.0, Huginn v3.0+
