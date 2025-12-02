---
id: brokkr
title: Brokkr
type: Service-Spec (Operator)
version: 2.2.0 (Audit-Remediation)
compatibility: ["heimdall-v2.2", "sindri-v2.2"]
tech_stack:
  ["Go 1.22", "Kubernetes Operator SDK", "Prometheus Client", "K8s Client-go"]
domain: Infrastructure-Core
owners: ["Platform Engineering Team"]
status: Draft
---

# 🔨 Brokkr

## Sumário

- [🔨 Brokkr](#brokkr)
  - [Histórico de Versões](#histórico-de-versões)
  - [0. Glossário Ubíquo (Domain Dictionary)](#0-glossário-ubíquo-domain-dictionary)
  - [1. Sumário Executivo](#1-sumário-executivo)
    - [Origem do Nome](#origem-do-nome)
    - [Pilares Estratégicos](#pilares-estratégicos)
  - [2. Stack Tecnológico](#2-stack-tecnológico)
    - [2.1 Componentes do Operador](#2-1-componentes-do-operador)
    - [2.2 Recursos Customizados (CRDs)](#2-2-recursos-customizados-crds)
  - [3. Princípios e Arquitetura (Visão Estática)](#3-princípios-e-arquitetura-visão-estática)
    - [3.1 Escopo e Hierarquia ([ADR-BROKKR-01](#10-registros-de-decisão-arquitetural-adrs))](#3-1-escopo-e-hierarquia-adr-brokkr-01)
    - [3.2 Anatomia do Operador ([ADR-BROKKR-02](#10-registros-de-decisão-arquitetural-adrs))](#3-2-anatomia-do-operador-adr-brokkr-02)
    - [3.3 O Ciclo de Reconciliação (The Loop)](#3-3-o-ciclo-de-reconciliação-the-loop)
    - [Diagrama: Pipeline de Mitose (Detalhado)](#diagrama-pipeline-de-mitose-detalhado)
  - [4. Fluxos e Ciclos de Vida (Visão Dinâmica)](#4-fluxos-e-ciclos-de-vida-visão-dinâmica)
    - [4.1 Processo de Mitose (The Forge) ([ADR-BROKKR-04](#10-registros-de-decisão-arquitetural-adrs), [ADR-BROKKR-05](#10-registros-de-decisão-arquitetural-adrs))](#4-1-processo-de-mitose-the-forge-adr-brokkr-04-adr-brokkr-05)
      - [Fluxo de Decisão (Mitose)](#fluxo-de-decisão-mitose)
    - [4.2 Estratégias de Dados ([ADR-BROKKR-06](#10-registros-de-decisão-arquitetural-adrs), [ADR-BROKKR-07](#10-registros-de-decisão-arquitetural-adrs))](#4-2-estratégias-de-dados-adr-brokkr-06-adr-brokkr-07)
      - [A. Fresh Start (Padrão)](#a-fresh-start-padrão)
      - [B. Cell Splitting (Avançado)](#b-cell-splitting-avançado)
    - [4.3 Fluxo de Decisão (Estratégia de Dados)](#4-3-fluxo-de-decisão-estratégia-de-dados)
    - [4.5 Eventos de Integração (RabbitMQ)](#4-5-eventos-de-integração-rabbitmq)
    - [4.4 Diagrama de Sequência: Escala Automática](#4-4-diagrama-de-sequência-escala-automática)
  - [5. Resiliência e Proteção (Safety Rails) ([ADR-BROKKR-08](#10-registros-de-decisão-arquitetural-adrs))](#5-resiliência-e-proteção-safety-rails-adr-brokkr-08)
    - [5.1 Mecanismos de Controle](#5-1-mecanismos-de-controle)
    - [5.2 Self-Healing](#5-2-self-healing)
  - [6. Governança e Operação](#6-governança-e-operação)
    - [6.1 Permissões (RBAC)](#6-1-permissões-rbac)
    - [6.2 Auditoria e Rastreabilidade](#6-2-auditoria-e-rastreabilidade)
    - [6.3 Gestão de Configuração (GitOps)](#6-3-gestão-de-configuração-gitops)
  - [7. Observabilidade e Telemetria](#7-observabilidade-e-telemetria)
    - [7.1 Métricas do Operador (Prometheus)](#7-1-métricas-do-operador-prometheus)
    - [7.2 Logs Estruturados](#7-2-logs-estruturados)
    - [7.3 Arquitetura de Observabilidade (HA & Scope) ([ADR-BROKKR-10](#10-registros-de-decisão-arquitetural-adrs))](#7-3-arquitetura-de-observabilidade-ha-scope-adr-brokkr-10)
  - [8. Especificações de Interfaces (CRDs e Protocolos) ([ADR-BROKKR-09](#10-registros-de-decisão-arquitetural-adrs))](#8-especificações-de-interfaces-crds-e-protocolos-adr-brokkr-09)
    - [8.1 CellAutoscaler (Policy)](#8-1-cellautoscaler-policy)
    - [8.2 UnifiedBusinessCell (State)](#8-2-unifiedbusinesscell-state)
      - [Ciclo de Vida da Célula (State Machine)](#ciclo-de-vida-da-célula-state-machine)
    - [8.3 Interface Externa (Heimdall)](#8-3-interface-externa-heimdall)
  - [9. Dependências Explícitas](#9-dependências-explícitas)
    - [Mapa de Dependências](#mapa-de-dependências)
  - [10. Registros de Decisão Arquitetural (ADRs)](#10-registros-de-decisão-arquitetural-adrs)


**Tipo:** Especificação de Serviço (Operator)
**Versão:** 2.2.0 (Audit-Remediation)
**Status:** Draft
**Escopo:** Local (Infrastructure Stamp)

---

## Histórico de Versões

| Versão | Data       | Autor             | Descrição                                                      |
| ------ | ---------- | ----------------- | -------------------------------------------------------------- |
| 2.2.0  | 2025-11-28 | Antigravity       | Atualização de versão para alinhamento com Control Plane v2.2. |
| 2.1.0  | 2025-11-27 | Bifrost Architect | Correção de Auditoria: Go 1.22, Versões IaC, ADR Namespaces.   |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                    | Definição                                                                                                                             |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------- |
| **Brokkr**               | Operador Local (Kubernetes Operator) responsável pelo ciclo de vida das Células (UBCs) dentro de um Stamp.                            |
| **Mitose**               | Processo automatizado de criação de uma nova Célula (UBC) a partir de um modelo base, disparado por métricas de saturação.            |
| **Reconciliation Loop**  | Ciclo infinito onde o Brokkr compara o "Estado Desejado" (CRDs) com o "Estado Atual" (Cluster) para garantir convergência.            |
| **UBC Template**         | O "DNA" da célula. Conjunto de manifestos (Deployment, Service, ConfigMap) que define a arquitetura padrão de uma unidade de negócio. |
| **The Forge**            | O pipeline atômico de provisionamento que cria Namespace, Banco de Dados e Cargas de Trabalho para uma nova célula.                   |
| **Stamp Cap**            | Limite físico de células que um cluster pode comportar. Uma trava de segurança para impedir _over-provisioning_.                      |
| **Fresh Start**          | Estratégia de dados onde novas células nascem vazias para absorver crescimento orgânico.                                              |
| **Sindri**               | O "Arquiteto". Operador Global ao qual o Brokkr é subordinado. O Sindri cria Stamps; o Brokkr cria Células.                           |
| **Heimdall**             | O "Vigia". Serviço de descoberta que mantém o mapa global de topologia e roteamento.                                                  |
| **Huginn**               | O "Cérebro". Unidade computacional (Compute Shard) onde roda a lógica de negócio.                                                     |
| **Infrastructure Stamp** | Unidade física de isolamento (Cluster K8s + Dados) gerenciada por um Brokkr.                                                          |
| **Cool-down Period**     | Janela de tempo de silêncio após uma ação de escala para evitar oscilações.                                                           |
| **Threshold**            | Limite métrico (ex: TPS, CPU) que dispara o gatilho de escala (Mitose).                                                               |
| **Blast Radius**         | O raio de impacto de uma falha. O Brokkr limita isso ao escopo do Stamp.                                                              |

---

## 1. Sumário Executivo

O **Brokkr** é o componente de orquestração local da plataforma Bifrost. Ele opera como um "zelador autônomo" dentro de cada **Infrastructure Stamp**, garantindo que a capacidade de processamento (Células/UBCs) acompanhe a demanda transacional sem intervenção humana direta.

Diferente de sistemas de _Auto-Scaling_ tradicionais (HPA) que apenas adicionam réplicas de pods, o Brokkr gerencia unidades lógicas completas. Ele não escala microsserviços; ele escala arquiteturas inteiras.

### Origem do Nome

> Na mitologia nórdica, **Brokkr** é o ferreiro anão que, junto com seu irmão Sindri, forjou o martelo Mjölnir e o anel Draupnir. Assim como o ferreiro lendário criava artefatos perfeitos e poderosos para os deuses, este componente "forja" as Células de Negócio (UBCs) com precisão, garantindo que cada nova unidade seja uma cópia perfeita e funcional da infraestrutura necessária para suportar o peso das transações.

### Pilares Estratégicos

1.  **Soberania Local:** Cada Brokkr é mestre de seu próprio cluster físico. Ele não depende de conectividade constante com o plano de controle global para curar ou escalar células locais.
2.  **Operação Declarativa:** O estado do sistema é definido por _Custom Resource Definitions_ (CRDs). O Brokkr trabalha incessantemente para fazer a realidade (Cluster) coincidir com o desejo (Manifesto).
3.  **Segurança por Design ([ADR-BROKKR-03](#10-registros-de-decisão-arquitetural-adrs)):** A criação de infraestrutura é privilégio exclusivo do Brokkr. As células de aplicação (Huginn) são proibidas de se auto-replicarem, prevenindo ataques de _resource exhaustion_.

---

## 2. Stack Tecnológico

O Brokkr é um componente de infraestrutura crítica, construído sobre o ecossistema Cloud Native para máxima integração com o Kubernetes.

| Domínio          | Componente          | Tecnologia / Padrão              | Justificativa Arquitetural                                                                |
| :--------------- | :------------------ | :------------------------------- | :---------------------------------------------------------------------------------------- |
| **Runtime**      | **Linguagem**       | **Go (Golang) 1.22**             | Padrão da indústria para ferramentas Kubernetes. Tipagem forte e performance nativa.      |
| **Framework**    | **Operator SDK**    | **1.31+** [INFERIDO]             | Abstração robusta para gerenciamento de _Reconciliation Loops_ e geração de CRDs.         |
| **Packaging**    | **Helm**            | **3.12+** [INFERIDO]             | Gerenciamento de releases e templates de charts para os workloads das células.            |
| **Integração**   | **K8s Client**      | **0.28+** [INFERIDO]             | Interação direta e performática com a API do Kubernetes para manipulação de recursos.     |
| **Métricas**     | **Observabilidade** | Prometheus Server (via Operator) | Consumo de métricas para decisão de escala (Mitose) e exposição de métricas operacionais. |
| **Database Ops** | **Driver**          | YugabyteDB Go Driver             | Necessário para provisionamento de usuários e schemas (DDL) durante a criação de células. |

### 2.1 Componentes do Operador

O Brokkr é materializado nos seguintes artefatos Kubernetes:

| Nome Técnico            | Tipo                      | Stack                  | Responsabilidade                                                                                                                            | Origem / ADR    |
| :---------------------- | :------------------------ | :--------------------- | :------------------------------------------------------------------------------------------------------------------------------------------ | :-------------- |
| `brokkr-operator`       | **Operator** (Deployment) | Go 1.21+ / Kubebuilder | Loop de reconciliação que monitora CRDs `UnifiedBusinessCell` e `CellAutoscaler`. Cria namespaces, deployments e bancos para novas células. | `ADR-BROKKR-02` |
| `brokkr-metrics-server` | **Service** (Sidecar/Lib) | Go                     | Expõe métricas customizadas de operação do Brokkr (ex.: `mitosis_duration_seconds`, `cell_creation_errors`) para o Prometheus.              | `ADR-BROKKR-04` |

### 2.2 Recursos Customizados (CRDs)

| Nome do Operador  | CRDs Gerenciados            | Escopo     | Origem          | Descrição                                                                                                                 |
| :---------------- | :-------------------------- | :--------- | :-------------- | :------------------------------------------------------------------------------------------------------------------------ |
| `brokkr-operator` | `UnifiedBusinessCell` (UBC) | Namespaced | `ADR-BROKKR-09` | Representa uma Célula (Huginn + Yggdrasil Sidecar + DB User). O Spec define o tamanho e versão; o Status reflete a saúde. |
| `brokkr-operator` | `CellAutoscaler`            | Cluster    | `ADR-BROKKR-09` | Define políticas de escala (thresholds de TPS/CPU) e limites do Stamp (`maxCells`).                                       |

---

## 3. Princípios e Arquitetura (Visão Estática)

O Brokkr reside dentro do cluster Kubernetes (Namespace de Admin) e atua como a autoridade local de infraestrutura.

### 3.1 Escopo e Hierarquia ([ADR-BROKKR-01](#10-registros-de-decisão-arquitetural-adrs))

O sistema segue uma hierarquia estrita para limitar o _Blast Radius_:

- **Global:** O **Sindri** gerencia Stamps (Clusters Físicos).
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
            UBC["📦 UBC <br/>Unified Business Cell"]
            Huginn["🐦 Huginn <br/>App Workload"]
        end
    end

    Sindri -- "Manages" --> Stamp_Scope
    Brokkr -- "Manages" --> UBC
    UBC -- "Contains" --> Huginn
```

### 3.2 Anatomia do Operador ([ADR-BROKKR-02](#10-registros-de-decisão-arquitetural-adrs))

O Brokkr é composto por múltiplos loops de controle e servidores auxiliares rodando em um único Pod.

```mermaid
graph TB
    subgraph Pod ["📦 Brokkr Operator Pod"]
        style Pod fill:#e1f5fe,stroke:#01579b, color:#01579b

        Manager["⚙️ Controller Manager"]
        Reconciler["🔄 Reconciler Loop"]
        Webhook["🛡️ Webhook Server<br/>(Validating)"]
        Metrics["📊 Metrics Server<br/>(8080)"]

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

### 3.3 O Ciclo de Reconciliação (The Loop)

O coração do Brokkr é o _Reconciliation Loop_. A cada alteração no cluster ou periodicamente, o Brokkr executa um ciclo de observação e reação.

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
    Brokkr->>K8s: Create UBC CR
    Brokkr->>YB: Create schema/user
    Brokkr->>K8s: Deploy Huginn+Yggdrasil Sidecar
    K8s-->>Brokkr: Ready
    Brokkr-->>Heimdall: CellUp(UBC)
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

Esta seção detalha como o Brokkr reage às mudanças de carga e gerencia a criação de novas unidades de negócio.

### 4.1 Processo de Mitose (The Forge) ([ADR-BROKKR-04](#10-registros-de-decisão-arquitetural-adrs), [ADR-BROKKR-05](#10-registros-de-decisão-arquitetural-adrs))

A criação de uma célula é um processo transacional e atômico. Ou a célula é criada completamente funcional, ou é revertida. Não existem "meias-células".

1.  **Detecção:** O Brokkr detecta que a `UBC-01` excedeu o _Threshold_ definido no CRD (ex: 300 TPS por 30s).
2.  **Validação:** Verifica _Safety Rails_ (Existe quota no Stamp? Estamos em Cool-down?).
3.  **Execução (Atomic Rollout):**
    - **Identidade:** Criação do Namespace `bifrost-ubc-02`.
    - **Dados:** Conexão no YugabyteDB para criar Role e Schema isolados. Credenciais salvas em Secret.
    - **Compute:** Deploy dos StatefulSets (Huginn + `yggdrasil-sidecar`).
    - **Rede:** Criação de Services e Ingress.
4.  **Publicação:** Somente após os _Readiness Probes_ passarem, o Brokkr chama o Heimdall para registrar a nova célula na topologia global.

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

### 4.2 Estratégias de Dados ([ADR-BROKKR-06](#10-registros-de-decisão-arquitetural-adrs), [ADR-BROKKR-07](#10-registros-de-decisão-arquitetural-adrs))

Ao criar uma nova célula, o Brokkr aplica uma das seguintes estratégias baseadas na configuração do Tenant:

#### A. Fresh Start (Padrão)

A nova célula nasce vazia. O Heimdall começa a rotear novos clientes ou transações "sem estado" para esta nova unidade.

- **Caso de Uso:** Crescimento orgânico, Black Friday.
- **Vantagem:** Zero risco de migração de dados.

#### B. Cell Splitting (Avançado)

Usado quando um único Tenant satura uma célula ("Vizinho Barulhento").

- **Ação:** O Brokkr provisiona a `UBC-02` e altera a "Home Cell" do Tenant X para lá.
- **Mecanismo:**
  1.  O Brokkr cria a nova célula `UBC-02`.
  2.  Após o _Health Check_ positivo, o Brokkr invoca o endpoint `Update_Tenant_Topology` no Heimdall.
  3.  O Heimdall atualiza o mapa global e propaga a mudança para os SDKs (Muninn) via _gossip_ ou _polling_.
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

## 5. Resiliência e Proteção (Safety Rails) ([ADR-BROKKR-08](#10-registros-de-decisão-arquitetural-adrs))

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

---

## 6. Governança e Operação

O comportamento do Brokkr não é _hardcoded_; é governado via políticas aplicadas no cluster.

### 6.1 Permissões (RBAC)

O Brokkr roda com uma ServiceAccount privilegiada (`ClusterRole`), permitindo:

- Gerenciar Namespaces.
- Criar/Editar/Deletar Deployments, Services, Secrets, Ingresses.
- Não possui acesso a dados sensíveis de negócio (conteúdo das tabelas), apenas DDL.

### 6.2 Auditoria e Rastreabilidade

Todas as ações do Brokkr são auditáveis para fins de compliance e troubleshooting.

- **Kubernetes Events:** Cada ação de reconciliação (ex: `ScalingUp`, `ProvisioningFailed`) gera um Evento nativo no Kubernetes, visível via `kubectl get events`.
- **Structured Logs:** Logs JSON detalhados são enviados para o Loki, contendo `reconcile_id`, `crd_name` e `reason` para cada operação.
- **Audit Trail:** O Brokkr registra a "intenção" (CRD Spec) e o "resultado" (CRD Status), permitindo reconstruir o histórico de mudanças de estado de qualquer célula.

### 6.3 Gestão de Configuração (GitOps)

As políticas que governam o Brokkr não são manuais.

- **Versionamento:** Os CRDs `CellAutoscaler` são armazenados em repositórios Git.
- **Aplicação:** O ArgoCD sincroniza as políticas do Git para o Cluster. O Brokkr então lê essas políticas para decidir quando escalar.
- **Imutabilidade:** Ninguém altera configurações diretamente no cluster ("ClickOps" é proibido). Mudanças devem passar por Pull Request e aprovação.

---

## 7. Observabilidade e Telemetria

O Brokkr não apenas consome métricas, mas também é uma fonte rica de telemetria sobre a saúde da infraestrutura local.

### 7.1 Métricas do Operador (Prometheus)

O operador expõe métricas no endpoint `/metrics` (porta 8080) seguindo as práticas do Prometheus Operator.

| Métrica                             | Tipo      | Descrição                                          | Labels                                 |
| :---------------------------------- | :-------- | :------------------------------------------------- | :------------------------------------- |
| `brokkr_reconcile_duration_seconds` | Histogram | Tempo gasto no loop de reconciliação.              | `controller`, `result` (success/error) |
| `brokkr_provisioning_errors_total`  | Counter   | Total de falhas na criação de células (The Forge). | `reason` (quota/db_error/k8s_error)    |
| `brokkr_active_ubcs`                | Gauge     | Número atual de células ativas no Stamp.           | `state` (active/draining)              |
| `brokkr_stamp_saturation_ratio`     | Gauge     | % de ocupação do Stamp em relação ao Cap.          | `none`                                 |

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

### 7.3 Arquitetura de Observabilidade (HA & Scope) ([ADR-BROKKR-10](#10-registros-de-decisão-arquitetural-adrs))

Para evitar que a observabilidade se torne um ponto único de falha (SPOF) ou um gargalo de escala, adotamos uma estratégia descentralizada:

1.  **Escopo Limitado (Per-Stamp):** Não existe um "Prometheus Global" para autoscaling. Cada Stamp possui seu próprio stack de métricas. O volume de dados é finito e previsível (limitado pelo _Stamp Cap_).
2.  **Alta Disponibilidade (HA):** O Prometheus roda em par (`prometheus-0`, `prometheus-1`) com deduplicação. Se uma réplica falhar, a outra garante a continuidade da Mitose.
3.  **Modo Fail-Static:** Se _ambas_ as réplicas falharem (Cegueira Total), o Brokkr entra em modo de segurança:
    - **Ação:** Congela a escala (não cria nem remove células).
    - **Impacto:** A elasticidade é perdida temporariamente, mas o **processamento de transações (Huginn) continua inalterado**. O plano de dados não depende do plano de controle para funcionar.

---

## 8. Especificações de Interfaces (CRDs e Protocolos) ([ADR-BROKKR-09](#10-registros-de-decisão-arquitetural-adrs))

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
  version: "v2.1.0"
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
| **Brokkr** | **K8s API Server**      | **Crítica** | Incapacidade total de gerenciar recursos.  | N/A (Falha de Cluster).                                            | -               |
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
| **[ADR-BROKKR-01](#10-registros-de-decisão-arquitetural-adrs)** | **Escopo Local por Stamp**            | O Brokkr é limitado ao escopo de um único Infrastructure Stamp (Cluster).                   | Requer múltiplos operadores rodando em paralelo (um por cluster). |
| **[ADR-BROKKR-02](#10-registros-de-decisão-arquitetural-adrs)** | **Pattern Kubernetes Operator**       | Utilizar o padrão Operator com _Reconciliation Loops_ contínuos.                            | Self-Healing e integração nativa com K8s.                         |
| **[ADR-BROKKR-03](#10-registros-de-decisão-arquitetural-adrs)** | **Proibição de Auto-Provisionamento** | Retira da UBC a permissão de criar infra, centralizando no Brokkr.                          | Centraliza a segurança e controle de recursos.                    |
| **[ADR-BROKKR-04](#10-registros-de-decisão-arquitetural-adrs)** | **Estratégia Baseada em Métricas**    | Estabelece o Prometheus e Thresholds declarativos como gatilho de escala.                   | Dependência crítica do Prometheus.                                |
| **[ADR-BROKKR-05](#10-registros-de-decisão-arquitetural-adrs)** | **Provisionamento Atômico**           | O processo de criação (The Forge) deve ser transacional.                                    | Garante que toda célula ativa é funcional.                        |
| **[ADR-BROKKR-06](#10-registros-de-decisão-arquitetural-adrs)** | **Estratégia Fresh Start**            | Define que novas células nascem vazias de dados (padrão).                                   | Simplifica a escala horizontal.                                   |
| **[ADR-BROKKR-07](#10-registros-de-decisão-arquitetural-adrs)** | **Cell Splitting (Advanced)**         | Permite mover Tenants logicamente para novas células sem mover dados físicos.               | Permite lidar com "Vizinhos Barulhentos".                         |
| **[ADR-BROKKR-08](#10-registros-de-decisão-arquitetural-adrs)** | **Safety Rails de Auto-Scaling**      | Implementar travas rígidas: _Stamp Cap_, _Cool-down_ e _Anti-Flapping_.                     | Protege o cluster contra exaustão de recursos.                    |
| **[ADR-BROKKR-09](#10-registros-de-decisão-arquitetural-adrs)** | **Contrato via CRDs**                 | Define o uso de `CellAutoscaler` e `UnifiedBusinessCell` como fonte da verdade declarativa. | Interface clara para GitOps.                                      |
| **[ADR-BROKKR-10](#10-registros-de-decisão-arquitetural-adrs)** | **Estratégia Fail-Static**            | Congela a escala em caso de falha do Prometheus, priorizando a estabilidade do Data Plane.  | Proteção contra ações destrutivas por cegueira de métricas.       |

<!-- ANEXO A: Diagramas C4 -->
<!-- ANEXO B: Fluxos e Sequence Diagrams -->
<!-- ANEXO C: SLOs e Garantias -->
