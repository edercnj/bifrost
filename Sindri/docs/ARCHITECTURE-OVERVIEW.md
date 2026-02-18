---
id: sindri-global-provisioner
title: Sindri
type: Infrastructure-Spec
version: 3.0.0 (Bifrost Chain Provisioner)
compatibility: ["vanir-v3.0", "bifrost-v3.0", "heimdall-v3.0"]
tech_stack:
  [
    "Java 21 (API)",
    "Go 1.22 (Controller/Operator)",
    "Crossplane 1.15.2",
    "Terraform 1.9.4",
    "Stamp API (CAPI) 1.7.2",
    "Prometheus Federation 2.50.1",
    "Thanos 0.35.1",
    "YugabyteDB 2.20.2",
    "Helm 3.15.3",
    "Yugabyte Operator (Orchestration)",
    "Yggdrasil Topology Operator (Placement)",
  ]
domain: Infrastructure-Core
owners: ["Platform Engineering Team"]
status: Final
---

## 🔥 Sindri

**Tipo:** Global Infrastructure Provisioner / Multi-Stamp Orchestrator
**Versão:** 3.0.0 (Bifrost Chain Provisioner)
**Status:** Final
**Escopo:** Global (Control Plane)
**Responsabilidade:** Provisionar Stamps Kubernetes (Stamps), Redes e Bancos de
Dados Físicos quando a capacidade regional se esgota.
**Compatibilidade:** `["vanir-v3.0", "bifrost-v3.0", "heimdall-v3.0"]`

Esses rótulos referenciam o contrato de **Stamp/Topology v2.2+**, compatível com
**Bifrost 2.4** e **Heimdall 2.3** enquanto os formatos de **CRDs** e dos
eventos **CellUp/Stamp** não forem quebrados.

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                                                                                                                                 |
| ------ | ---------- | --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 3.0.0  | 2026-02-16 | Technical Writer (AI) | Arquitetura final para Bifrost Chain Provisioner: consolidação de multi-cloud via Crossplane, Leader Election via YugabyteDB Global com Raft, diagramas atualizados de Topology Global. |
| 2.3.0  | 2025-12-04 | Technical Writer (AI) | Introdução do sindri-state-store Kubernetes-native ancorado no Stamp‑MGMT (Yugabyte/MinIO), remoção da dependência obrigatória de S3 e documentação do fluxo Genesis com bifrost-genesis. |
| 2.2.0  | 2025-11-28 | Antigravity           | Atualização de versão para alinhamento com Control Plane v2.2.                                                                                                                            |
| 2.1.0  | 2025-11-27 | Bifrost Architect     | Correção de Auditoria: Go 1.22, Versões IaC, ADR Namespaces.                                                                                                                              |
| 1.0.0  | 2025-11-27 | Bifrost Architect     | Refatoração completa para o Golden Template. Adição de ADRs 01-09. Inclusão de analogia mitológica. Preservação de diagramas de provisionamento e CRDs.                                   |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                    | Definição                                                                                                                      |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------ |
| **Sindri**               | O "Arquiteto". Operador global que gerencia o ciclo de vida da infraestrutura física (Cloud Resources).                        |
| **Infrastructure Stamp** | Unidade física padronizada e isolada contendo: 1 Stamp K8s + 1 Stamp YugabyteDB + VPC.                                         |
| **Regional Capacity**    | A soma da capacidade de todos os Stamps ativos em uma região geográfica (ex: us-east-1).                                       |
| **Stamp Rotation**       | Processo de criar um Stamp novo e destruir um antigo para atualizações de versão (Blue/Green de Stamps).                       |
| **Bootstrap**            | O processo de inicializar um cluster virgem instalando os componentes base (Ingress, Prometheus e Brokkr).                     |
| **Crossplane**           | Ferramenta de IaC que permite provisionar recursos de nuvem usando manifestos Kubernetes.                                      |
| **CAPI**                 | _Cluster API_. Padrão declarativo para criar, escalar e atualizar clusters Kubernetes de forma consistente.                    |
| **Cell**                 | **Unified Business Cell**. A unidade atômica de infraestrutura lógica (Namespace + Deployments).                               |
| **Heimdall Global**      | Instância global do serviço de descoberta que aponta para os Ingresses de cada Stamp Regional.                                 |
| **Brokkr**               | O "Ferreiro Local". Operator que roda dentro de cada Stamp e gerencia o ciclo de vida das Cells.                               |
| **Draupnir**             | O anel multiplicador de Odin. Referência mitológica ao componente de replicação de dados (se aplicável) ou ao próprio scaling. |

---

## 1. Sumário Executivo

O **Sindri** é a entidade soberana de infraestrutura do Bifrost. Enquanto o
Brokkr gerencia o interior dos clusters (Cells), o Sindri gerencia a existência
dos próprios clusters.

> **Nota Mitológica:** Na mitologia nórdica, Sindri (ou Eitri) era um dos irmãos
> anões ferreiros que forjaram os maiores tesouros dos deuses, incluindo o
> Mjölnir (martelo de Thor) e o Draupnir (anel de Odin). Analogamente, este
> componente é o "Ferreiro Mestre" que forja a infraestrutura física (Stamps e
> Redes) onde o sistema habita, garantindo que sempre haja recursos disponíveis
> para a expansão do Bifrost.

Ele resolve o problema de "Limites Físicos do Kubernetes". Em vez de crescer um
único cluster regional indefinidamente (criando um SPOF gigante), o Sindri
monitora a saturação da região e, proativamente, "forja" novos Stamps (Stamps)
na nuvem. Isso garante que o Blast Radius de uma falha crítica de infraestrutura
seja limitado a um único Stamp, e não à região inteira.

---

## 2. Stack Tecnológico

O Sindri utiliza ferramentas modernas de orquestração para abstrair a
complexidade multi-cloud.

| Domínio           | Componente              | Nome Técnico         | Tecnologia / Padrão                               | Justificativa Arquitetural                                                                                                                                                                    |
| :---------------- | :---------------------- | :------------------- | :------------------------------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Orchestration** | **Cloud Resources**     | `crossplane`         | **Crossplane v1.15+**                             | Gerenciamento de recursos de nuvem (AWS/Azure) via manifestos K8s. **Crossplane** atua como Control Plane, delegando configurações complexas ao **Terraform** via Provider quando necessário. |
| **Lifecycle**     | **K8s Clusters**        | `cluster-api` (CAPI) | **Stamp API v1.7+**                               | Padrão declarativo para criar, escalar e atualizar clusters Kubernetes de forma consistente.                                                                                                  |
| **Control Loop**  | **Controller**          | `sindri-controller`  | **Go 1.22 (Operator)**                            | Loop de controle global que monitora capacidade e orquestra pipelines de criação de Stamp. ❌ Mantém Go (K8s Operator).                                                                       |
| **Management**    | **API / CLI**           | `sindri-api`         | **Java 21 / Quarkus**                             | API de Gestão para SREs aplicarem políticas e forçarem rotação de Stamps.                                                                                                                     |
| **State**         | **State Store**         | `sindri-state-store` | **Kubernetes (YugabyteDB Global / MinIO Global)** | Camada de armazenamento de estado (Terraform/Crossplane, logs de execução) no Stamp‑MGMT; utiliza YugabyteDB Global e/ou MinIO Global conforme .                                              |
| **Observability** | **Metrics Aggregation** | `thanos-querier`     | **Thanos v0.35+**                                 | Agregação global de métricas vindas de todos os Brokkrs regionais para decisão de scaling.                                                                                                    |

> Dev/CI: quando for necessário simular backends S3/Dynamo para
> Terraform/Crossplane, deve-se usar **LocalStack** (mock AWS) .. Em
> staging/prod, o Sindri utiliza sempre o `sindri-state-store` no Stamp‑MGMT
> (Yugabyte/MinIO), sem dependência de S3 gerenciado.

### 2.1 Persistência de Estado (Via Yggdrasil Sidecar)

Para remover a dependência obrigatória de Object Storage gerenciado (S3) e
alinhar o Sindri ao modelo canônico de Stamp‑MGMT do Bifrost, todo o estado de
infraestrutura é persistido no **Yggdrasil Global Store** através do **Yggdrasil
Sidecar**.

- **Fluxo:** `Sindri Controller` -> `localhost:50051 (Sidecar)` -> `YugabyteDB
Global`.
- **Schema:** O estado do Terraform/Crossplane é armazenado em tabelas BLOB
  dedicadas no schema `sindri` dentro do YugabyteDB Global.
- **Racional:** O Sidecar gerencia a conexão, autenticação mTLS e retries,
  simplificando o código do Sindri.

### 2.2 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro da orquestração global:

#### 1. Sindri Controller (The Architect)

- **Nome Técnico:** `sindri-controller`
- **Papel:** Loop de Controle Global.
- **Responsabilidade:** Monitora a ocupação regional (throughput/latência
  reportada pelos Brokkrs), decide quando escalar (Start Provisioning) e
  orquestra o pipeline de infraestrutura (Terraform/Crossplane).
- **Por que existe:** Centraliza a inteligência de "Elasticidade Infinita",
  garantindo que sempre haja hardware pronto antes que a demanda sature a
  região.

#### 2. Sindri API (The Interface)

- **Nome Técnico:** `sindri-api`
- **Papel:** Porta de Entrada de Gestão.
- **Responsabilidade:** Recebe comandos dos SREs e da CLI de Governança para
  aplicar políticas (`InfrastructurePolicy`) ou forçar rotações
  (`ForceRotation`).
- **Por que existe:** Permite intervenção humana segura e auditada no piloto
  automático da infraestrutura.

#### 3. Sindri Persistence (via Sidecar)

- **Nome Técnico:** `yggdrasil-sidecar`
- **Papel:** Universal Data Agent.
- **Responsabilidade:** Abstrai a conexão com o YugabyteDB Global. O Sindri
  conecta no Sidecar via gRPC local para persistir estado e adquirir locks.
- **Por que existe:** Centraliza a lógica de autenticação, discovery e retries
  do banco global.

### 2.3 Mapa de Interações e Componentes

Abaixo, a visão unificada de como os componentes internos do Sindri conversam
com o mundo exterior.

```mermaid
graph TD
    subgraph "Sindri Domain (Control Plane)"
        API[sindri-api]
        Controller[sindri-controller]
        Sidecar[yggdrasil-sidecar]
    end

    subgraph "External Systems"
        SRE(("SRE / CLI"))
        Thanos["Thanos Global"]
        Vanir["Vanir (Placement)"]
        Heimdall["Heimdall (Discovery)"]
        YB[("YugabyteDB Global")]
        Cloud["AWS / Azure API"]
    end

    %% Fluxo de Gestão
    SRE -->|"1. Update Policy / Force Rotate"| API
    API -->|"2. Update CRD"| Controller

    %% Fluxo de Controle
    Thanos -->|"3. Metrics Push"| Controller
    Controller -->|"4. Provisioning"| Cloud
    Controller -->|"5. Lease / State"| Sidecar
    Sidecar -->|"6. Persist"| YB

    %% Fluxo de Notificação
    Vanir -.->|"7. Check Capacity"| Controller
    Controller -.->|"8. Publish Topology"| Heimdall

    click API href "./sindri-api.md" "Ver Detalhes da API"
    click Controller href "./sindri-controller.md" "Ver Detalhes do Controller"
```

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A arquitetura do Sindri é guiada pela necessidade de elasticidade infinita e
isolamento de falhas:

1. **Global Orchestrator:** O Sindri atua como um plano de controle global,
   gerenciando recursos em múltiplas regiões e nuvens a partir de um ponto
   central.
2. **Universal Compute Plane:** Padronização do Kubernetes como a camada de
   abstração de computação, independentemente do provedor de nuvem subjacente.
3. **Infrastructure Stamps:** A unidade atômica de escala não é o servidor, mas
   o Stamp (Stamp + Dados + Rede), garantindo isolamento total.

### 3.2 Componentes e Serviços

A arquitetura é materializada nos seguintes componentes deployáveis no Control
Plane Global:

| Nome Técnico         | Tipo                      | Stack               | Responsabilidade                                                                                                               | Referência                                     |
| :------------------- | :------------------------ | :------------------ | :----------------------------------------------------------------------------------------------------------------------------- | :--------------------------------------------- |
| `sindri-controller`  | **Operator** (Deployment) | Go 1.22             | Loop de controle global. Monitora capacidade regional, decide scaling e orquestra pipelines de criação de Stamp. ❌ Mantém Go. | [sindri-controller.md](./sindri-controller.md) |
| `sindri-api`         | **Service** (Deployment)  | Java 21             | API de Gestão para SREs (CLI/Portal). Permite aplicar `InfrastructurePolicy` e forçar rotação de Stamps.                       | [sindri-api.md](./sindri-api.md)               |
| `crossplane`         | **Operator**              | Crossplane          | Abstração de recursos de nuvem (VPC, Subnet, NAT). O Sindri aplica manifestos Crossplane para criar a base.                    |                                                |
| `cluster-api`        | **Operator**              | CAPI                | Gerencia o ciclo de vida dos clusters Kubernetes dos Stamps (`MachineDeployment`, `KubeadmControlPlane`).                      |                                                |
| `yggdrasil-sidecar`  | **Data Agent** (Sidecar)  | Java 21 / Quarkus   | Porta de entrada universal para persistência. O Sindri usa o Sidecar em modo Global para persistir estado no YugabyteDB.       |                                                |
| `sindri-lease-table` | **Schema** (YB Table)     | YugabyteDB (Global) | Tabela para Leader Election (`sindri_leader_lease`) e metadados leves de Stamps. Acessada via Sidecar.                         |                                                |

### 3.2.1 Recursos Customizados (CRDs)

| Nome do Operador     | CRDs Gerenciados                    | Escopo | Origem | Descrição                                                                                                            |
| :------------------- | :---------------------------------- | :----- | :----- | :------------------------------------------------------------------------------------------------------------------- |
| `crossplane`         | `CompositeResourceDefinition` (XRD) | Global |        | Abstração de recursos de nuvem (VPC, Subnet, NAT). O Sindri aplica manifestos Crossplane para criar a base do Stamp. |
| `cluster-api` (CAPI) | `Stamp`, `MachineDeployment`        | Global |        | Gerencia o ciclo de vida dos clusters Kubernetes dos Stamps.                                                         |
| `sindri-operator`    | `InfrastructurePolicy`, `Stamp`     | Global |        | _Implícito:_ O próprio `sindri-controller` atua como operador desses CRDs customizados.                              |

### 3.2 O Modelo "Stamp" (Unidade de Infraestrutura)

Para o Sindri, um "Stamp" é um objeto atômico. Ele não cria "uma VM"; ele cria
um ambiente completo.

**Composição de um Stamp (v1):**

- **Rede:** VPC dedicada, Subnets Privadas/Públicas, NAT Gateway.
- **Language:** Go 1.22
- **Compute:** Stamp Kubernetes Gerenciado (EKS/AKS/GKE) com Node Pools
  Autoscaling.
- **Dados:** Stamp YugabyteDB dedicado (rodando dentro ou ao lado do K8s).
- **Base Apps:** Brokkr, Ingress Controller, SPIRE Agent (mTLS), Fluentd,
  Keycloak, Prometheus Stack (Local HA).

#### Diagrama de Composição do Stamp

```mermaid
graph TB
    subgraph Stamp ["📦 Infrastructure Stamp (Unit)"]
        style Stamp fill:#f5f5f5,stroke:#333,stroke-width:2px, color:#000

        subgraph Network ["🌐 Network Layer"]
            style Network fill:#e3f2fd,stroke:#2196f3, color:#000
            VPC["☁️ VPC / VNet"]
            NAT["🔌 NAT Gateway"]
        end

        subgraph Compute ["⚙️ Compute Layer"]
            style Compute fill:#e8f5e9,stroke:#4caf50, color:#000
            K8s["☸️ Kubernetes Cluster (EKS/AKS)"]

            subgraph Base_Apps ["🛠️ Base Apps"]
                style Base_Apps fill:#fff,stroke:#666
                Brokkr["🔨 Brokkr Operator"]
                Ingress["🚪 Ingress Controller"]
                SPIRE["🛡️ SPIRE Agent"]
                Fluentd["📝 Fluentd"]
                Keycloak["🔑 Keycloak"]
            end
        end

        subgraph Data ["💾 Data Layer"]
            style Data fill:#fff3e0,stroke:#ff9800, color:#000
            YB["🐘 YugabyteDB Stamp"]
        end
    end

    %% Relations
    VPC -- "Hosts" --> K8s
    VPC -- "Hosts" --> YB
    K8s -- "Runs" --> Base_Apps
    Brokkr -- "Manages" --> YB
    Ingress -- "Routes" --> Brokkr
```

### 3.3 Máquina de Estados de Provisionamento

O Sindri opera em um loop de controle global, observando métricas agregadas de
todos os Stamps existentes.

1. **Monitoramento (Watch):** O Sindri soma a capacidade de todos os Brokkrs da
   região `sa-east-1`.
   - Ex: Stamp A (45/50 Cells) + Stamp B (48/50 Cells) = 93% Ocupado.
2. **Decisão (Trigger):** Se Ocupação Regional > 80%, iniciar criação do Stamp
   C.
3. **Forja (Provisioning):**
   - Chama API da AWS para criar VPC e EKS.
   - Instala `yugabyte-operator` e aplica CRDs de `YBCluster`.
4. **Bootstrap:** Instala o Brokkr no novo cluster.
5. **Ativação:** Registra o novo Stamp no Heimdall Global e no DNS.

```mermaid
stateDiagram-v2
    [*] --> Draft

    Draft --> Provisioning : Trigger (Occupancy > 80%)
    Provisioning --> Bootstrapping : Cloud API OK

    Bootstrapping --> Ready : Health Check OK
    Ready --> Draining : Rotation Triggered

    Draining --> Destroyed : Cell Count = 0
    Destroyed --> [*]
```

#### Definição dos Estados

| Estado            | Significado                                                                                                                                             |
| :---------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Draft**         | Stamp planejado mas ainda não existe.                                                                                                                   |
| **Provisioning**  | Sindri criando infraestrutura física (VPC, VMs) na Cloud.                                                                                               |
| **Bootstrapping** | Infra pronta, Sindri instalando Base Apps (Brokkr, YB).                                                                                                 |
| **Ready**         | Stamp ativo, saudável e aceitando novas cargas (Cells).                                                                                                 |
| **Draining**      | **Modo de Evacuação.** O Stamp para de aceitar novas Cells e aguarda as existentes migrarem ou encerrarem. Nenhuma destruição ocorre até `CellCount=0`. |
| **Destroyed**     | Recursos físicos removidos para economizar custos.                                                                                                      |

```mermaid
graph TB
    subgraph Global_Control_Plane ["🌍 Control Plane (O Olimpo)"]
        style Global_Control_Plane fill:#e8f5e9,stroke:#4caf50,color:#000
        Sindri["🔥 sindri-controller"]
        Metrics["📊 Global Metrics Aggregator"]
    end

    subgraph AWS_Cloud ["☁️ AWS Region: us-east-1"]
        style AWS_Cloud fill:#fff3e0,stroke:#ff9800,color:#000

        subgraph Cluster_1 ["Stamp 1 (Stamp Cheio)"]
            Brokkr1["🔨 Brokkr (Local)"]
            UBCs1["🏢 50 Cells Ativas"]
        end

        subgraph Cluster_2 ["Stamp 2 (Stamp Novo)"]
            style Cluster_2 stroke-dasharray: 5 5,color:#000
            Brokkr2["🔨 Brokkr (Local)"]
            UBCs2["🏗️ Cells sendo criadas..."]
        end
    end

    %% Fluxo de Decisão
    Brokkr1 -- "1. Reporta: Estou Cheio!" --> Metrics
    Metrics -- "2. Alerta de Capacidade" --> Sindri

    Sindri -- "3. Terraform/Crossplane" --> Brokkr2

    %% O Sindri instala o Brokkr no novo cluster
    Sindri -.->|"4. Bootstraps"| Brokkr2

    %% O Brokkr assume dali pra frente
    Brokkr2 -- "5. Cria Namespaces" --> UBCs2
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.0 Gatilhos do Sistema (Triggers)

O Sindri não age aleatoriamente. Cada ação de infraestrutura é resposta a um
gatilho explícito.

| Gatilho              | Tipo                | Fonte                | Ação do Sindri                                 | Link                                                    |
| :------------------- | :------------------ | :------------------- | :--------------------------------------------- | :------------------------------------------------------ |
| **Capacidade > 80%** | **Automático**      | **Metrics (Thanos)** | Inicia "The Forge" para criar novo Stamp.      | [The Forge](#41-the-forge-pipeline-de-criação-de-stamp) |
| **Policy Change**    | **Manual (Config)** | **API (SRE)**        | Se versão mudou, inicia Rotation (Blue/Green). | [Sindri API](./sindri-api.md)                           |
| **Emergency Halt**   | **Manual (Panic)**  | **API (SRE)**        | Para imediatamente qualquer provisionamento.   | [Sindri API](./sindri-api.md)                           |
| **Force Rotation**   | **Manual (Fix)**    | **API (SRE)**        | Marca Stamp para Draining e cria substituto.   | [Sindri API](./sindri-api.md)                           |

### 4.1 The Forge: Pipeline de Criação de Stamp

O Sindri abstrai a complexidade de múltiplos provedores de nuvem através de um
pipeline de provisionamento robusto.

```mermaid
sequenceDiagram
    autonumber
    participant Metrics as "📊 Thanos (Metrics)"
    participant Sindri as "🔥 sindri-controller"
    participant Cloud as "☁️ AWS/Azure API"
    participant NewK8s as "🏗️ Novo Stamp"
    participant Brokkr as "🔨 Novo Brokkr"

    loop Monitoring
        Sindri->>Metrics: GetRegionalCapacity(Region="BR")
        Metrics-->>Sindri: 92% Used
    end

    Note over Sindri: Threshold Excedido! Iniciando Forja.

    rect rgb(240, 248, 255)
        Note over Sindri: Fase 1: Infra Física (Lenta ~15min)
        Sindri->>Cloud: CreateVPC()
        Sindri->>Cloud: CreateK8sCluster(EKS)
        Cloud-->>Sindri: Stamp Ready (Kubeconfig)
    end

    rect rgb(255, 250, 230)
        Note over Sindri: Fase 2: Dados
        Sindri->>NewK8s: Install(yugabyte-operator)
        Sindri->>NewK8s: Apply(YBCluster CRD)
        Note right of NewK8s: Provisionando SSDs e Pods de Banco...
    end

    rect rgb(230, 255, 230)
        Note over Sindri: Fase 3: Bootstrap (Entrega ao Brokkr)
        Sindri->>NewK8s: Helm Install (Brokkr, Ingress, Prometheus)
        NewK8s-->>Brokkr: Start Process
        Brokkr->>Sindri: Heartbeat (I am Alive & Empty)
    end

    Sindri->>Metrics: RegisterNewCapacity(+50 Slots)
```

### 4.2 Eventos de Ciclo de Vida (RabbitMQ)

O Sindri emite eventos para notificar outros sistemas globais sobre mudanças na
infraestrutura física.

| Tópico / Subject         | Tipo      | Produtores          | Consumidores                | Origem | Descrição                                            |
| :----------------------- | :-------- | :------------------ | :-------------------------- | :----- | :--------------------------------------------------- |
| `sindri.stamp.lifecycle` | **Event** | `sindri-controller` | `heimdall-publisher`, Audit |        | Notifica quando um Stamp está `READY` ou `DRAINING`. |

---

### 4.3 Integração com Vanir / Heimdall / Muninn (Placement → Stamp/Cell)

Este fluxo conecta o Sindri ao plano lógico de placement (Vanir) e ao plano de
descoberta/roteamento (Heimdall/Muninn), explicitando como a decisão de
capacidade resulta em novos Stamps/Cells expostos para consumo.

```mermaid
sequenceDiagram
    participant Vanir as "Vanir (Placement)"
    participant Sindri as "Sindri"
    participant Brokkr as "Brokkr"
    participant Heimdall as "Heimdall"
    participant Muninn as "Muninn"

    Vanir->>Sindri: CheckStampCapacity(request)
    Sindri->>Sindri: Avalia capacidade no sindri-state-store
    Sindri->>Brokkr: Create Stamp/Cell(order)
    Brokkr-->>Sindri: Resultado do provisionamento
    Sindri-->>Heimdall: Atualização de mapa / topologia
    Heimdall-->>Muninn: Publish Map / rotas
    Muninn-->>Vanir: Fetch / resolução de destino
```

## 5. Resiliência e Manutenção

Além de crescer, o Sindri é responsável pela manutenção segura da infraestrutura
via **Immutable Infrastructure**.

### 5.1 Stamp Rotation (Blue/Green Stamps)

Jamais atualizamos um cluster Kubernetes em produção "in-place" (arriscado). O
Sindri executa a rotação:

1. **Criação:** Sindri cria um Stamp V2 (ex: K8s v1.30) ao lado do Stamp V1 (ex:
   K8s v1.29).
2. **Drenagem:** Sindri ordena ao Brokkr V1: "Entre em Drain Mode".
   - O Brokkr V1 para de criar novas Cells.
   - O Brokkr V1 começa a migrar (ou recriar) Cells no Stamp V2 (via
     orquestração do Sindri).
3. **Destruição:** Quando o Stamp V1 estiver vazio e seguro, o Sindri chama a
   API da Cloud para `DestroyCluster()`.

> **Nota sobre Dados (Data Lifecycle):**
>
> - **Stamp A (Antigo):** A instância local do YugabyteDB é **DESTRUÍDA** junto
>   com o cluster.
>   - _Critérios de Segurança (Drenagem):_ O Sindri só autoriza a destruição
>     quando:
>     1. **Cell Count == 0:** Nenhuma transação ativa ou cliente conectado.
>     2. **Replication Lag = 0 por 1 min contínuo:** O Streamer confirma que todos
>        os eventos do WAL foram ingeridos pelo Forseti (Global) dentro desse
>        limite de atraso.
> - **Stamp B (Novo):** Nasce com um YugabyteDB **NOVO e VAZIO**.
>   - _População:_ O Brokkr/Apps são responsáveis por re-hidratar caches ou dados
>     necessários a partir do Global Store (`vanir`) se necessário. O Stamp novo
>     não herda o disco do antigo.

#### Sequência de Rotação (Blue/Green)

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "🔥 sindri-controller"
    participant Cloud as "☁️ Cloud API"
    participant BrokkrV1 as "🔨 Brokkr V1 (Old)"
    participant BrokkrV2 as "🔨 Brokkr V2 (New)"

    rect rgb(230, 255, 230)
        Note over Sindri, BrokkrV2: Fase 1: Criação (Green)
        Sindri->>Cloud: CreateStamp(Version="v1.30")
        Cloud-->>Sindri: Stamp V2 Ready
        Sindri->>BrokkrV2: Bootstrap()
        BrokkrV2-->>Sindri: Ready to Serve
    end

    rect rgb(255, 250, 230)
        Note over Sindri, BrokkrV1: Fase 2: Drenagem (Blue)
        Sindri->>BrokkrV1: SetState(DRAINING)

        loop Migration
            BrokkrV1->>BrokkrV1: Stop New Cells
            BrokkrV1->>BrokkrV2: Migrate Traffic (GSLB)
        end

        BrokkrV1-->>Sindri: Cell Count = 0
    end

    rect rgb(255, 230, 230)
        Note over Sindri, Cloud: Fase 3: Destruição
        Sindri->>BrokkrV1: Verify(CellCount == 0)
        BrokkrV1-->>Sindri: Confirmed
        Note over Sindri: Grace Period (1h Safety)
        Sindri->>Cloud: DestroyStamp(V1)
        Cloud-->>Sindri: Resources Deleted
    end
```

> **Safety Measures (Decommissioning):**
>
> 1. **Draining:** O Sindri marca o Stamp como `DRAINING`. O Brokkr para de
>    aceitar novos workloads (Cells).
> 2. **Grace Period:** Mesmo após o contador de Cells chegar a zero, o Sindri
>    aguarda um período de segurança (configurável, ex: 1h) para garantir que logs
>    finais sejam exportados e conexões residuais (long-lived) sejam encerradas
>    naturalmente.
> 3. **Hard Stop:** Se após o Grace Period ainda houver Cells "presas", o Sindri
>    força a destruição e emite um alerta de "Unclean Termination".

### Diagrama: Pipeline de Criação de Stamp

```mermaid
sequenceDiagram
    autonumber
    participant Thanos as "Thanos (Metrics)"
    participant Sindri as "Sindri Controller"
    participant Crossplane as "Crossplane"
    participant CAPI as "Stamp API"
    participant Stamp as "Stamp (EKS/AKS + YB)"
    participant Brokkr as "Brokkr"

    Thanos-->>Sindri: Capacidade > threshold
    Sindri->>Crossplane: Apply VPC/Subnet/NAT
    Crossplane-->>Sindri: Infra OK
    Sindri->>CAPI: Create Stamp
    CAPI-->>Sindri: Stamp Ready
    Sindri->>Stamp: Install Base Apps (Ingress, SPIRE, Prom)
    Sindri->>Stamp: Deploy Brokkr/Yugabyte Operator
    Stamp-->>Sindri: Ready
    Sindri-->>Brokkr: Register Stamp
```

### 5.2 Alta Disponibilidade (Disaster Recovery)

O Sindri é um componente crítico, mas não está no "Hot Path" das transações. Sua
indisponibilidade impede _autoscale_, mas não para as vendas.

#### Estratégia Multi-Region Consensus (Raft)

> **Nota:** O Stamp Global deve abranger **no mínimo 3 regiões** (ex: US, EU,
> BR) para garantir quórum em caso de falha completa de uma região.

Para evitar conflitos de provisionamento (Split-Brain na Cloud API):

1. **Deploy:** O Sindri é implantado em duas regiões de gestão (ex:
   `mgmt-us-east` e `mgmt-eu-west`).
2. **State:** O estado da infraestrutura (Terraform/Crossplane) é armazenado no
   `sindri-state-store` rodando em Kubernetes (Yugabyte/MinIO) no Stamp‑MGMT,
   com replicação xCluster ou espelhamento entre instâncias de Stamp‑MGMT.
3. **Leader Election:** As instâncias do Sindri utilizam o **YugabyteDB Global**
   como árbitro. Elas competem para adquirir um _Lease_ (registro com TTL) na
   tabela de controle `sindri-lease-table`.
   - **Lease TTL:** 30 segundos.
   - **Renew Interval:** 10 segundos.
   - **Failover Window:** ~35 segundos (3 missed heartbeats + margem).
4. **Failover:** Se o Líder na região `us-east` falhar e parar de renovar o
   Lease (Heartbeat), o Sindri da região `eu-west` detecta a expiração, adquire
   o lock atomicamente e assume o controle da frota.

#### O Problema do Ovo e da Galinha (Fase 0: Genesis)

1. **Genesis Stamp:** O primeiro cluster de gestão (`mgmt-genesis`) é criado
   **manualmente** via CLI (Terraform local) por engenheiros fundadores, sem
   depender previamente do Sindri.
2. **Genesis Bootstrap (`bifrost-genesis`):** Um chart de bootstrap
   (`bifrost-genesis`) é aplicado nesse cluster Kubernetes "vazio" para instalar
   o **YugabyteDB Global** e o **MinIO Global**, formando o primeiro Stamp‑MGMT
   mínimo (Control Plane Global + storage de estado).
3. **Sindri Start:** O Sindri é implantado nesse Stamp‑MGMT genesis e
   configurado para usar o `sindri-state-store` (Yugabyte/MinIO) recém-criado
   como backend único de estado.
4. **Self-Expansion via Crossplane/CAPI:** A partir daí, o próprio Sindri assume
   o controle para criar novos Stamps (incluindo novos Stamps de gestão, se
   necessário) via Crossplane/CAPI, tornando-se responsável pelo crescimento da
   frota.
5. **Bootstrap Paradox:** O Sindri V1 (no Stamp‑MGMT genesis) cria o Sindri V2
   (em um novo Stamp‑MGMT gerido pelo próprio Sindri). O estado é migrado e o
   ambiente genesis pode ser desligado quando não for mais necessário.

```mermaid
graph TD

    style Genesis fill:#ffe0b2,stroke:#f57c00,color:black
    style V2 fill:#c8e6c9,stroke:#388e3c,color:black

    subgraph Genesis ["🐣 Manual Bootstrap"]
        Engineer(("👷 Humans")) -->|Terraform Local| Mgmt1["Stamp MGMT-00 (Ephemeral)"]
        Mgmt1 -.->|Installs| YB1[("YB Global (Seed)")]
        Mgmt1 -.->|Installs| Sindri1["🔥 Sindri V1"]
    end

    subgraph V2 ["🏗️ Self-Hosted Control Plane"]
        Sindri1 -- "1. Provisions" --> Mgmt2["Stamp MGMT-01 (Production)"]
        Mgmt2 -.->|Joins Ring| YB2[("YB Global (Production)")]
        Mgmt2 -.->|Runs| Sindri2["🔥 Sindri V2"]
    end

    YB1 <-->|Replication| YB2
    Sindri1 -.->|"2. Transfers Lease"| Sindri2
    Engineer -- "3. Destroys" --> Genesis
```

#### Diagrama de Stamp Global

```mermaid
graph TD
    subgraph Global_Control_Plane ["🌍 Global Control Plane"]
        direction TB

        subgraph Region_US ["Region: US-East (Leader)"]
            style Region_US fill:#e8f5e9,stroke:#4caf50
            Sindri_US["🔥 sindri-controller A"]
            YB_Node_1[("🐘 YB Node 1<br/>(Tablet Leader)")]
        end

        subgraph Region_BR ["Region: SA-East (Follower)"]
            style Region_BR fill:#fff3e0,stroke:#ff9800
            Sindri_BR["🔥 sindri-controller B"]
            YB_Node_2[("🐘 YB Node 2<br/>(Follower)")]
        end

        subgraph Region_EU ["Region: EU-West (Follower)"]
            style Region_EU fill:#e1f5fe,stroke:#039be5
            Sindri_EU["🔥 sindri-controller C"]
            YB_Node_3[("🐘 YB Node 3<br/>(Follower)")]
        end

        %% Consenso Raft
        YB_Node_1 <-->|"Raft Consensus<br/>Sync Replication"| YB_Node_2
        YB_Node_1 <-->|"Raft Consensus<br/>Sync Replication"| YB_Node_3
        YB_Node_2 <--> YB_Node_3

        %% Aplicação conecta localmente ou no líder
        Sindri_US -- "Local Write Fast" --> YB_Node_1
        Sindri_BR -.->|"Remote Write"| YB_Node_1
        Sindri_EU -.->|"Remote Write"| YB_Node_1

        %% Leitura de Lease
        Sindri_BR -- "Follower Read" --> YB_Node_2
    end

    Note["RPO = 0<br/>Se US cair, BR ou EU assumem a liderança<br/>automaticamente via eleição Raft."]
```

---

## 6. Governança e Operação

O Sindri atua como o "Guardrail Financeiro" da nuvem.

### 6.1 Políticas de Limite (Budget Cap)

Antes de criar um novo cluster, o Sindri verifica:

- **Global Max Stamps:** Existe um limite físico de clusters? (Ex: Max 10 por
  região).
- **Budget API:** (Futuro) Consultar API de Billing do Cloud Provider para ver
  se há orçamento disponível.

#### Fluxo de Decisão de Budget

```mermaid
flowchart TD
    Start["Trigger: Capacity > 80%"] --> CheckMax{"Check Max Stamps<br/>(Count < 10?)"}

    CheckMax -- "Sim" --> CheckBudget{"Check Budget API<br/>(Cost < Budget?)"}
    CheckMax -- "Não" --> Block["❌ Provisioning Blocked<br/>(Max Capacity Reached)"]

    CheckBudget -- "Sim" --> Approve["✅ Provisioning Approved"]
    CheckBudget -- "Não" --> Block

    Approve --> Create["Call Cloud API"]
    Block --> Alert["Send Alert to FinOps"]

    style Approve fill:#c8e6c9,stroke:#2e7d32
    style Block fill:#ffcdd2,stroke:#c62828
```

### 6.2 Recuperação de Desastres: Evacuação de Região

Em casos extremos (ex: Região AWS inteira fora do ar), o Sindri possui um
mecanismo de "Emergency Evacuation".

> **Alerta:** Esta operação é destrutiva para a disponibilidade daquela região e
> requer **Two-Person Rule** (aprovação dupla via API) ou permissão de Admin.

#### Fluxo de Evacuação

1. **Trigger:** `sindri evacuate --region us-east-1`.
2. **Mark Unhealthy:** O Sindri classifica **todos** os Stamps da região alvo
   como `Unhealthy`/`Isolating`.
3. **Traffic Shift:** O Sindri notifica o Heimdall Global para remover as rotas
   para aquela região instantaneamente.
4. **Draining (Opcional):** Se a região ainda estiver acessível (apenas
   degradada), tenta-se drenar o tráfego restante. Se inacessível, a remoção do
   DNS (passo 3) é a única ação possível imediata.
5. **Failback:** Quando a região retorna, o comando `sindri restore --region
us-east-1` reinicia o Health Check progressivo dos Stamps.

### 6.3 Cost Management & FinOps

O Sindri aplica controles estritos para evitar "Bill Shock":

1. **Budget Guard:** Antes de provisionar qualquer Stamp, o Sindri consulta a
   API de Billing (ex: AWS Budgets) e bloqueia a criação se a projeção de custo
   exceder 90% do budget mensal.
2. **Tagging Strategy:** Todo recurso criado (VPC, VM, LB) recebe tags
   obrigatórias para alocação de custos:
   - `bifrost:cost-center`: CC-1234
   - `bifrost:environment`: Production
   - `bifrost:stamp-id`: stamp-br-east-01
   - `bifrost:owner`: platform-team

---

### 6.4 Padronização de T-Shirt Sizing

O Sindri não cria clusters aleatórios. Ele usa templates pré-definidos:

| Tamanho     | Nós K8s                 | Banco de Dados        | Capacidade Alvo |
| ----------- | ----------------------- | --------------------- | --------------- |
| **Stamp S** | 3 Workers (m5.xlarge)   | 3 Nós YB (i3.xlarge)  | ~10 Cells       |
| **Stamp M** | 10 Workers (m5.2xlarge) | 5 Nós YB (i3.2xlarge) | ~30 Cells       |
| **Stamp L** | 50 Workers (m5.4xlarge) | 9 Nós YB (i3.4xlarge) | ~100 Cells      |

### 6.4 Multi-Cloud Strategy

> [!NOTE]
> O Sindri suporta provisionamento em múltiplos provedores de cloud usando
> abstrações do Crossplane.

#### 6.4.1 Providers Suportados

| Provider    | Status        | Kubernetes         | Banco de Dados | Notas                    |
| :---------- | :------------ | :----------------- | :------------- | :----------------------- |
| **AWS**     | ✅ Production | EKS 1.29+          | YugabyteDB/RDS | Provider primário        |
| **GCP**     | ⚠️ Beta       | GKE 1.29+          | YugabyteDB     | Sem RDS fallback         |
| **Azure**   | ⚠️ Alpha      | AKS 1.29+          | YugabyteDB     | Testing in progress      |
| **On-Prem** | 🔄 Roadmap    | Kubernetes vanilla | YugabyteDB     | Para clientes enterprise |

#### 6.4.2 Abstração de Recursos

```yaml
# Exemplo: StampSpec agnóstica de cloud
apiVersion: sindri.bifrost.io/v1
kind: Stamp
metadata:
  name: stamp-br-east-01
spec:
  size: M
  cloud:
    provider: aws # aws | gcp | azure
    region: sa-east-1
  kubernetes:
    version: "1.29"
    nodeGroups:
      - name: workers
        instanceType: auto # Resolvido para m5.2xlarge (AWS) ou n2-standard-8 (GCP)
        scaling:
          min: 10
          max: 50
  database:
    type: yugabytedb
    nodes: 5
```

#### 6.4.3 Mapeamento de Instance Types

| T-Shirt Size | AWS        | GCP            | Azure            |
| :----------- | :--------- | :------------- | :--------------- |
| **Small**    | m5.xlarge  | n2-standard-4  | Standard_D4s_v3  |
| **Medium**   | m5.2xlarge | n2-standard-8  | Standard_D8s_v3  |
| **Large**    | m5.4xlarge | n2-standard-16 | Standard_D16s_v3 |
| **DB Node**  | i3.xlarge  | n2-highmem-4   | Standard_E4s_v3  |

### 6.5 Rollback Procedures

> [!CAUTION] > **Operação Destrutiva:** Rollback envolve destruição de recursos.
> Sempre execute com aprovação dupla.

#### 6.5.1 Rollback de Stamp Provisioning

Se o provisionamento de um novo Stamp falhar:

```bash
# 1. Identificar Stamp com falha
kubectl get stamps -o wide | grep -E "Failed|Error"

# 2. Iniciar rollback
sindri rollback stamp stamp-br-east-01 --reason "Provisioning failed"

# 3. Rollback executa em order reversa:
#    - Remove DNS entries (Heimdall)
#    - Destroy Kubernetes cluster
#    - Destroy VPC/Network
#    - Cleanup state store
```

#### 6.5.2 Rollback de Stamp Rotation

Se a rotação Blue/Green falhar durante draining:

```bash
# 1. Verificar status da rotação
sindri rotation status stamp-br-east-01

# 2. Abortar rotação e reverter tráfego
sindri rotation abort stamp-br-east-01 --restore-traffic

# 3. Se necessário, forçar failback para Stamp original
sindri failback stamp-br-east-01 --force
```

#### 6.5.3 Estados de Erro e Recuperação

| Estado           | Descrição                    | Ação de Rollback                       |
| :--------------- | :--------------------------- | :------------------------------------- |
| `ProvisionError` | Falha na criação de recursos | `sindri rollback stamp <name>`         |
| `RotationError`  | Falha durante rotação        | `sindri rotation abort <name>`         |
| `DrainTimeout`   | Células não drenam em tempo  | `sindri drain force <stamp> --timeout` |
| `HealthFailure`  | Health checks falhando       | `sindri stamp repair <name>`           |

---

## 7. Observabilidade e Telemetria

O Sindri monitora a saúde da "Forja" globalmente, garantindo que a capacidade
física acompanhe a demanda.

### 7.1 Métricas de Provisionamento

O `sindri-controller` expõe métricas Prometheus que são raspadas localmente e
depois agregadas pelo `thanos-querier` global.

| Métrica                             | Tipo      | Descrição                                            | Labels                   |
| :---------------------------------- | :-------- | :--------------------------------------------------- | :----------------------- |
| `sindri_stamp_provisioning_seconds` | Histogram | Tempo total para criar um Stamp (Cloud + Bootstrap). | `provider`, `region`     |
| `sindri_cloud_api_errors_total`     | Counter   | Falhas na comunicação com AWS/Azure/GCP.             | `provider`, `error_code` |

### 7.2 Métricas de Capacidade

| Métrica                              | Tipo  | Descrição                                          | Labels     |
| :----------------------------------- | :---- | :------------------------------------------------- | :--------- |
| `sindri_global_capacity_usage_ratio` | Gauge | % de ocupação global (Total Cells / Max Capacity). | `region`   |
| `sindri_stamp_health_status`         | Gauge | Status de saúde do Stamp (0=Down, 1=Up).           | `stamp_id` |

### 7.3 Logs Estruturados

```json
{
  "level": "info",
  "ts": "2023-10-27T10:00:00Z",
  "component": "sindri-provisioner",
  "event": "stamp_created",
  "stamp_id": "stamp-br-04",
  "provider": "aws",
  "region": "sa-east-1",
  "duration_ms": 850000
}
```

### 7.4 Bibliotecas e SDKs Internos

| Nome da Lib        | Linguagem | Propósito                                                             | Origem |
| :----------------- | :-------- | :-------------------------------------------------------------------- | :----- |
| `sindri-go-client` | Go        | Client para interagir com a API do Sindri e manipular CRDs de Policy. |        |

---

## 8. Especificações de Interfaces (Contratos)

O Sindri é configurado via manifestos no Control Plane Global.

### 8.0 Protocolos de Integração

| Integração           | Protocolo                   | Autenticação                     | Detalhes                                                                                                                       |
| :------------------- | :-------------------------- | :------------------------------- | :----------------------------------------------------------------------------------------------------------------------------- |
| **Cloud Provider**   | **REST / gRPC (SDK)**       | **IAM Role / Workload Identity** | O Sindri assume uma Role IAM com permissões de `AdministratorAccess` (ou escopo reduzido) na conta alvo para criar VPCs e EKS. |
| **Metrics Provider** | **Thanos Store API (gRPC)** | **mTLS**                         | O Sindri consulta o Thanos Global via gRPC para agregar métricas. A query é feita via PromQL (`sum(brokkr_capacity_usage)`).   |
| **YugabyteDB**       | **YSQL (YugabyteDB SQL)**   | **mTLS + User/Pass**             | Conexão direta com o banco global para Leader Election e persistência de estado.                                               |
| **Leader Election**  | **YSQL Lock**               | **mTLS**                         | `SELECT pg_advisory_lock(id)` ou tabela de Lease com TTL de 30s. Renovação a cada 10s.                                         |

### 8.1 InfrastructurePolicy

Define as regras de engajamento para uma região.

```yaml
apiVersion: sindri.io/v1alpha1
kind: InfrastructurePolicy
metadata:
  name: policy-brazil-south
spec:
  region: aws-sa-east-1
  stampTemplate: "stamp-size-m" # Template padrão
  scaling:
    minStamps: 2 # Sempre ter 2 clusters ativos (HA: RTO zero se um cair). Justificativa: Evita cold start em failover.
    maxStamps: 10 # Teto de custo
    scaleUpThreshold: 80 # % de ocupação agregada. Justificativa: O provisionamento leva ~15min (AWS EKS), então precisamos de 20% de buffer para absorver picos durante esse tempo.
  maintenance:
    window: "Sun:02:00-06:00"
    strategy: "BlueGreen"
```

### 8.2 StampStatus (Read-Only)

Reflete o estado atual da frota.

```yaml
status:
  totalStamps: 3
  totalCapacity: 150 Cells
  usedCapacity: 112 Cells (74%)
    stamp-br-03: Provisioning (v1.30)
```

### 8.3 Management API (Protobuf)

Interface utilizada pela CLI e Portal de SRE para governança.

```protobuf
syntax = "proto3";
package bifrost.sindri.management.v1;

service ManagementService {
  // Força o início do processo de rotação (Blue/Green) para um Stamp
  rpc ForceRotation(ForceRotationRequest) returns (ForceRotationResponse);

  // Aplica ou atualiza uma política de infraestrutura
  rpc ApplyPolicy(ApplyPolicyRequest) returns (ApplyPolicyResponse);
}

message ForceRotationRequest {
  string stamp_id = 1;
  string reason = 2;
  bool immediate = 3; // True = Skip Draining (Emergency Only)
}
```

---

## 9. Dependências Explícitas

| Componente | Dependência            | Criticidade | Impacto da Falha                      | Mitigação                                                | Origem |
| :--------- | :--------------------- | :---------- | :------------------------------------ | :------------------------------------------------------- | :----- |
| **Sindri** | **Cloud Provider API** | **Crítica** | Incapacidade de criar novos Stamps.   | **Backoff Exponencial:** Retry com Jitter.               | -      |
| **Sindri** | **Metrics Provider**   | **Alta**    | Falha no Auto-Scaling (Cegueira).     | **Fail-Static:** Congela Escala (Transações continuam).  |        |
| **Sindri** | **Brokkr Helm Chart**  | **Média**   | Falha no Bootstrap de novos clusters. | **Cache Local:** Usa versão anterior se Registry falhar. | -      |

---

## 10. Registros de Decisão Arquitetural (ADRs)

Abaixo estão as decisões formais que fundamentam a arquitetura do Sindri.

| ID             | Nome                     | Descrição                                                                                            | Justificativa                                                                                                              |
| :------------- | :----------------------- | :--------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------- |
| ADR-SINDRI-001 | **Stamp Isolation**      | A unidade de escala é o Stamp (Completamente isolado com sua própria VPC e Banco), não o Cluster.    | Isola o "Blast Radius". Se um Stamp cair, apenas ~2% da capacidade global é afetada.                                       |
| ADR-SINDRI-002 | **Crossplane Core**      | Uso do Crossplane como "Universal Cloud API" para abstrair AWS/Azure/GCP.                            | Permite tratar infraestrutura como dados Kubernetes (YAML) e unifica a reconciliação.                                      |
| ADR-SINDRI-003 | **Immutable Stamps**     | Clusters nunca são atualizados in-place. Eles são substituídos por versões novas (Blue/Green).       | Atualizações in-place de Kubernetes são arriscadas e difíceis de reverter. Stamps imutáveis garantem fallback seguro.      |
| ADR-SINDRI-004 | **Global Control Plane** | O Sindri roda em um cluster de gestão dedicado, fora da linha de tiro das transações.                | Separação de responsabilidades. O plano de dados (vendas) continua funcionando mesmo se o plano de controle (Sindri) cair. |
| ADR-SINDRI-005 | **The Forge Protocol**   | Definição formal de uma máquina de estados para criação de ambiente (VPC -> K8s -> Dados -> Brokkr). | Orquestração determinística substitui scripts manuais frágeis.                                                             |
| ADR-SINDRI-006 | **Thanos Aggregation**   | Métricas de capacidade são agregadas globalmente via Thanos Federation.                              | O Sindri precisa de uma visão global ("God View") para decidir onde criar o próximo Stamp.                                 |
| ADR-SINDRI-007 | **YugabyteDB Global**    | Uso de banco de dados NewSQL distribuído geograficamente para armazenar o estado global da forja.    | Garante que a visão da infraestrutura seja consistente mesmo se uma região inteira desaparecer (RPO Zero).                 |
| ADR-SINDRI-008 | **Two-Person Rule**      | Operações destrutivas (Evacuation, Destroy) exigem aprovação de dois admins ou Tokens MFA distintos. | Previne erros humanos catastróficos ou atores mal-intencionados deletando a produção.                                      |
| ADR-SINDRI-009 | **Java API / Go Ops**    | A API de gestão é Java (padrão enterprise) mas o Controller é Go (padrão Kubernetes).                | Aproveita o melhor dos dois mundos: robustez de integração do Java e ecossistema cloud-native do Go.                       |

---

## Anexo A: Persistência e Schema

O schema oficial do Sindri (`sindri.*`) é mantido centralizadamente na
documentação do [Yggdrasil
Store](../../Yggdrasil/docs/yggdrasil-store.md#schema-sindri-infrastructure).

Consulte lá a definição das tabelas:

- `sindri.terraform_locks`: Lock state do Terraform/Crossplane.
- `sindri.sindri_leader_lease`: Tabela de eleição de líder global.
