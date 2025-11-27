---
id: brokkr
title: Brokkr
type: Service-Spec (Operator)
version: 1.0.0
tech_stack: [ "Go 1.21", "Kubernetes Operator SDK", "Prometheus Client", "K8s Client-go" ]
domain: Infrastructure-Core
owners: [ "Platform Engineering Team" ]
status: Draft
---

# 🔨 Brokkr

**Tipo:** Especificação de Serviço (Operator)
**Versão:** 1.0.0
**Status:** Draft
**Escopo:** Local (Infrastructure Stamp)

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Brokkr** | Operador Local (Kubernetes Operator) responsável pelo ciclo de vida das Células (UBCs) dentro de um Stamp. |
| **Mitose** | Processo automatizado de criação de uma nova Célula (UBC) a partir de um modelo base, disparado por métricas de saturação. |
| **Reconciliation Loop** | Ciclo infinito onde o Brokkr compara o "Estado Desejado" (CRDs) com o "Estado Atual" (Cluster) para garantir convergência. |
| **UBC Template** | O "DNA" da célula. Conjunto de manifestos (Deployment, Service, ConfigMap) que define a arquitetura padrão de uma unidade de negócio. |
| **The Forge** | O pipeline atômico de provisionamento que cria Namespace, Banco de Dados e Cargas de Trabalho para uma nova célula. |
| **Stamp Cap** | Limite físico de células que um cluster pode comportar. Uma trava de segurança para impedir *over-provisioning*. |
| **Fresh Start** | Estratégia de dados onde novas células nascem vazias para absorver crescimento orgânico. |
| **Sindri** | O "Arquiteto". Operador Global ao qual o Brokkr é subordinado. O Sindri cria Stamps; o Brokkr cria Células. |

---

## 1. Sumário Executivo

O **Brokkr** é o componente de orquestração local da plataforma Bifrost. Ele opera como um "zelador autônomo" dentro de cada **Infrastructure Stamp**, garantindo que a capacidade de processamento (Células/UBCs) acompanhe a demanda transacional sem intervenção humana direta.

Diferente de sistemas de *Auto-Scaling* tradicionais (HPA) que apenas adicionam réplicas de pods, o Brokkr gerencia unidades lógicas completas. Ele não escala microsserviços; ele escala arquiteturas inteiras.

### Origem do Nome
> Na mitologia nórdica, **Brokkr** é o ferreiro anão que, junto com seu irmão Sindri, forjou o martelo Mjölnir e o anel Draupnir. Assim como o ferreiro lendário criava artefatos perfeitos e poderosos para os deuses, este componente "forja" as Células de Negócio (UBCs) com precisão, garantindo que cada nova unidade seja uma cópia perfeita e funcional da infraestrutura necessária para suportar o peso das transações.

### Pilares Estratégicos
1.  **Soberania Local:** Cada Brokkr é mestre de seu próprio cluster físico. Ele não depende de conectividade constante com o plano de controle global para curar ou escalar células locais.
2.  **Operação Declarativa:** O estado do sistema é definido por *Custom Resource Definitions* (CRDs). O Brokkr trabalha incessantemente para fazer a realidade (Cluster) coincidir com o desejo (Manifesto).
3.  **Segurança por Design:** A criação de infraestrutura é privilégio exclusivo do Brokkr. As células de aplicação (Huginn) são proibidas de se auto-replicarem, prevenindo ataques de *resource exhaustion*.

---

## 2. Stack Tecnológico

O Brokkr é um componente de infraestrutura crítica, construído sobre o ecossistema Cloud Native para máxima integração com o Kubernetes.

| Domínio | Componente | Tecnologia / Padrão | Justificativa Arquitetural |
| :--- | :--- | :--- | :--- |
| **Runtime** | **Linguagem** | **Go (Golang) 1.21** | Padrão da indústria para ferramentas Kubernetes. Tipagem forte e performance nativa. |
| **Framework** | **Operator SDK** | Kubebuilder / Controller-Runtime | Abstração robusta para gerenciamento de *Reconciliation Loops* e geração de CRDs. |
| **Integração** | **K8s Client** | client-go | Interação direta e performática com a API do Kubernetes para manipulação de recursos. |
| **Métricas** | **Observabilidade** | Prometheus Client | Consumo de métricas para decisão de escala (Mitose) e exposição de métricas operacionais. |
| **Database Ops** | **Driver** | YugabyteDB Go Driver | Necessário para provisionamento de usuários e schemas (DDL) durante a criação de células. |

---

## 3. Princípios e Arquitetura (Visão Estática)

O Brokkr reside dentro do cluster Kubernetes (Namespace de Admin) e atua como a autoridade local de infraestrutura.

### 3.1 Escopo e Hierarquia
O sistema segue uma hierarquia estrita para limitar o *Blast Radius*:
* **Global:** O **Sindri** gerencia Stamps (Clusters Físicos).
* **Local:** O **Brokkr** gerencia Células (Unidades Lógicas) dentro de um Stamp.
* **Isolamento:** O Brokkr A (no Stamp A) não tem visibilidade nem permissão sobre o Stamp B. Isso garante que um bug no operador não derrube a plataforma globalmente.

### 3.2 Anatomia do Operador

O Brokkr é composto por múltiplos loops de controle e servidores auxiliares rodando em um único Pod.

```mermaid
graph TB
    subgraph Pod ["📦 Brokkr Operator Pod"]
        style Pod fill:#e1f5fe,stroke:#01579b
        
        Manager["⚙️ Controller Manager"]
        Reconciler["🔄 Reconciler Loop"]
        Webhook["🛡️ Webhook Server (Validating)"]
        Metrics["📊 Metrics Server (:8080)"]
        
        Manager --> Reconciler
        Manager --> Webhook
        Manager --> Metrics
    end

    subgraph External ["Cluster Components"]
        API["☸️ K8s API Server"]
        Prom["🔥 Prometheus"]
    end

    Reconciler -- "Watch/Update" --> API
    Webhook -- "Intercept Create/Update" --> API
    Metrics -- "Scrape" --> Prom
```

### 3.2 O Ciclo de Reconciliação (The Loop)
O coração do Brokkr é o *Reconciliation Loop*. A cada alteração no cluster ou periodicamente, o Brokkr executa um ciclo de observação e reação.

```mermaid
graph TD
    subgraph Local_Stamp ["Infrastructure Stamp (Cluster Scope)"]
        style Local_Stamp fill:#f9f9f9,stroke:#333,stroke-width:2px
        
        M[Prometheus Server] -- "Metrics: TPS/CPU" --> B(🔨 Brokkr Operator)
        
        subgraph Logic ["Reconciliation Logic"]
            B -- "1. Observe State" --> K[K8s API]
            B -- "2. Check CRD Policies" --> P[Policies / Safety Rails]
        end
        
        B -- "3. The Forge (Action)" --> Forge{Decision}
        Forge -- "Self-Healing" --> Fix[Recria Pod/Service]
        Forge -- "Mitose" --> New[Cria Namespace/UBC]
        
        U1[UBC-01 Active] -.->|Expose Metrics| M
    end
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

Esta seção detalha como o Brokkr reage às mudanças de carga e gerencia a criação de novas unidades de negócio.

### 4.1 Processo de Mitose (The Forge)

A criação de uma célula é um processo transacional e atômico. Ou a célula é criada completamente funcional, ou é revertida. Não existem "meias-células".

1.  **Detecção:** O Brokkr detecta que a `UBC-01` excedeu o *Threshold* definido no CRD (ex: 300 TPS por 30s).
2.  **Validação:** Verifica *Safety Rails* (Existe quota no Stamp? Estamos em Cool-down?).
3.  **Execução (Atomic Rollout):**
    * **Identidade:** Criação do Namespace `bifrost-ubc-02`.
    * **Dados:** Conexão no YugabyteDB para criar Role e Schema isolados. Credenciais salvas em Secret.
    * **Compute:** Deploy dos StatefulSets (Huginn + Sidecar).
    * **Rede:** Criação de Services e Ingress.
4.  **Publicação:** Somente após os *Readiness Probes* passarem, o Brokkr chama o Heimdall para registrar a nova célula na topologia global.

#### Fluxo de Decisão (Mitose)

```mermaid
flowchart TD
    Start(("🔔 Trigger (Alert)")) --> CheckCap{"Stamp Cap Atingido?"}
    
    CheckCap -- "Sim (50/50)" --> LogError["❌ Log Error: Stamp Full"]
    CheckCap -- "Não" --> CheckCool{"Em Cooldown?"}
    
    CheckCool -- "Sim (< 10min)" --> LogWarn["⚠️ Log Warn: Cooldown"]
    CheckCool -- "Não" --> CheckWindow{"Janela Estável (60s)?"}
    
    CheckWindow -- "Não (Flapping)" --> Ignore["🚫 Ignorar"]
    CheckWindow -- "Sim" --> Forge["🔨 The Forge (Provisioning)"]
    
    Forge --> CreateNS["Cria Namespace"]
    CreateNS --> CreateDB["Cria DB Schema"]
    CreateDB --> Deploy["Deploy Workloads"]
    Deploy --> Register["Registra no Heimdall"]
    Register --> End(("✅ Fim"))
```

### 4.2 Estratégias de Dados

Ao criar uma nova célula, o Brokkr aplica uma das seguintes estratégias baseadas na configuração do Tenant:

#### A. Fresh Start (Padrão)
A nova célula nasce vazia. O Heimdall começa a rotear novos clientes ou transações "sem estado" para esta nova unidade.
* **Caso de Uso:** Crescimento orgânico, Black Friday.
* **Vantagem:** Zero risco de migração de dados.

#### B. Cell Splitting (Avançado)
Usado quando um único Tenant satura uma célula ("Vizinho Barulhento").
* **Ação:** O Brokkr provisiona a `UBC-02` e altera a "Home Cell" do Tenant X para lá.
* **Dados:** Como o YugabyteDB é compartilhado no backend, não há cópia física de dados imediata, apenas o *Compute* é segregado. O acesso aos dados antigos continua via camada de dados distribuída.

### 4.3 Diagrama de Sequência: Escala Automática

```mermaid
sequenceDiagram
    autonumber
    participant Prometheus
    participant Brokkr as Brokkr Operator
    participant K8s as K8s API
    participant YB as YugabyteDB Ops
    participant Heimdall as Heimdall Service
    
    loop Monitoring Cycle (10s)
        Brokkr->>Prometheus: Query(TPS > Threshold?)
        Prometheus-->>Brokkr: Alert: UBC-01 Critical (350 TPS)
    end
    
    Note over Brokkr: Safety Checks (Cooldown & Stamp Cap) passed.
    
    rect rgb(240, 248, 255)
        Note over Brokkr: Fase: The Forge (Provisioning)
        Brokkr->>K8s: Create Namespace(UBC-02)
        Brokkr->>YB: Create User/Schema (ubc_02_admin)
        YB-->>Brokkr: OK
        Brokkr->>K8s: Create Secret (db-creds) & Deployments
    end
    
    loop Health Check
        Brokkr->>K8s: Watch Pod Status (UBC-02)
        K8s-->>Brokkr: Running / Ready
    end
    
    rect rgb(230, 255, 230)
        Note over Brokkr: Fase: Publicação
        Brokkr->>Heimdall: Register_Topology(UBC-02, Region=SA-East)
        Heimdall-->>Brokkr: Ack (Topology Updated)
    end
    
    Note over Brokkr: UBC-02 Ativa. Entrando em Cooldown.
```

---

## 5. Resiliência e Proteção (Safety Rails)

A automação sem limites é perigosa. O Brokkr implementa salvaguardas rigorosas para evitar o efeito "Aprendiz de Feiticeiro" (criação infinita de recursos).

### 5.1 Mecanismos de Controle

1.  **Stamp Cap (Teto Físico):**
    * Define o número máximo de células suportadas pelo hardware atual (ex: 50 UBCs).
    * Ao atingir o teto, o Brokkr **interrompe a mitose** e emite um alerta crítico para o Sindri provisionar um novo Stamp físico.
2.  **Cool-down Period:**
    * Após uma ação de escala, o sistema impõe um tempo de silêncio (ex: 10 min) antes de considerar nova expansão. Isso permite que a carga se estabilize na nova célula.
3.  **Anti-Flapping:**
    * Exige que o pico de carga se sustente por uma janela de tempo (ex: 60s) para diferenciar um pico real de um ruído transiente.

### 5.2 Self-Healing
Além de escalar, o Brokkr protege a integridade. Se um operador humano deletar acidentalmente um Service ou ConfigMap de uma célula:
* O *Reconciliation Loop* detecta a ausência do recurso na próxima iteração.
* O recurso é recriado imediatamente conforme a definição do `UBC Template`.

---

## 6. Governança e Operação

O comportamento do Brokkr não é *hardcoded*; é governado via políticas aplicadas no cluster.

### 6.1 Permissões (RBAC)
O Brokkr roda com uma ServiceAccount privilegiada (`ClusterRole`), permitindo:
* Gerenciar Namespaces.
* Criar/Editar/Deletar Deployments, Services, Secrets, Ingresses.
* Não possui acesso a dados sensíveis de negócio (conteúdo das tabelas), apenas DDL.

---

## 7. Observabilidade e Telemetria

O Brokkr não apenas consome métricas, mas também é uma fonte rica de telemetria sobre a saúde da infraestrutura local.

### 7.1 Métricas do Operador (Prometheus)

O operador expõe métricas no endpoint `/metrics` (porta 8080) seguindo as práticas do Prometheus Operator.

| Métrica | Tipo | Descrição | Labels |
| :--- | :--- | :--- | :--- |
| `brokkr_reconcile_duration_seconds` | Histogram | Tempo gasto no loop de reconciliação. | `controller`, `result` (success/error) |
| `brokkr_provisioning_errors_total` | Counter | Total de falhas na criação de células (The Forge). | `reason` (quota/db_error/k8s_error) |
| `brokkr_active_ubcs` | Gauge | Número atual de células ativas no Stamp. | `state` (active/draining) |
| `brokkr_stamp_saturation_ratio` | Gauge | % de ocupação do Stamp em relação ao Cap. | `none` |

### 7.2 Logs Estruturados

Todos os logs são emitidos em `stdout` no formato JSON para fácil ingestão pelo Fluentbit/Loki.

```json
{
  "level": "info",
  "ts": 1678889991.532,
  "logger": "controllers.UnifiedBusinessCell",
  "msg": "Reconciling UBC",
  "reconcile_id": "7829-d829-1928",
  "crd_name": "ubc-01",
  "namespace": "bifrost-ubc-01",
  "event": "ScalingUp",
  "details": {
    "current_tps": 350,
    "threshold": 300
  }
}
```

---

## 8. Especificações de Interfaces (CRDs)

A interface do Brokkr são os Custom Resources. Abaixo a especificação dos contratos de configuração.

### X.1 CellAutoscaler (Policy)
Define "Quando" escalar.

```yaml
apiVersion: bifrost.io/v1alpha1
kind: CellAutoscaler
metadata:
  name: regional-policy-br
spec:
  targetRef:
    kind: UnifiedBusinessCell
  metrics:
    - type: TPS
      threshold: 300  # Gatilho: Transações por segundo (Min: 10, Max: 5000)
    - type: Resource
      resource: cpu
      targetAverageUtilization: 80 # Gatilho: % de CPU do Pod
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60 # Janela Anti-Flapping
      policies:
      - type: Pods
          value: 1
          periodSeconds: 600 # Cool-down: Max 1 célula a cada 10 min
    maxCellsPerStamp: 50 # Stamp Cap: Trava física
```

### X.2 UnifiedBusinessCell (State)
Define "O Que" é uma célula. Usado para manter o inventário e o *Self-Healing*.

```yaml
apiVersion: bifrost.io/v1alpha1
kind: UnifiedBusinessCell
metadata:
  name: ubc-01 # Pattern: ^ubc-[a-z0-9]+$
spec:
  region: sa-east-1
  version: "v2.1.0"
  dbShard: "shard-br-01"
  state: Active # Enum: Active, Draining, Maintenance
  resources:
    profile: "Large" # Enum: Small, Medium, Large, XLarge
```

---

## 9. Dependências Explícitas

O funcionamento correto do Brokkr depende da saúde dos seguintes componentes:

| Componente | Dependência | Criticidade | Impacto da Falha | Mitigação |
| :--- | :--- | :--- | :--- | :--- |
| **Brokkr** | **Prometheus Operator** | **Crítica** | Perda de Auto-Scaling (cegueira). | **Fail-Static:** Mantém capacidade atual. Alerta P1. |
| **Brokkr** | **YugabyteDB Operator** | **Alta** | Falha no provisionamento de novas células. | Retry automático no Reconciliation Loop. |
| **Brokkr** | **K8s API Server** | **Crítica** | Incapacidade total de gerenciar recursos. | N/A (Falha de Cluster). |
| **Brokkr** | **Heimdall** | **Média** | Nova célula fica invisível para clientes. | Retry com backoff exponencial. |

---

## 10. Registros de Decisão Arquitetural (ADRs)

As decisões abaixo fundamentam o design e as responsabilidades do Brokkr.

| ID | Título | Impacto neste Componente |
| :--- | :--- | :--- |
| **[ADR-BROKKR-01]** | **Escopo Local por Stamp** | Define que o Brokkr é limitado ao cluster local e subordinado ao Sindri. |
| **[ADR-BROKKR-02]** | **Pattern Kubernetes Operator** | Define o uso de Reconciliation Loop e CRDs como arquitetura base. |
| **[ADR-BROKKR-03]** | **Proibição de Auto-Provisionamento** | Retira da UBC a permissão de criar infra, centralizando no Brokkr. |
| **[ADR-BROKKR-04]** | **Estratégia Baseada em Métricas** | Estabelece o Prometheus e Thresholds declarativos como gatilho de escala. |
| **[ADR-BROKKR-05]** | **Provisionamento Atômico** | Obriga a criação coordenada de Namespace, DB, Compute e Rede antes da publicação. |
| **[ADR-BROKKR-06]** | **Estratégia Fresh Start** | Define que novas células nascem vazias de dados (padrão). |
| **[ADR-BROKKR-07]** | **Cell Splitting (Advanced)** | Permite mover Tenants logicamente para novas células sem mover dados físicos. |
| **[ADR-BROKKR-08]** | **Safety Rails de Auto-Scaling** | Implementa Stamp Cap, Cool-down e Anti-Flapping para proteção do cluster. |
| **[ADR-BROKKR-09]** | **Contrato via CRDs** | Define o uso de `CellAutoscaler` e `UnifiedBusinessCell` como fonte da verdade declarativa. |

**Justificativa de Exclusão:** Nenhuma ADR foi excluída; todas as decisões fornecidas (01 a 08) são estruturais e pertinentes ao escopo do Brokkr.