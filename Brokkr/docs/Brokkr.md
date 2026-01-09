---
id: brokkr
title: Brokkr
type: Service-Spec (Operator)
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["heimdall-v3.0", "sindri-v3.0"]
tech_stack:
  ["Go 1.22", "Kubernetes Operator SDK", "Prometheus Client", "K8s Client-go"]
domain: Infrastructure-Core
owners: ["Platform Engineering Team"]
status: Final
---

# 🔨 Brokkr

**Tipo:** Especificação de Serviço (Operator)
**Versão:** 3.0.0 (Bifrost Chain Architecture)
**Status:** Final
**Escopo:** Local (Infrastructure Stamp)

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                             |
| ------ | ---------- | --------------------- | --------------------------------------------------------------------- |
| 3.0.0  | 2026-01-08 | Architecture Dictator | Atualização para v3.0.0 (Bifrost Chain). Alinhamento de dependências. |
| 2.2.0  | 2025-11-28 | Antigravity           | Atualização de versão para alinhamento com Control Plane v2.2.        |
| 2.1.0  | 2025-11-27 | Bifrost Architect     | Correção de Auditoria: Go 1.22, Versões IaC, ADR Namespaces.          |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                          | Definição                                                                                                                           |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------- |
| **Brokkr**                     | Operador Local (Kubernetes Operator) responsável pelo ciclo de vida das Cells dentro de um Stamp.                                   |
| **Mitose**                     | Processo automatizado de criação de uma nova Cell a partir de um modelo base, disparado por métricas de saturação.                  |
| **Reconciliation Loop**        | Ciclo infinito onde o Brokkr compara o "Estado Desejado" (CRDs) com o "Estado Atual" (Stamp) para garantir convergência.            |
| **Cell Template**              | O "DNA" da cell. Conjunto de manifestos (Deployment, Service, ConfigMap) que define a arquitetura padrão de uma unidade de negócio. |
| **The Forge** (`brokkr-forge`) | O pipeline atômico de provisionamento que cria Namespace, Banco de Dados e Cargas de Trabalho para uma nova cell.                   |
| **Stamp Cap**                  | Limite físico de cells que um cluster pode comportar. Uma trava de segurança para impedir _over-provisioning_.                      |
| **Fresh Start**                | Estratégia de dados onde novas cells nascem vazias para absorver crescimento orgânico.                                              |
| **Sindri**                     | O "Arquiteto". Operador Global ao qual o Brokkr é subordinado. O Sindri cria Stamps; o Brokkr cria Cells.                           |
| **Heimdall**                   | O "Vigia". Serviço de descoberta que mantém o mapa global de topologia e roteamento.                                                |
| **Huginn**                     | O "Cérebro". Unidade computacional (Compute Shard) onde roda a lógica de negócio.                                                   |
| **Infrastructure Stamp**       | Unidade física de isolamento (Stamp K8s + Dados) gerenciada por um Brokkr.                                                          |
| **Cool-down Period**           | Janela de tempo de silêncio após uma ação de escala para evitar oscilações.                                                         |
| **Threshold**                  | Limite métrico (ex: TPS, CPU) que dispara o gatilho de escala (Mitose).                                                             |
| **Blast Radius**               | O raio de impacto de uma falha. O Brokkr limita isso ao escopo do Stamp.                                                            |

---

## 1. Sumário Executivo

O **Brokkr** é o componente de orquestração local da plataforma Bifrost. Ele opera como um "zelador autônomo" dentro de cada **Infrastructure Stamp**, garantindo que a capacidade de processamento (Cells) acompanhe a demanda transacional sem intervenção humana direta.

Diferente de sistemas de _Auto-Scaling_ tradicionais (HPA) que apenas adicionam réplicas de pods, o Brokkr gerencia unidades lógicas completas. Ele não escala microsserviços; ele escala arquiteturas inteiras.

### Origem do Nome

> Na mitologia nórdica, **Brokkr** é o ferreiro anão que, junto com seu irmão Sindri, forjou o martelo Mjölnir e o anel Draupnir. Assim como o ferreiro lendário criava artefatos perfeitos e poderosos para os deuses, este componente "forja" as Cells (Unidades de Negócio) com precisão, garantindo que cada nova unidade seja uma cópia perfeita e funcional da infraestrutura necessária para suportar o peso das transações.

### Pilares Estratégicos

1.  **Soberania Local:** Cada Brokkr é mestre de seu próprio cluster físico. Ele não depende de conectividade constante com o plano de controle global para curar ou escalar cells locais.
2.  **Operação Declarativa:** O estado do sistema é definido por _Custom Resource Definitions_ (CRDs). O Brokkr trabalha incessantemente para fazer a realidade (Stamp) coincidir com o desejo (Manifesto).
3.  **Segurança por Design ([ADR-BROKKR-03]):** A criação de infraestrutura é privilégio exclusivo do Brokkr. As cells de aplicação (Huginn) são proibidas de se auto-replicarem, prevenindo ataques de _resource exhaustion_.

---

## 2. Stack Tecnológico

O Brokkr é um componente de infraestrutura crítica, construído sobre o ecossistema Cloud Native para máxima integração com o Kubernetes.

| Domínio          | Componente          | Tecnologia / Padrão              | Justificativa Arquitetural                                                                |
| :--------------- | :------------------ | :------------------------------- | :---------------------------------------------------------------------------------------- |
| **Runtime**      | **Linguagem**       | **Go (Golang) 1.22**             | Padrão da indústria para ferramentas Kubernetes. Tipagem forte e performance nativa.      |
| **Framework**    | **Operator SDK**    | **1.31+** [INFERIDO]             | Abstração robusta para gerenciamento de _Reconciliation Loops_ e geração de CRDs.         |
| **Packaging**    | **Helm**            | **3.12+** [INFERIDO]             | Gerenciamento de releases e templates de charts para os workloads das Cells.              |
| **Integração**   | **K8s Client**      | **0.28+** [INFERIDO]             | Interação direta e performática com a API do Kubernetes para manipulação de recursos.     |
| **Métricas**     | **Observabilidade** | Prometheus Server (via Operator) | Consumo de métricas para decisão de escala (Mitose) e exposição de métricas operacionais. |
| **Database Ops** | **Driver**          | YugabyteDB Go Driver             | Necessário para provisionamento de usuários e schemas (DDL) durante a criação de Cells.   |

### 2.1 Componentes do Operador

O Brokkr é materializado nos seguintes artefatos Kubernetes:

| Nome Técnico            | Tipo                      | Stack                         | Responsabilidade                                                                                                               | Origem / ADR    |
| :---------------------- | :------------------------ | :---------------------------- | :----------------------------------------------------------------------------------------------------------------------------- | :-------------- |
| `brokkr-operator`       | **Operator** (Deployment) | Go 1.22+ / Operator SDK 1.31+ | Loop de reconciliação que monitora CRDs `Cell` e `CellAutoscaler`. Cria namespaces, deployments e bancos para novas Cells.     | `ADR-BROKKR-02` |
| `brokkr-metrics-server` | **Service** (Sidecar/Lib) | Go                            | Expõe métricas customizadas de operação do Brokkr (ex.: `mitosis_duration_seconds`, `cell_creation_errors`) para o Prometheus. | `ADR-BROKKR-04` |

### 2.2 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro do ecossistema Brokkr:

#### 1. Brokkr Operator (The Controller)

- **Nome Técnico:** `brokkr-operator`
- **Papel:** O Gerente do Ciclo de Vida.
- **Responsabilidade:** Loop principal de reconciliação. Monitora os CRDs (`Cell`, `CellAutoscaler`) e orquestra os demais sub-componentes. Garante que o estado desejado (Manifesto) seja aplicado ao cluster.
- **Por que existe:** Para implementar o padrão _Kubernetes Operator_ e automatizar operações complexas que seriam manuais.

#### 2. Brokkr Reconciler (The Brain)

- **Nome Técnico:** `brokkr-reconciler` (Componente Lógico Interno)
- **Papel:** Cérebro Decisório.
- **Responsabilidade:** Executa a lógica de decisão. Compara métricas (TPS/CPU) com políticas (Thresholds), verifica _Safety Rails_ (Cooldown, Stamp Cap) e decide se uma ação de Mitose é necessária.
- **Por que existe:** Isola a lógica de "decisão" da lógica de "execução" e "observação".

#### 3. Brokkr Forge (The Builder)

- **Nome Técnico:** `brokkr-forge` (Pacote Interno)
- **Papel:** Motor de Provisionamento (Mitose).
- **Responsabilidade:** Executa as ações "físicas" de criação. Cria Namespaces, usuários no YugabyteDB, Segredos e Deployments. Realiza o provisionamento atômico das Cells.
- **Por que existe:** Abstrai a complexidade de infraestrutura. Funciona como um "Terraform interno" especializado em criar Cells padronizadas.

#### 4. Brokkr Metrics Server (The Signal)

- **Nome Técnico:** `brokkr-metrics-server`
- **Papel:** Expositor de Telemetria.
- **Responsabilidade:** Coleta métricas internas do operador (erros de provisionamento, tempo de mitose, saturação) e as expõe para o Prometheus em `/metrics`.
- **Por que existe:** Garante observabilidade sobre o próprio _Control Plane_ local, permitindo alertas sobre a saúde da automação.

### 2.3 Recursos Customizados (CRDs)

| Nome do Operador  | CRDs Gerenciados | Escopo     | Origem          | Descrição                                                                                                               |
| :---------------- | :--------------- | :--------- | :-------------- | :---------------------------------------------------------------------------------------------------------------------- |
| `brokkr-operator` | `Cell`           | Namespaced | `ADR-BROKKR-09` | Representa uma Cell (Huginn + Yggdrasil Sidecar + DB User). O Spec define o tamanho e versão; o Status reflete a saúde. |
| `brokkr-operator` | `CellAutoscaler` | Stamp      | `ADR-BROKKR-09` | Define políticas de escala (thresholds de TPS/CPU) e limites do Stamp (`maxCells`).                                     |

---

## 3. Princípios e Arquitetura (Visão Estática)

O Brokkr reside dentro do cluster Kubernetes (Namespace de Admin) e atua como a autoridade local de infraestrutura.

### 3.1 Escopo e Hierarquia ([ADR-BROKKR-01])

O sistema segue uma hierarquia estrita para limitar o _Blast Radius_:

- **Global:** O **Sindri** gerencia Stamps (Stamps Físicos).
- **Local:** O **Brokkr** gerencia Células (Unidades Lógicas) dentro de um Stamp.
- **Isolamento:** O Brokkr A (no Stamp A) não tem visibilidade nem permissão sobre o Stamp B. Isso garante que um bug no operador não derrube a plataforma globalmente.

```mermaid
graph TD
    subgraph Global_Scope ["🌍 Global Scope"]
        Sindri["🔥 Sindri <br/>Global Operator"]
    end

    subgraph Stamp_Scope ["🏗️ Local Scope"]
        Brokkr["🔨 Brokkr <br/>Local Operator"]

        subgraph Cell_Layer ["Business Cells"]
            Cell["📦 Cell <br/>Unified Business Cell"]
            Brokkr -- "Manages" --> Cell
            Cell -- "Contains" --> Huginn
            Huginn["🐦 Huginn <br/>App Workload"]
        end
    end

    Sindri -- "Manages" --> Stamp_Scope
    Brokkr -- "Manages" --> UBC
    UBC -- "Contains" --> Huginn
```

### 3.2 Anatomia do Operador ([ADR-BROKKR-02])

O Brokkr é composto por múltiplos loops de controle e servidores auxiliares rodando em um único Pod.

```mermaid
graph TB
    subgraph Pod ["📦 Brokkr Operator Pod"]
        style Pod fill:#e1f5fe,stroke:#01579b, color:#01579b

        Manager["⚙️ Controller Manager"]
        Reconciler["🔄 Brokkr Reconciler"]
        Webhook["🛡️ Webhook Server<br/>(Validating)"]
        Metrics["📊 Brokkr Metrics Server<br/>(8080)"]

        Manager --> Reconciler
        Manager --> Webhook
        Manager --> Metrics
    end

    subgraph External ["Stamp Components"]
        API["☸️ K8s API Server"]
        Prom["🔥 Prometheus"]
    end

    Reconciler -- "Watch/Update" --> API
    Webhook -- "Intercept Create/Update" --> API
    Metrics -- "Scrape" --> Prom
```

### 3.3 O Ciclo de Reconciliação (The Loop)

O coração do Brokkr é o _Reconciliation Loop_. A cada alteração no cluster ou periodicamente, o Brokkr executa um ciclo de observação e reação.

```mermaid
graph TD
    subgraph Local_Stamp ["Infrastructure Stamp (Stamp Scope)"]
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

### Diagrama: Pipeline de Mitose (Detalhado)

```mermaid
sequenceDiagram
    autonumber
    participant Prom as "Prometheus"
    participant Brokkr as "Brokkr Reconciler"
    participant YB as "Yugabyte"
    participant K8s as "K8s API"
    participant Heimdall as "Heimdall"

    Prom-->>Brokkr: Alert TPS/CPU > threshold
    Brokkr->>Brokkr: Check quota/cooldown
    Brokkr->>K8s: Create Cell CR
    Brokkr->>YB: Create schema/user
    Brokkr->>K8s: Deploy Huginn+Yggdrasil Sidecar
    K8s-->>Brokkr: Ready
    Brokkr-->>Heimdall: CellUp(Cell)
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

Esta seção detalha como o Brokkr reage às mudanças de carga e gerencia a criação de novas Cells.

### 4.1 Processo de Mitose - `brokkr-forge` (The Forge) ([ADR-BROKKR-04], [ADR-BROKKR-05])

A criação de uma Cell é um processo transacional e atômico. Ou a Cell é criada completamente funcional, ou é revertida. Não existem "meias-cells".

1.  **Detecção:** O Brokkr detecta que a `Cell-01` excedeu o _Threshold_ definido no CRD (ex: 300 TPS por 30s).
2.  **Validação:** Verifica _Safety Rails_ (Existe quota no Stamp? Estamos em Cool-down?).
3.  **Execução (Atomic Rollout):**
    - **Identidade:** Criação do Namespace `bifrost-cell-02`.
    - **Dados:** Conexão no YugabyteDB para criar Role e Schema isolados. Credenciais salvas em Secret.
    - **Compute:** Deploy dos StatefulSets (Huginn + `yggdrasil-sidecar`).
    - **Rede:** Criação de Services e Ingress.
4.  **Publicação:** Somente após os _Readiness Probes_ passarem, o Brokkr chama o Heimdall para registrar a nova Cell na topologia global.

#### Fluxo de Decisão (Mitose)

```mermaid
flowchart TD
    Start(("🔔 Trigger (Alert)")) --> CheckCap{"Stamp Cap Atingido?"}

    CheckCap -- "Sim (50/50)" --> LogError["❌ Log Error: Stamp Full"]
    CheckCap -- "Não" --> CheckCool{"Em Cooldown?"}

    CheckCool -- "Sim (< 10min)" --> LogWarn["⚠️ Log Warn: Cooldown"]
    CheckCool -- "Não" --> CheckWindow{"Janela Estável (60s)?"}

    CheckWindow -- "Não (Flapping)" --> Ignore["🚫 Ignorar"]
    CheckWindow -- "Sim" --> Forge["🔨 brokkr-forge (The Forge)"]

    Forge --> CreateNS["Cria Namespace"]
    CreateNS --> CreateDB["Cria DB Schema"]
    CreateDB --> Deploy["Deploy Workloads"]
    Deploy --> Register["Registra no Heimdall"]
    Register --> End(("✅ Fim"))
```

### 4.2 Estratégias de Dados ([ADR-BROKKR-06], [ADR-BROKKR-07])

Ao criar uma nova Cell, o Brokkr aplica uma das seguintes estratégias baseadas na configuração do Tenant:

#### A. Fresh Start (Padrão)

A nova Cell nasce vazia. O Heimdall começa a rotear novos clientes ou transações "sem estado" para esta nova unidade.

- **Caso de Uso:** Crescimento orgânico, Black Friday.
- **Vantagem:** Zero risco de migração de dados.

#### B. Cell Splitting (Avançado)

Usado quando um único Tenant satura uma Cell ("Vizinho Barulhento").

- **Ação:** O Brokkr provisiona a `Cell-02` e sinaliza que o Tenant X é um hotspot elegível para realocação. A decisão de alterar a "Home Cell" permanece no domínio do **Vanir** (Placement Engine) e do **Heimdall** (Publisher).
- **Mecanismo:**
  1.  O Brokkr cria a nova Cell `Cell-02`.
  2.  Após o _Health Check_ positivo, o Brokkr publica um evento `CellReady` em `brokkr.cell.events`, incluindo metadados de capacidade e, opcionalmente, rótulos de tenants quentes (`tenant_id="X"`).
  3.  Um worker do Vanir consome o evento `CellReady` em conjunto com métricas de hotspot e decide se move parcial ou totalmente o Tenant X, emitindo o evento `HomeAssigned(Merchant -> Cell-02)` para o Heimdall.
  4.  O Heimdall recalcula o mapa global e propaga a mudança para os SDKs (Muninn) via os mecanismos padrão de distribuição de topologia.
- **Dados:** Como o YugabyteDB é compartilhado no backend, não há cópia física de dados imediata, apenas o _Compute_ é segregado. O acesso aos dados antigos continua via camada de dados distribuída, garantindo consistência imediata durante a migração.

### 4.3 Fluxo de Decisão (Estratégia de Dados)

```mermaid
flowchart TD
    Start(("🔔 Mitose Trigger")) --> IsSingleTenant{"Is Single Tenant Saturated?"}

    IsSingleTenant -- "No - Shared Load" --> FreshStart["Option A: Fresh Start - Empty Cell"]
    IsSingleTenant -- "Yes - Noisy Neighbor" --> CanSplit{"Tenant Accepts Split?"}

    CanSplit -- "No" --> FreshStart
    CanSplit -- "Yes" --> CellSplit["Option B: Cell Splitting - Move Compute"]

    FreshStart --> Deploy["Deploy New Cell"]
    CellSplit --> Deploy
```

### 4.5 Eventos de Integração (RabbitMQ)

O Brokkr emite eventos de ciclo de vida para notificar sistemas globais (Sindri/Heimdall) sobre mudanças na topologia, complementando a chamada síncrona gRPC.

| Tópico / Subject     | Tipo      | Produtores        | Consumidores                              | Origem          | Descrição                                                                 |
| :------------------- | :-------- | :---------------- | :---------------------------------------- | :-------------- | :------------------------------------------------------------------------ |
| `brokkr.cell.events` | **Event** | `brokkr-operator` | `heimdall-publisher`, `sindri-controller` | `ADR-BROKKR-05` | Notifica criação/remoção de células para atualização de topologia global. |

### 4.4 Diagrama de Sequência: Escala Automática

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
        Note over Brokkr: Fase: brokkr-forge (Provisioning)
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

## 5. Resiliência e Proteção (Safety Rails) ([ADR-BROKKR-08])

A automação sem limites é perigosa. O Brokkr implementa salvaguardas rigorosas para evitar o efeito "Aprendiz de Feiticeiro" (criação infinita de recursos).

### 5.1 Mecanismos de Controle

1.  **Stamp Cap (Teto Físico):**
    - Define o número máximo de células suportadas pelo hardware atual (ex: 50 UBCs).
    - Ao atingir o teto, o Brokkr **interrompe a mitose** e emite um alerta crítico para o Sindri provisionar um novo Stamp físico.
2.  **Cool-down Period:**
    - Após uma ação de escala, o sistema impõe um tempo de silêncio (ex: 10 min) antes de considerar nova expansão. Isso permite que a carga se estabilize na nova célula.
3.  **Anti-Flapping:**
    - Exige que o pico de carga se sustente por uma janela de tempo (ex: 60s) para diferenciar um pico real de um ruído transiente.

### 5.2 Self-Healing

Além de escalar, o Brokkr protege a integridade. Se um operador humano deletar acidentalmente um Service ou ConfigMap de uma célula:

- O _Reconciliation Loop_ detecta a ausência do recurso na próxima iteração.
- O recurso é recriado imediatamente conforme a definição do `UBC Template`.

### 5.3 Máquina de Estados de Segurança (Policy Check)

Visualização do algoritmo de decisão de segurança antes de permitir uma escala.

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Alerted : TPS > Threshold
    Alerted --> PolicyCheck : Verify Rules

    state "Policy Enforcement" as PolicyCheck {
        [*] --> CheckCap : Count < MaxCells?
        CheckCap --> CheckCool : Yes
        CheckCap --> Deny : No (Full)

        CheckCool --> CheckWindow : > 10min
        CheckCool --> Deny : No (Too Fast)

        CheckWindow --> Approve : Sustained > 60s
        CheckWindow --> Deny : Flapping
    }

    Deny --> Idle : Log & Ignore
    Approve --> Forge : Start Provisioning
    Forge --> Cooldown : Success
    Cooldown --> Idle : Timer Expired
```

---

## 6. Governança e Operação

O comportamento do Brokkr não é _hardcoded_; é governado via políticas aplicadas no cluster.

### 6.1 Permissões (RBAC)

O Brokkr roda com uma ServiceAccount privilegiada (`ClusterRole`), permitindo:

- Gerenciar Namespaces.
- Criar/Editar/Deletar Deployments, Services, Secrets, Ingresses.
- Não possui acesso a dados sensíveis de negócio (conteúdo das tabelas), apenas DDL.

#### 6.1.1 RBAC Manifests Completos

```yaml
# ServiceAccount para o Brokkr Operator
apiVersion: v1
kind: ServiceAccount
metadata:
  name: brokkr-operator
  namespace: bifrost-system
---
# ClusterRole com permissões mínimas necessárias
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: brokkr-operator-role
rules:
  # CRDs do Brokkr
  - apiGroups: ["bifrost.io"]
    resources:
      ["unifiedbusinesscells", "cellautoscalers", "cellautoscalers/status"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  # Namespaces (criação de células)
  - apiGroups: [""]
    resources: ["namespaces"]
    verbs: ["get", "list", "watch", "create", "delete"]
  # Workloads
  - apiGroups: ["apps"]
    resources: ["deployments", "statefulsets", "daemonsets"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  # Configuração
  - apiGroups: [""]
    resources: ["configmaps", "secrets", "services"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  # Networking
  - apiGroups: ["networking.k8s.io"]
    resources: ["ingresses", "networkpolicies"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  # Eventos (auditoria)
  - apiGroups: [""]
    resources: ["events"]
    verbs: ["create", "patch"]
  # Leader Election
  - apiGroups: ["coordination.k8s.io"]
    resources: ["leases"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: brokkr-operator-rolebinding
subjects:
  - kind: ServiceAccount
    name: brokkr-operator
    namespace: bifrost-system
roleRef:
  kind: ClusterRole
  name: brokkr-operator-role
  apiGroup: rbac.authorization.k8s.io
```

#### 6.1.2 Matriz de Autorização

| Operação               | Role Mínima            | Aprovação Adicional |
| :--------------------- | :--------------------- | :------------------ |
| Visualizar Cells       | `brokkr:viewer`        | —                   |
| Criar/Escalar Cell     | `brokkr:operator`      | —                   |
| Alterar CellAutoscaler | `brokkr:config-editor` | GitOps PR           |
| Forçar Drain           | `brokkr:admin`         | Ticket + SRE        |
| Deletar Cell           | `brokkr:admin`         | 2 aprovadores       |

### 6.2 Upgrade Guide

> [!IMPORTANT] > **Procedimento de Upgrade:** A atualização do Brokkr Operator requer planejamento para evitar interrupção de Cells.

#### 6.2.1 Compatibilidade de Versões

| Versão Atual | Versão Destino | Compatível | Notas                        |
| :----------- | :------------- | :--------- | :--------------------------- |
| 2.x          | 3.0.x          | ⚠️ Manual  | Requer migração de CRDs      |
| 3.0.x        | 3.1.x          | ✅ Auto    | Rolling update, sem downtime |
| 3.1.x        | 3.2.x          | ✅ Auto    | Novos campos opcionais       |

#### 6.2.2 Procedimento de Upgrade (2.x → 3.x)

```bash
# 1. Backup dos CRDs atuais
kubectl get unifiedbusinesscells -A -o yaml > cells-backup.yaml
kubectl get cellautoscalers -A -o yaml > autoscalers-backup.yaml

# 2. Aplicar novos CRDs (com schema v3)
kubectl apply -f https://bifrost.io/brokkr/crds/v3/

# 3. Pausar reconciliação (evitar mudanças durante upgrade)
kubectl annotate cellautoscaler --all brokkr.bifrost.io/paused=true -A

# 4. Upgrade do Operator via Helm
helm upgrade brokkr bifrost/brokkr-operator \
  --namespace bifrost-system \
  --version 3.0.0 \
  --wait

# 5. Verificar health do novo Operator
kubectl -n bifrost-system rollout status deployment/brokkr-operator

# 6. Retomar reconciliação
kubectl annotate cellautoscaler --all brokkr.bifrost.io/paused- -A

# 7. Validar status de todas as Cells
kubectl get unifiedbusinesscells -A -o wide
```

#### 6.2.3 Breaking Changes (v2 → v3)

| Campo Antigo           | Campo Novo                   | Ação Requerida  |
| :--------------------- | :--------------------------- | :-------------- |
| `spec.replicas`        | `spec.scaling.minReplicas`   | Migrar valor    |
| `spec.dataStrategy`    | `spec.provisioning.strategy` | Renomear        |
| `spec.tenantPlacement` | `spec.placement.rules`       | Converter array |
| `status.phase`         | `status.conditions[]`        | Auto-convertido |

### 6.3 Auditoria e Rastreabilidade

Todas as ações do Brokkr são auditáveis para fins de compliance e troubleshooting.

- **Kubernetes Events:** Cada ação de reconciliação (ex: `ScalingUp`, `ProvisioningFailed`) gera um Evento nativo no Kubernetes, visível via `kubectl get events`.
- **Structured Logs:** Logs JSON detalhados são enviados para o Loki, contendo `reconcile_id`, `crd_name` e `reason` para cada operação.
- **Audit Trail:** O Brokkr registra a "intenção" (CRD Spec) e o "resultado" (CRD Status), permitindo reconstruir o histórico de mudanças de estado de qualquer célula.

### 6.3 Gestão de Configuração (GitOps)

As políticas que governam o Brokkr não são manuais.

- **Versionamento:** Os CRDs `CellAutoscaler` são armazenados em repositórios Git.
- **Aplicação:** O ArgoCD sincroniza as políticas do Git para o Stamp. O Brokkr então lê essas políticas para decidir quando escalar.
- **Imutabilidade:** Ninguém altera configurações diretamente no cluster ("ClickOps" é proibido). Mudanças devem passar por Pull Request e aprovação.

---

## 7. Observabilidade e Telemetria

O Brokkr não apenas consome métricas, mas também é uma fonte rica de telemetria sobre a saúde da infraestrutura local.

### 7.1 Métricas do Operador (Prometheus)

O operador expõe métricas no endpoint `/metrics` (porta 8080) seguindo as práticas do Prometheus Operator.

| Métrica                             | Tipo      | Descrição                                               | Labels                                 |
| :---------------------------------- | :-------- | :------------------------------------------------------ | :------------------------------------- |
| `brokkr_reconcile_duration_seconds` | Histogram | Tempo gasto no loop de reconciliação.                   | `controller`, `result` (success/error) |
| `brokkr_provisioning_errors_total`  | Counter   | Total de falhas na criação de células (`brokkr-forge`). | `reason` (quota/db_error/k8s_error)    |
| `brokkr_active_ubcs`                | Gauge     | Número atual de células ativas no Stamp.                | `state` (active/draining)              |
| `brokkr_stamp_saturation_ratio`     | Gauge     | % de ocupação do Stamp em relação ao Cap.               | `none`                                 |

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

### 7.3 Arquitetura de Observabilidade (HA & Scope) ([ADR-BROKKR-10])

Para evitar que a observabilidade se torne um ponto único de falha (SPOF) ou um gargalo de escala, adotamos uma estratégia descentralizada:

1.  **Escopo Limitado (Per-Stamp):** Não existe um "Prometheus Global" para autoscaling. Cada Stamp possui seu próprio stack de métricas. O volume de dados é finito e previsível (limitado pelo _Stamp Cap_).
2.  **Alta Disponibilidade (HA):** O Prometheus roda em par (`prometheus-0`, `prometheus-1`) com deduplicação. Se uma réplica falhar, a outra garante a continuidade da Mitose.
3.  **Modo Fail-Static:** Se _ambas_ as réplicas falharem (Cegueira Total), o Brokkr entra em modo de segurança:
    - **Ação:** Congela a escala (não cria nem remove células).
    - **Impacto:** A elasticidade é perdida temporariamente, mas o **processamento de transações (Huginn) continua inalterado**. O plano de dados não depende do plano de controle para funcionar.

---

## 8. Especificações de Interfaces (CRDs e Protocolos) ([ADR-BROKKR-09])

A interface do Brokkr são os Custom Resources e as chamadas gRPC para serviços externos.

### 8.1 CellAutoscaler (Policy)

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
      threshold: 300 # Gatilho: Transações por segundo (Min: 10, Max: 5000)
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

### 8.2 UnifiedBusinessCell (State)

Define "O Que" é uma célula. Usado para manter o inventário e o _Self-Healing_.

```yaml
apiVersion: bifrost.io/v1alpha1
kind: UnifiedBusinessCell
metadata:
  name: ubc-01 # Pattern: ^ubc-[a-z0-9]+$
spec:
  region: sa-east-1
  version: "v2.2.0"
  dbShard: "shard-br-01"
  state: Active # Enum: Active, Draining, Maintenance
  resources:
    profile: "Large" # Enum: Small, Medium, Large, XLarge
```

#### Ciclo de Vida da Célula (State Machine)

```mermaid
stateDiagram-v2
    [*] --> Provisioning

    Provisioning --> Active : "ReadinessProbe OK"
    Provisioning --> Terminated : "Provisioning Failed"

    Active --> Draining : "Scale Down / Rebalance"
    Active --> Maintenance : "Manual Override"

    Draining --> Terminated : "Buffer Empty"

    Maintenance --> Active : "Restore Command"
    Maintenance --> Terminated : "Decommission"

    Terminated --> [*]
```

### 8.3 Interface Externa (Heimdall)

O Brokkr comunica-se com o Heimdall via **gRPC** na porta **50051** [INFERIDO] para registrar novas células na topologia global.

**Protocolo:** gRPC / Protobuf
**Endpoint:** `Register_Topology`

```protobuf
syntax = "proto3";
package bifrost.heimdall.v1;

service TopologyRegistry {
  // Registra uma nova Célula (UBC) ativa na topologia global
  rpc Register_Topology (RegisterTopologyRequest) returns (RegisterTopologyResponse);
}

message RegisterTopologyRequest {
  string ubc_id = 1;        // Ex: "ubc-02"
  string region = 2;        // Ex: "sa-east-1"
  string stamp_id = 3;      // Ex: "stamp-br-01"
  string ingress_url = 4;   // Ex: "https://ubc-02.bifrost.io"
  int32 capacity_tps = 5;   // Capacidade nominal
  map<string, string> metadata = 6;
}

message RegisterTopologyResponse {
  bool success = 1;
  string message = 2;
  int64 registered_at = 3; // Timestamp Unix
}
```

---

## 9. Dependências Explícitas

O funcionamento correto do Brokkr depende da saúde dos seguintes componentes:

| Componente | Dependência             | Criticidade | Impacto da Falha                           | Mitigação                                                          | Origem          |
| :--------- | :---------------------- | :---------- | :----------------------------------------- | :----------------------------------------------------------------- | :-------------- |
| **Brokkr** | **Prometheus Server**   | **Crítica** | Perda de Auto-Scaling (cegueira).          | **Fail-Static:** Congela Escala (Transações continuam). Alerta P1. | `ADR-BROKKR-04` |
| **Brokkr** | **YugabyteDB Operator** | **Alta**    | Falha no provisionamento de novas células. | Retry automático no Reconciliation Loop.                           | `ADR-BROKKR-05` |
| **Brokkr** | **K8s API Server**      | **Crítica** | Incapacidade total de gerenciar recursos.  | N/A (Falha de Stamp).                                              | -               |
| **Brokkr** | **Heimdall**            | **Média**   | Nova célula fica invisível para clientes.  | Retry com backoff exponencial.                                     | `ADR-BROKKR-05` |
| **Brokkr** | **Ingress Controller**  | **Alta**    | Falha na exposição de rotas de novas UBCs. | Retry automático.                                                  | `ADR-BROKKR-05` |

### Mapa de Dependências

```mermaid
graph TD
    Brokkr(("🔨 Brokkr"))

    style Brokkr fill:#fff,stroke:#333,stroke-width:4px

    %% Critical Dependencies (Red)
    Prometheus["🔥 Prometheus Operator"]
    K8sAPI["☸️ K8s API Server"]

    style Prometheus fill:#ffcdd2,stroke:#b71c1c
    style K8sAPI fill:#ffcdd2,stroke:#b71c1c

    %% High Dependencies (Orange)
    YB["🐘 YugabyteDB Operator"]
    style YB fill:#ffe0b2,stroke:#e65100

    %% Medium Dependencies (Yellow)
    Heimdall["🦅 Heimdall Service"]
    style Heimdall fill:#fff9c4,stroke:#fbc02d

    Brokkr -- "Metrics" --> Prometheus
    Brokkr -- "CRUD Resources" --> K8sAPI
    Brokkr -- "Provision DB" --> YB
    Brokkr -- "Register Topology" --> Heimdall
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

As decisões abaixo fundamentam o design e as responsabilidades do Brokkr.

| ID                  | Título                                | Resumo da Decisão                                                                           | Impacto neste Componente                                          |
| :------------------ | :------------------------------------ | :------------------------------------------------------------------------------------------ | :---------------------------------------------------------------- |
| **[ADR-BROKKR-01]** | **Escopo Local por Stamp**            | O Brokkr é limitado ao escopo de um único Infrastructure Stamp (Stamp).                     | Requer múltiplos operadores rodando em paralelo (um por cluster). |
| **[ADR-BROKKR-02]** | **Pattern Kubernetes Operator**       | Utilizar o padrão Operator com _Reconciliation Loops_ contínuos.                            | Self-Healing e integração nativa com K8s.                         |
| **[ADR-BROKKR-03]** | **Proibição de Auto-Provisionamento** | Retira da UBC a permissão de criar infra, centralizando no Brokkr.                          | Centraliza a segurança e controle de recursos.                    |
| **[ADR-BROKKR-04]** | **Estratégia Baseada em Métricas**    | Estabelece o Prometheus e Thresholds declarativos como gatilho de escala.                   | Dependência crítica do Prometheus.                                |
| **[ADR-BROKKR-05]** | **Provisionamento Atômico**           | O processo de criação (The Forge) deve ser transacional.                                    | Garante que toda célula ativa é funcional.                        |
| **[ADR-BROKKR-06]** | **Estratégia Fresh Start**            | Define que novas células nascem vazias de dados (padrão).                                   | Simplifica a escala horizontal.                                   |
| **[ADR-BROKKR-07]** | **Cell Splitting (Advanced)**         | Permite mover Tenants logicamente para novas células sem mover dados físicos.               | Permite lidar com "Vizinhos Barulhentos".                         |
| **[ADR-BROKKR-08]** | **Safety Rails de Auto-Scaling**      | Implementar travas rígidas: _Stamp Cap_, _Cool-down_ e _Anti-Flapping_.                     | Protege o cluster contra exaustão de recursos.                    |
| **[ADR-BROKKR-09]** | **Contrato via CRDs**                 | Define o uso de `CellAutoscaler` e `UnifiedBusinessCell` como fonte da verdade declarativa. | Interface clara para GitOps.                                      |
| **[ADR-BROKKR-10]** | **Estratégia Fail-Static**            | Congela a escala em caso de falha do Prometheus, priorizando a estabilidade do Data Plane.  | Proteção contra ações destrutivas por cegueira de métricas.       |
| **[ADR-BROKKR-11]** | **Guaranteed QoS & Isolation**        | Workloads de Cell devem usar `Requests=Limits` para garantir isolamento de recursos.        | Remove o risco de vizinhos barulhentos causando OOM.              |
