---
id: sindri-controller
title: Sindri Controller (The Architect)
type: Component-Architecture
version: 2.3.0
compatibility: ["crossplane-v1.15", "cluster-api-v1.7", "thanos-v0.35"]
tech_stack: ["Go 1.21+", "Controller Runtime", "Crossplane", "CAPI"]
domain: Infrastructure-Core
owners: ["Platform Engineering Team"]
status: Draft
---

**Tipo:** Componente (Core Service / Global Operator)
**Responsabilidade:** O "Cérebro" da infraestrutura global. Monitora a ocupação regional e orquestra a criação de novos Stamps físicos (Clusters + Rede + Dados) antes que a capacidade se esgote.

---

## 1. Visão Geral

O **Sindri Controller** é o loop de controle soberano que garante a elasticidade infinita do Bifrost. Enquanto o Brokkr cuida do _micro_ (Cells dentro de um Cluster), o Sindri Controller cuida do _macro_ (a existência dos Clusters).

> **Filosofia:** "A Forja nunca para."
> Ele transforma métricas de ocupação em infraestrutura física real, garantindo que o negócio nunca pare por falta de servidores.

### 1.1 Responsabilidades

1. **Capacity Watchdog (Monitoramento):**

   - Consome métricas agregadas do Thanos Global para calcular a saturação de cada região (ex: `sum(brokkr_capacity_usage) by (region)`).
   - Detecta tendências de crescimento para disparar provisionamento proativo.

2. **The Forge (Provisioning Pipeline):**

   - Orquestra o pipeline complexo de criação de infraestrutura: Cloud Resources (VPC) -> K8s Cluster -> Data Layer (Yugabyte) -> Bootstrap.
   - Gerencia dependências e ordem de execução via reconciliação contínua.

3. **Stamp Rotation (Manutenção):**

   - Executa a estratégia Blue/Green para atualizações de Clusters. Cria o novo (Green), drena o antigo (Blue) e destrói após esvaziamento.

4. **Leader Election (Coordenação):**
   - Utiliza o `sindri-lease-table` no YugabyteDB Global para garantir que apenas uma instância do controller tome decisões de provisionamento por região, evitando _Split-Brain_.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Sindri Controller

    Container_Boundary(sindri_boundary, "Sindri Global Control Plane") {
        Container(controller, "Sindri Controller", "Go", "Loop de Controle Principal")
        Container(metrics_client, "Metrics Client", "Go", "Consulta Thanos Store")
        Container(provisioner, "Provisioner Engine", "Go", "Aplica Manifestos Crossplane/CAPI")
        Container(lease_mgr, "Lease Manager", "Go", "Gerencia Leader Election")
    }

    System_Ext(thanos, "Thanos Global", "Metrics Aggregator")
    System_Ext(crossplane, "Crossplane", "Cloud Resource Manager")
    System_Ext(capi, "Cluster API", "K8s Cluster Manager")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Persistence Agent")
    System_Ext(yb_global, "YugabyteDB (Global)", "State & Lease Store")

    Rel(controller, metrics_client, "1. Check Capacity")
    Rel(metrics_client, thanos, "Query PromQL", "gRPC")

    Rel(controller, lease_mgr, "2. Acquire Lock")
    Rel(lease_mgr, sidecar, "Renew Lease", "gRPC")
    Rel(sidecar, yb_global, "Persist", "SQL")

    Rel(controller, provisioner, "3. Trigger Scale-Up")
    Rel(provisioner, crossplane, "Apply XRDs (VPC/Net)", "K8s API")
    Rel(provisioner, capi, "Apply Clusters", "K8s API")
```

### 2.1 State Machine (Ciclo de Vida)

Todo Stamp transita por uma máquina de estados finitos rigorosa:

| Estado            | Descrição                                                           | Próximo Passo               |
| :---------------- | :------------------------------------------------------------------ | :--------------------------- |
| **Pending**       | CRD criado, mas nenhuma ação tomada (aguardando Budget/Lock).       | `Provisioning`              |
| **Provisioning**  | Recursos Cloud (VPC, EKS) sendo criados via Crossplane/CAPI.        | `Bootstrapping` ou `Failed` |
| **Bootstrapping** | Infra pronta. Instalando componentes base (Brokkr, Yugabyte).       | `Ready`                     |
| **Ready**         | Stamp ativo e aceitando células.                                    | `Draining`                  |
| **Draining**      | Em processo de esvaziamento. Aguarda `CellCount=0` e `GracePeriod`. | `Terminating`               |
| **Terminating**   | Destruição física em andamento.                                     | _(Deleted)_                 |
| **Failed**        | Erro irrecuperável que requer intervenção manual.                   | `Pending` (Retry)           |

---

## 3. Fluxos Detalhados

### 3.1 The Forge (Pipeline de Provisionamento)

Este é o processo _core_ do Sindri. Ele não apenas "chama a API da AWS", mas orquestra um nascimento completo de um ambiente.

```mermaid
sequenceDiagram
    autonumber
    participant Metrics as 📊 Thanos
    participant Sindri as 🔥 Sindri Controller
    participant Crossplane as ☁️ Crossplane
    participant CAPI as ☸️ Cluster API
    participant NewStamp as 📦 Novo Stamp
    participant Brokkr as 🔨 Brokkr

    loop Watch Loop
        Sindri->>Metrics: Query(Region="BR")
        Metrics-->>Sindri: Usage=85% (Threshold > 80%)
    end

    Note over Sindri: 🚨 Trigger: Start Forge Process

    rect rgb(240, 248, 255)
        Note over Sindri, Crossplane: Fase 1: Fundação (Base Infra)
        Sindri->>Crossplane: Apply(NetworkXRD)
        Crossplane-->>Sindri: VPC/Subnets Ready
    end

    rect rgb(255, 250, 230)
        Note over Sindri, CAPI: Fase 2: Computação (K8s)
        Sindri->>CAPI: Apply(Cluster + MachineDeployments)
        CAPI-->>Sindri: Kubeconfig Ready
    end

    rect rgb(230, 255, 230)
        Note over Sindri, NewStamp: Fase 3: Dados & Bootstrap
        Sindri->>NewStamp: Deploy(Yugabyte Operator)
        Sindri->>NewStamp: Deploy(Brokkr + Ingress)
    end

    NewStamp->>Brokkr: Start
    Brokkr->>Sindri: Heartbeat (Ready & Empty)

    Sindri->>Metrics: Publish(NewCapacity)
```

> **Failure Path:** Se qualquer passo falhar (ex: Cota AWS excedida), o Sindri marca o Stamp com `State=Failed` e incrementa `sindri_provision_errors`. O Backoff Exponencial tentará novamente, mas após 5 falhas, um alerta `Sev1` é disparado para intervenção humana.

### 3.2 Leader Election (Multi-Region HA)

Como o Sindri roda em múltiplas regiões de gestão (Active-Active), ele precisa garantir unicidade nas decisões.

1. **TryAcquire:** A cada 10s, tenta fazer um `UPDATE sindri_lease SET holder='me', expires=NOW()+30s WHERE region='BR' AND (holder='me' OR expires < NOW())`.
2. **Success:** Se conseguir atualizar, prossegue com a lógica de reconciliação para aquela região.
3. **Fail:** Se falhar, entra em modo _Standby_ e apenas observa métricas (sem agir).

### 3.3 Stamp Rotation (Blue/Green)

O Sindri nunca "conserta" um cluster quebrado ou antigo. Ele substitui.

- **Trigger:** Versão do Stamp < Versão Alvo (definida na `InfrastructurePolicy`).
- **Ação:** Cria novo Stamp (Green).
- **Kill:** Delete o recurso do CAPI/Crossplane do Blue.

### 3.4 Decommissioning Flow (The End)

O encerramento de um Stamp (por rotação ou redução de capacidade) é delicado para não derrubar transações ativas.

```mermaid
sequenceDiagram
    autonumber
    participant Controller as Sindri Controller
    participant Brokkr as Brokkr (Target)
    participant Cloud as AWS/Azure

    Note over Controller: Trigger: Stamp marcado para Deletion

    Controller->>Brokkr: SetState(DRAINING)
    Note right of Brokkr: Para de aceitar novas Cells.

    loop Drain Check
        Controller->>Brokkr: GetStatus()
        Brokkr-->>Controller: CellCount = 5
        Note over Controller: Aguarda...
    end

    Brokkr-->>Controller: CellCount = 0 (Empty)

    Controller->>Cloud: DestroyCluster()
    Cloud-->>Controller: Resources Deleted

    Controller->>Controller: Remove Lease / Metadata
```

### 3.5 Reconcile Loop Logic

O `Reconcile()` é o coração do controller.

1. **Fetch:** Busca o CRD `Stamp`.
2. **Check Deletion:** Se `metadata.deletionTimestamp` não é nulo -> Executa **3.4**.
3. **Check Phase:**
   - `Empty`: Define `Phase=Provisioning`.
   - `Provisioning`: Checa status do CAPI/Crossplane. Se OK -> `Phase=Bootstrapping`.
   - `Bootstrapping`: Checa `BrokkrReady`. Se OK -> `Phase=Ready`.
   - `Ready`: Checa métricas e drifts.
4. **Update Status:** Grava estado atual no k8s API.

---

## 4. Interfaces e CRDs

O Sindri Controller interage primariamente através de manifestos Kubernetes (CRDs).

### 4.1 Entradas (O que ele lê)

- **`InfrastructurePolicy`**: Define regras de scaling (min/max stamps) e versões alvo.
- **`Stamp` (Status)**: Leitura do status atual dos recursos geridos.

### 4.2 Saídas (O que ele cria)

- **`CompositeResource` (Crossplane)**: Recursos de infraestrutura cloud.
- **`Cluster` (CAPI)**: Definição do Cluster K8s.
- **`HelmRelease`**: Para bootstrap do Brokkr dentro do novo cluster.

---

## 5. Observabilidade

| Métrica                             | Tipo      | Descrição                                     |
| :---------------------------------- | :-------- | :-------------------------------------------- |
| `sindri_reconcile_errors_total`     | Counter   | Total de erros no loop de reconciliação.      |
| `sindri_stamp_provisioning_seconds` | Histogram | Tempo total do "Forge" (do trigger ao Ready). |
| `sindri_leader_election_status`     | Gauge     | 1 se é Líder, 0 se é Follower.                |

---

## 6. Dependências

| Componente             | Criticidade    | Impacto                                                         |
| :--------------------- | :------------- | :-------------------------------------------------------------- |
| **YugabyteDB Global**  | **BLOQUEANTE** | Sem DB, sem Leader Election. Sindri para para evitar conflitos. |
| **Thanos**             | Alto           | Sem métricas, sem Auto-Scaling. Congela no tamanho atual.       |
| **Cloud Provider API** | Alto           | Falhas na AWS/Azure impedem criação de novos Stamps.            |
