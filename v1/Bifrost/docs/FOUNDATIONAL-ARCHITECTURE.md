---
id: bifrost-foundation
title: Arquitetura Fundacional do Bifrost
type: Solution-Architecture
version: 3.0.0
compatibility: ["bifrost-v3.0", "sindri-v3.0", "svalinn-v3.0", "yggdrasil-v3.0"]
tech_stack:
  [
    "Terraform 1.9.4",
    "Crossplane 1.15.2",
    "Cluster API (CAPI) 1.7.2",
    "Kubernetes 1.29+",
    "ArgoCD 2.10+",
    "HashiCorp Vault 1.15.4",
    "Keycloak 23+",
    "SPIFFE/SPIRE 1.8.7",
    "OPA/Gatekeeper 3.15+",
    "Prometheus 2.50+",
    "Thanos 0.35+",
    "Loki 2.9+",
    "Tempo 2.3+",
    "OpenTelemetry Collector 0.90+",
    "Grafana 10+",
    "YugabyteDB 2.20.2",
    "RabbitMQ 3.13.6",
    "DragonflyDB 1.21.1",
    "MinIO (S3-compatible)",
    "Cilium 1.15+ / Calico 3.27+",
    "cert-manager 1.12.6",
    "Harbor 2.10+",
  ]
domain: Platform-Foundation
owners: ["Platform Engineering Team"]
status: Final
---

# Arquitetura Fundacional (Level 0)

**Tipo:** Solution Architecture
**Versão:** 3.0.0
**Status:** Final

Este documento descreve os **elementos fundacionais** que devem existir antes de
qualquer componente de negócio (Huginn, Forseti, Mimir, etc.) ser deployado. Sem
esta fundação, a plataforma não tem onde rodar, como ser observada, como se
comunicar, como persistir dados ou como ser segura.

A Fundação é o **Level 0** do Bifrost — tudo que é prerequisito para que os 11
módulos de domínio operem.

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                                                    |
| :----- | :--------- | :-------------------- | :----------------------------------------------------------------------------------------------------------- |
| 3.0.0  | 2026-02-18 | Technical Writer (AI) | Reescrita completa. Separação Terraform/Crossplane/ArgoCD. Data layer, networking, multi-cloud, SPIFFE, OPA. |
| 1.0.0  | 2025-11-20 | Bifrost Architect     | Versão inicial (Draft) com esboço de 4 camadas fundacionais.                                                 |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                      | Definição                                                                                                                  |
| :------------------------- | :------------------------------------------------------------------------------------------------------------------------- |
| **Level 0 (Foundation)**   | Conjunto de infraestrutura e serviços base que devem existir antes de qualquer módulo de negócio. Este documento.          |
| **Level 1 (Core)**         | Serviços de plataforma (Svalinn PKI, Yggdrasil Data, Vanir Master Data) que dependem do Level 0.                           |
| **Level 2 (Domain)**       | Serviços de negócio (Huginn, Forseti, Mimir) que dependem do Level 1.                                                      |
| **Stamp-MGMT**             | Cluster de gerenciamento central (Control Plane) onde rodam Sindri, Heimdall Publisher, Vanir, e a observabilidade global. |
| **Infrastructure Stamp**   | Unidade física padronizada: 1 Cluster K8s + 1 Cluster YugabyteDB + VPC isolada. Gerenciada pelo Sindri.                    |
| **Cell**                   | Unidade lógica de negócio dentro de um Stamp. Gerenciada pelo Brokkr.                                                      |
| **Crossplane Composition** | Abstração multi-cloud via XRDs que permite definir um "XStamp" CRD resolvido para AWS, GCP ou Azure pelo Crossplane.       |
| **CAPI**                   | _Cluster API_. Padrão declarativo para criar/escalar/atualizar clusters K8s de forma consistente.                          |
| **SPIFFE ID**              | URI de identidade de workload (ex: `spiffe://bifrost.io/stamp/br-01/cell/01`), embarcado em certificados X.509.            |
| **GitOps**                 | Modelo operacional onde o estado desejado do cluster é definido em Git e reconciliado automaticamente por ArgoCD/Flux.     |
| **Golden Signals**         | As 4 métricas essenciais: Latência, Tráfego, Erros e Saturação (RED/USE).                                                  |

---

## 1. Visão Geral das Camadas

A fundação é organizada em **7 camadas** que se empilham em ordem de dependência:

```mermaid
graph TD
    subgraph Level0 ["Level 0: Foundation"]
        style Level0 fill:#fff8e1,stroke:#f57f17,color:#000000

        L1["1. IaC Layer<br/>(Terraform + Crossplane + CAPI)"]
        L2["2. Network & CNI Layer<br/>(Cilium/Calico, mTLS, Network Policies)"]
        L3["3. Data Layer<br/>(YugabyteDB, RabbitMQ, Dragonfly, MinIO)"]
        L4["4. Security Layer<br/>(Vault, Keycloak, SPIFFE/SPIRE, OPA)"]
        L5["5. Observability Layer<br/>(Prometheus, Thanos, Loki, Tempo, OTEL)"]
        L6["6. Delivery Layer<br/>(ArgoCD, Harbor, Helm Registry)"]
        L7["7. DNS & Ingress Layer<br/>(External-DNS, cert-manager, Ingress Controller)"]
    end

    subgraph Level1 ["Level 1: Core Platform"]
        style Level1 fill:#fff8e1,stroke:#f57f17,color:#000000
        Svalinn["Svalinn (PKI/PoA)"]
        Yggdrasil["Yggdrasil (Data Platform)"]
        Vanir["Vanir (Master Data)"]
    end

    subgraph Level2 ["Level 2: Domain Services"]
        style Level2 fill:#fff8e1,stroke:#f57f17,color:#000000
        Huginn["Huginn (Transactions)"]
        Forseti["Forseti (Settlement)"]
        Mimir["Mimir (Protocols)"]
        More["..."]
    end

    L1 --> L2 --> L3
    L1 --> L4
    L3 --> L4
    L4 --> L5
    L5 --> L6
    L6 --> L7

    L7 --> Level1
    Level1 --> Level2
```

---

## 2. IaC Layer — Terraform, Crossplane e CAPI

### 2.1 Princípio: Separação de Responsabilidades

O Bifrost utiliza **três ferramentas de IaC** com responsabilidades distintas.
A divisão é baseada no ciclo de vida e na natureza do recurso:

```mermaid
graph LR
    subgraph Terraform ["Terraform Domain"]
        style Terraform fill:#fff8e1,stroke:#f57f17,color:#000000
        TF1["VPC / VNet / Subnets"]
        TF2["NAT Gateway / Security Groups"]
        TF3["EKS / GKE / AKS (Cluster base)"]
        TF4["IAM Roles / KMS Keys"]
        TF5["DNS Zones (raiz)"]
        TF6["State Backend (S3+DynamoDB)"]
    end

    subgraph Crossplane ["Crossplane Domain"]
        style Crossplane fill:#fff8e1,stroke:#f57f17,color:#000000
        CP1["XStamp (Composições)"]
        CP2["Buckets dinâmicos por Stamp"]
        CP3["DNS Records por Cell"]
        CP4["IAM per-workload"]
        CP5["Storage dinâmico"]
    end

    subgraph ArgoCD ["Helm / ArgoCD Domain"]
        style ArgoCD fill:#fff8e1,stroke:#f57f17,color:#000000
        AG1["YugabyteDB Operator"]
        AG2["RabbitMQ"]
        AG3["Ingress Controller"]
        AG4["Prometheus Stack"]
        AG5["Apps Bifrost (Brokkr, Huginn...)"]
    end
```

### 2.2 Terraform — Infraestrutura Bruta e Bootstrap

Terraform é a ferramenta primária para **recursos de cloud provider** que:
mudam raramente, exigem `terraform plan` para review humano, e/ou precisam
existir antes do Kubernetes.

**Responsabilidades:**

- Rede: VPC/VNet, Subnets, NAT Gateways, Security Groups, NACLs.
- Compute: Clusters K8s gerenciados (EKS/GKE/AKS) com node groups.
- Storage: Buckets de state do Terraform (S3+DynamoDB, GCS, Azure Storage).
- DNS: Hosted Zones raiz (Route 53, Cloud DNS, Azure DNS).
- IAM/KMS: Roles, Service Accounts, KMS keys para criptografia.
- Load Balancers: ALB/NLB/GCLB quando fora do controle do Ingress Controller.

**Por que Terraform aqui (e não Crossplane):**

1. `terraform plan` permite review humano antes de apply — obrigatório para
   recursos compliance-sensitive (IAM, KMS).
2. State locking (DynamoDB/GCS) previne race conditions.
3. Bootstrap problem: Crossplane roda dentro de K8s; quem cria o primeiro
   cluster é o Terraform.
4. Módulos maduros (terraform-aws-eks, etc.) com anos de battle-testing.

**Estrutura de diretórios:**

```text
infra/terraform/
  global-backend/       ← State backend (S3/DynamoDB, GCS, Azure Storage)
  control-plane/
    aws/                ← Stamp-MGMT em AWS
    gcp/                ← Stamp-MGMT em GCP
    azure/              ← Stamp-MGMT em Azure
  stamp/
    aws/<region>/       ← Stamp regional em AWS
    gcp/<region>/       ← Stamp regional em GCP
    azure/<region>/     ← Stamp regional em Azure
  modules/
    network/            ← aws-vpc, gcp-vpc, azure-vnet
    k8s/                ← aws-eks, gcp-gke, azure-aks
    storage/            ← aws-s3-tfstate, gcp-gcs-tfstate, azure-storage-tfstate
    dns/                ← aws-route53-zone, gcp-cloud-dns, azure-dns-zone
```

### 2.3 Crossplane — Recursos Dinâmicos e Self-Healing

Crossplane é usado para **recursos gerenciados dinamicamente** pelo Sindri e
pelo Brokkr — recursos que nascem, morrem e precisam de reconciliação contínua.

**Responsabilidades:**

- Composições XStamp: abstração multi-cloud para provisionamento de Stamps.
- Buckets por Stamp/Cell: criados e destruídos com o lifecycle da Cell.
- DNS records dinâmicos: registros por Ingress de cada Cell.
- IAM per-workload: roles efêmeros atrelados a workloads K8s (IRSA, Workload
  Identity).

**Por que Crossplane aqui (e não Terraform):**

1. Kubernetes-native: o sindri-controller é um Operator Go e cria CRDs, não
   executa subprocessos `terraform apply`.
2. Reconciliação contínua: recurso deletado manualmente é recriado
   automaticamente pelo loop de reconciliação.
3. XRDs (Composite Resource Definitions): abstraem diferenças entre AWS, GCP e
   Azure numa única interface.
4. Self-healing alinhado com a filosofia do Bifrost (Brokkr self-heals Cells,
   Crossplane self-heals infra).

**Compositions definidas:**

| XRD         | Descrição                                       | Providers          |
| :---------- | :---------------------------------------------- | :----------------- |
| `XStamp`    | Rede + Cluster + Storage para um Stamp completo | AWS, GCP, Azure    |
| `XNetwork`  | VPC/Subnets/NAT para um Stamp                   | AWS, GCP, Azure    |
| `XStorage`  | Bucket + IAM de acesso para um Stamp ou Cell    | AWS, GCP, Azure    |
| `XDNSEntry` | Record DNS para um Ingress de Cell              | Route53, Cloud DNS |

### 2.4 Cluster API (CAPI) — Lifecycle de Clusters K8s

O CAPI é usado especificamente para o **ciclo de vida de clusters K8s**:
criação, scaling de node pools, upgrade de versão e destruição. Ele é
orquestrado pelo Sindri em conjunto com Crossplane.

**Relação com Terraform:** Terraform cria o cluster inicial do Control Plane
(Stamp-MGMT). CAPI gerencia clusters subsequentes (Stamps regionais)
declarativamente a partir do Stamp-MGMT.

### 2.5 Fronteira Decisória

```mermaid
flowchart TD
    Start(("Novo recurso de infra")) --> Q1{"Existe antes do K8s?"}

    Q1 -- "Sim (VPC, State Backend)" --> Terraform["Terraform"]
    Q1 -- "Não" --> Q2{"Muda frequentemente<br/>ou é dinâmico?"}

    Q2 -- "Sim (buckets por Cell,<br/>DNS records)" --> Crossplane["Crossplane"]
    Q2 -- "Não" --> Q3{"É um app/addon<br/>dentro do K8s?"}

    Q3 -- "Sim (Prometheus,<br/>RabbitMQ, apps)" --> ArgoCD["ArgoCD / Helm"]
    Q3 -- "Não" --> Q4{"Exige review humano<br/>(IAM, KMS)?"}

    Q4 -- "Sim" --> Terraform
    Q4 -- "Não" --> Crossplane
```

---

## 3. Network & CNI Layer

### 3.1 Container Network Interface (CNI)

O Bifrost utiliza **Cilium** (preferência) ou **Calico** como CNI, dependendo
do provider de K8s. Ambos suportam Network Policies L3/L4 e L7, mas Cilium
é preferido por performance (eBPF) e observabilidade nativa.

### 3.2 Network Policies

Cada Stamp implementa Network Policies restritivas por namespace:

- **bifrost-system:** Acesso apenas de Admin e Brokkr.
- **bifrost-cell-\*:** Acesso apenas entre pods da mesma Cell + Ingress.
- **Isolamento inter-Cell:** Cells não se comunicam diretamente; roteamento
  passa pelo Ingress Controller.

### 3.3 mTLS (Zero Trust Networking)

Todo tráfego pod-a-pod é cifrado via mTLS, implementado por SPIFFE/SPIRE. Os
certificados X.509 são emitidos pelo Svalinn e injetados automaticamente via
SPIRE Agent.

### 3.4 Ingress Controller

| Componente       | Tecnologia                       | Escopo |
| :--------------- | :------------------------------- | :----- |
| **Ingress HTTP** | NGINX Ingress / Kong / Traefik   | Stamp  |
| **Ingress TCP**  | NLB (para tráfego ISO 8583/gRPC) | Stamp  |
| **TLS**          | cert-manager + Svalinn CA        | Stamp  |

---

## 4. Data Layer

O Data Layer é a camada de persistência, mensageria e cache que deve existir
em cada Stamp antes de qualquer módulo de domínio.

### 4.1 Componentes por Ambiente

| Componente      | Tecnologia                 | Escopo                 | Propósito                                                              |
| :-------------- | :------------------------- | :--------------------- | :--------------------------------------------------------------------- |
| **YugabyteDB**  | YugabyteDB 2.20.2          | Global + per-Stamp     | Banco transacional distribuído. World State (Yggdrasil), Vanir, Mimir. |
| **immuDB**      | immuDB 1.5.0               | Global (Control Plane) | Authenticated Ledger (Yggdrasil). Merkle Trees e auditoria imutável.   |
| **RabbitMQ**    | RabbitMQ 3.13.6 (AMQP)     | per-Stamp              | Barramento de eventos assíncronos entre módulos.                       |
| **DragonflyDB** | DragonflyDB 1.21.1 (RESP3) | per-Stamp              | Cache L2 Redis-compatible. Projeções, BIN lookup (Mimir).              |
| **MinIO**       | MinIO (S3-compatible)      | Global (Stamp-MGMT)    | Object storage: topology maps (Heimdall), backups, clearing files.     |

### 4.2 Princípio: Everything in Kubernetes

Para manter consistência multi-cloud, **todos os componentes de dados rodam
como pods/StatefulSets** dentro do K8s — nunca como serviços gerenciados
(RDS, Cloud SQL, Elasticache). Isso garante portabilidade entre AWS, GCP e
Azure sem lock-in.

> A exceção é o Storage Class subjacente (EBS, Persistent Disks, Managed
> Disks), que é provido pela cloud como "infra bruta".

### 4.3 Topologia de Dados

```mermaid
graph TB
    subgraph ControlPlane ["Control Plane (Stamp-MGMT)"]
        style ControlPlane fill:#fff8e1,stroke:#f57f17,color:#000000
        YBGlobal["YugabyteDB Global<br/>(Vanir, Mimir, Sindri state)"]
        immuDB["immuDB<br/>(Yggdrasil Ledger)"]
        MinIOGlobal["MinIO Global<br/>(Heimdall Origin, Backups)"]
    end

    subgraph StampN ["Stamp Regional (N)"]
        style StampN fill:#fff8e1,stroke:#f57f17,color:#000000
        YBLocal["YugabyteDB Local<br/>(Journal, Projeções)"]
        RabbitLocal["RabbitMQ<br/>(Event Bus)"]
        DragonflyLocal["DragonflyDB<br/>(Cache L2)"]
        MinIOLocal["MinIO Local<br/>(Buffers, Logs)"]
    end

    YBGlobal -.->|"CDC / Replication"| YBLocal
    MinIOGlobal -.->|"Topology Maps"| StampN
```

---

## 5. Security Layer (The Shield)

### 5.1 Secret Management — HashiCorp Vault

- **Vault HA Cluster** no Stamp-MGMT com backend Raft ou Consul.
- **Engine PKI:** Emite certificados para CA intermediárias (integração com
  Svalinn).
- **Engine Transit:** Assinatura de payloads (topology maps do Heimdall).
- **Engine KV v2:** Credenciais de banco, tokens, chaves de integração.
- **Integração com K8s:** Vault Agent Injector ou CSI Secret Store Driver.
- **Unseal:** Shamir Secret Sharing (3 de 5) para unseal manual em produção.
  Auto-unseal via KMS (AWS/GCP/Azure) para dev/staging.

### 5.2 Identity Provider — Keycloak

- **Backoffice:** Autenticação de engenheiros, operadores e SREs.
- **Service Accounts:** Autenticação de pipelines CI/CD.
- **Realms:** Separação por tenant tier (admin, operador, readonly).
- **Integração:** OIDC com ArgoCD, Grafana, Vault UI.

### 5.3 Workload Identity — SPIFFE/SPIRE

Cada workload K8s recebe uma identidade criptográfica (SPIFFE ID) via SPIRE
Agent. Isso elimina a necessidade de tokens/API keys para comunicação
service-to-service.

| Componente       | Escopo          | Função                                                |
| :--------------- | :-------------- | :---------------------------------------------------- |
| **SPIRE Server** | Stamp-MGMT      | Emite SVIDs (certificados) para workloads registrados |
| **SPIRE Agent**  | Cada node (K8s) | Atesta pods e injeta SVIDs via Unix Domain Socket     |
| **Svalinn**      | Global          | CA raiz que valida a cadeia SPIFFE (integração)       |

### 5.4 Policy Engine — OPA/Gatekeeper

Open Policy Agent (via Gatekeeper) implementa políticas de admissão no K8s:

- Proibir containers com `privileged: true`.
- Exigir labels obrigatórios (`environment`, `bounded_context`, `service_name`).
- Proibir imagens de registries não aprovados.
- Limitar resource requests/limits.
- Proibir `hostNetwork`, `hostPID`, `hostIPC`.

### 5.5 cert-manager

Gerenciamento de certificados TLS para Ingress (Let's Encrypt para externo,
Svalinn CA para interno). Integração com Vault PKI para emissão automática.

---

## 6. Observability Layer (The Eyes)

A plataforma não pode ser um "voo cego". A stack de observabilidade é
pré-requisito para qualquer deploy de serviço.

> **Regra de Ouro:** Nenhum serviço sobe sem expor métricas em `/metrics`
> (Prometheus format) e enviar logs estruturados em JSON para stdout.

### 6.1 Métricas — Prometheus + Thanos

- **Prometheus Operator** (per-Stamp): Scraping local, retenção de 2h.
- **Thanos Sidecar** (per-Stamp): Upload de blocos para storage de longa
  duração.
- **Thanos Query** (Control Plane): Visão federada de todos os Stamps.
- **Thanos Compactor** (Control Plane): Compactação e downsampling.

### 6.2 Logs — Promtail + Loki

- **Promtail** (per-node): Coleta logs de stdout de todos os pods.
- **Loki** (Control Plane): Agregação e indexação de logs.
- **Retenção:** 30 dias em hot, 1 ano em cold (MinIO/S3).

### 6.3 Tracing — OpenTelemetry + Tempo

- **OpenTelemetry Collector** (per-Stamp): Recebe traces via OTLP (gRPC/HTTP).
- **Tempo** (Control Plane): Storage de traces distribuído.
- **Amostragem:** Head-based sampling a 10% no Stamp; tail-based a 100% para
  erros e latências > P99.

### 6.4 Dashboards — Grafana

- **Grafana** (Control Plane): Dashboards Golden Signals pré-provisionados via
  ConfigMaps (GitOps).
- **Data Sources:** Thanos (métricas), Loki (logs), Tempo (traces).
- **Alerting:** Alertmanager via Prometheus Operator.

### 6.5 Modelo Federado (Resiliência)

O modelo é **"Coletar Localmente, Consultar Globalmente"**:

| Pilar        | No Stamp (Local)                                | No Control Plane (Global)                 | Resiliência                                      |
| :----------- | :---------------------------------------------- | :---------------------------------------- | :----------------------------------------------- |
| **Métricas** | Prometheus + Thanos Sidecar (dados recentes 2h) | Thanos Query + Compactor (visão federada) | Stamp segue coletando se Global cair.            |
| **Logs**     | Promtail (coleta e buffer)                      | Loki Distribuído (ingestão central)       | Buffer no node se conexão cair.                  |
| **Tracing**  | OTEL Collector (amostragem local)               | Tempo (storage de traces)                 | Traces locais úteis; globais para debug X-stamp. |

---

## 7. Delivery Layer (The Factory)

### 7.1 GitOps Controller — ArgoCD

- Sincroniza o estado desejado no Git com o cluster via reconciliação contínua.
- **Applications:** Um Application por serviço Bifrost.
- **AppProjects:** Separação por domínio (infra, security, domain, observability).
- **ApplicationSets:** Templates para deploy automático em múltiplos Stamps.
- **Sync Waves:** Ordem de deploy definida por annotations.

### 7.2 Container Registry — Harbor

- Armazenamento seguro de imagens Docker assinadas (Cosign/Notation).
- Scan de vulnerabilidades integrado (Trivy).
- Replicação multi-região para Stamps distribuídos.
- Alternativa cloud-managed: ECR (AWS), GCR/Artifact Registry (GCP), ACR (Azure).

### 7.3 Helm Charts Repository

- Charts dos serviços Bifrost versionados no Harbor ou ChartMuseum.
- Valores por ambiente em repositório Git separado (GitOps).

---

## 8. DNS & Ingress Layer

### 8.1 External-DNS

Reconcilia automaticamente DNS records com Ingress/Service resources do K8s.
Suporta Route 53, Cloud DNS e Azure DNS.

### 8.2 Ingress por Stamp

Cada Stamp possui seu próprio Ingress Controller (NGINX/Kong/Traefik) exposto
via Load Balancer do cloud provider. O Heimdall publica os endpoints de cada
Stamp para que o Muninn SDK faça Client-Side Load Balancing.

### 8.3 cert-manager

Gerencia automaticamente certificados TLS:

- **Externo:** Let's Encrypt (ACME) para endpoints públicos.
- **Interno:** Svalinn CA (via Vault PKI) para mTLS entre serviços.

---

## 9. Estratégia Multi-Cloud

A fundação é desenhada para ser **cloud-agnostic** através de abstrações:

| Camada            | AWS           | GCP               | Azure               | Abstração                 |
| :---------------- | :------------ | :---------------- | :------------------ | :------------------------ |
| **Rede**          | VPC, NAT GW   | VPC, Cloud NAT    | VNet, NAT GW        | Terraform modules         |
| **Compute**       | EKS           | GKE               | AKS                 | CAPI + Crossplane XStamp  |
| **Storage**       | EBS, S3       | PD, GCS           | Managed Disks, Blob | StorageClass + Crossplane |
| **DNS**           | Route 53      | Cloud DNS         | Azure DNS           | External-DNS              |
| **IAM**           | IRSA          | Workload Identity | Managed Identity    | Crossplane compositions   |
| **KMS**           | AWS KMS       | Cloud KMS         | Azure Key Vault     | Vault Transit (abstração) |
| **LB**            | ALB/NLB       | GCLB              | App GW/Azure LB     | Ingress Controller        |
| **State Backend** | S3 + DynamoDB | GCS               | Azure Storage       | Terraform backend config  |

> **Princípio:** A cloud fornece "infra bruta" (rede, disco, compute). Tudo que
> é lógica de plataforma roda como pod dentro do K8s.

---

## 10. Estratégia Distribuída (Resiliência de Stamp)

Cada **Stamp** é uma unidade de sobrevivência autônoma. A fundação também deve
ser distribuída para garantir operação mesmo com perda de conectividade com o
Control Plane.

### 10.1 Modelo: Autoridade Central, Operação Local

```mermaid
graph LR
    subgraph ControlPlane ["Control Plane (Global)"]
        VaultMaster["Vault Master"]
        SvalinnRoot["Svalinn Root CA"]
        ThanosGlobal["Thanos Query"]
        LokiGlobal["Loki Central"]
        ArgoCD["ArgoCD"]
    end

    subgraph Stamp ["Stamp Regional"]
        VaultAgent["Vault Agent<br/>(cache de secrets)"]
        SPIREAgent["SPIRE Agent<br/>(mTLS local)"]
        PromLocal["Prometheus<br/>(métricas locais)"]
        OTELLocal["OTEL Collector<br/>(traces locais)"]
    end

    VaultMaster -.->|"Sync"| VaultAgent
    SvalinnRoot -.->|"CRL/OCSP"| SPIREAgent
    PromLocal -.->|"Remote Write"| ThanosGlobal

    style ControlPlane fill:#fff8e1,stroke:#f57f17,color:#000000
    style Stamp fill:#fff8e1,stroke:#f57f17,color:#000000
```

### 10.2 Segurança Distribuída

| Componente     | No Stamp (Local)                            | No Control Plane (Global)               | Resiliência                                         |
| :------------- | :------------------------------------------ | :-------------------------------------- | :-------------------------------------------------- |
| **Secrets**    | Vault Agent (cache local, TTL configurável) | Vault Cluster HA (Mestre, Raft backend) | Pod roda com cache mesmo sem Vault Global.          |
| **Identidade** | SPIRE Agent (emissão local de SVIDs)        | Svalinn Root CA + SPIRE Server          | Certificados de curta duração renovados localmente. |
| **Políticas**  | OPA/Gatekeeper (admissão local)             | Políticas sincronizadas via GitOps      | Políticas cached no cluster local.                  |

### 10.3 Dados Distribuídos

| Componente      | No Stamp (Local)          | No Control Plane (Global)      | Resiliência                                      |
| :-------------- | :------------------------ | :----------------------------- | :----------------------------------------------- |
| **YugabyteDB**  | Cluster local (Journal)   | Cluster global (Vanir, Sindri) | Stamp opera com dados locais; sync eventual.     |
| **RabbitMQ**    | Cluster local (Event Bus) | N/A (per-Stamp only)           | Mensageria local continua sem Control Plane.     |
| **DragonflyDB** | Cache L2 local            | N/A (per-Stamp only)           | Cache local independente.                        |
| **MinIO**       | Buckets locais (buffers)  | MinIO Global (Heimdall Origin) | Stamp usa buffers locais se Global indisponível. |

> **Conceito Chave:** O Stamp deve conseguir processar pagamentos pré-autorizados
> (modo SiP — Store-in-Place) mesmo se o link com o Control Plane for cortado.
> A camada de fundação local garante isso.

---

## 11. Ordem de Bootstrapping

O bootstrap é dividido em dois fluxos distintos: Control Plane e Stamp Regional.

### 11.1 Bootstrap do Control Plane (Stamp-MGMT)

Este é o primeiro cluster a existir. Criado inteiramente via Terraform.

```mermaid
sequenceDiagram
    autonumber
    participant SRE as "SRE"
    participant TF as "Terraform"
    participant K8s as "Stamp-MGMT (K8s)"

    Note over SRE,K8s: Fase 0: State Backend
    SRE->>TF: terraform apply (global-backend/)
    TF-->>SRE: S3 + DynamoDB criados

    Note over SRE,K8s: Fase 1: Infra Física
    SRE->>TF: terraform apply (control-plane/aws/)
    TF-->>K8s: VPC + EKS + Node Groups

    Note over SRE,K8s: Fase 2: Segurança Base
    SRE->>K8s: helm install cert-manager
    SRE->>K8s: helm install vault (+ unseal)
    SRE->>K8s: helm install keycloak
    SRE->>K8s: helm install spire-server

    Note over SRE,K8s: Fase 3: Observabilidade
    SRE->>K8s: helm install prometheus-operator
    SRE->>K8s: helm install thanos
    SRE->>K8s: helm install loki + tempo

    Note over SRE,K8s: Fase 4: Delivery
    SRE->>K8s: helm install argocd
    SRE->>K8s: helm install harbor

    Note over SRE,K8s: Fase 5: IaC Controllers
    SRE->>K8s: helm install crossplane + providers
    SRE->>K8s: helm install cluster-api + providers

    Note over SRE,K8s: Fase 6: Data Layer Global
    SRE->>K8s: helm install yugabyte-operator (global)
    SRE->>K8s: helm install minio (global)
    SRE->>K8s: helm install rabbitmq

    Note over SRE,K8s: Fase 7: Platform (Level 1)
    SRE->>K8s: argocd sync svalinn
    SRE->>K8s: argocd sync yggdrasil
    SRE->>K8s: argocd sync vanir
    SRE->>K8s: argocd sync sindri
    SRE->>K8s: argocd sync heimdall-publisher
```

### 11.2 Bootstrap de Stamp Regional

Stamps regionais são criados pelo **Sindri** (automaticamente ou sob demanda).
O pipeline "The Forge" usa Crossplane + CAPI.

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "Sindri Controller"
    participant CP as "Crossplane"
    participant CAPI as "Cluster API"
    participant Stamp as "Novo Stamp"
    participant ArgoCD as "ArgoCD"

    Note over Sindri,ArgoCD: Fase 1: Infra Física (Crossplane)
    Sindri->>CP: Apply XStamp CRD (region=br-south-1)
    CP-->>Stamp: VPC + Subnets + NAT + Security Groups

    Note over Sindri,ArgoCD: Fase 2: Cluster K8s (CAPI)
    Sindri->>CAPI: Apply Cluster CRD
    CAPI-->>Stamp: EKS/GKE/AKS cluster + Node Pools

    Note over Sindri,ArgoCD: Fase 3: Bootstrap Apps (ArgoCD)
    Sindri->>ArgoCD: Create ApplicationSet para Stamp
    ArgoCD->>Stamp: Sync cert-manager, spire-agent, CNI
    ArgoCD->>Stamp: Sync prometheus, otel-collector
    ArgoCD->>Stamp: Sync vault-agent, opa/gatekeeper
    ArgoCD->>Stamp: Sync ingress-controller, external-dns

    Note over Sindri,ArgoCD: Fase 4: Data Layer
    ArgoCD->>Stamp: Sync yugabyte-operator (local)
    ArgoCD->>Stamp: Sync rabbitmq, dragonfly, minio

    Note over Sindri,ArgoCD: Fase 5: Ativação
    ArgoCD->>Stamp: Sync brokkr-operator
    Stamp-->>Sindri: Heartbeat (Ready, 0 Cells)
    Sindri-->>Sindri: Registra no Heimdall Global
```

### 11.3 Resumo: Quem Cria O Quê

| O que é criado          | Quem cria       | Ferramenta        |
| :---------------------- | :-------------- | :---------------- |
| State Backend           | SRE (manual)    | Terraform         |
| Stamp-MGMT (1o cluster) | SRE (manual)    | Terraform         |
| Stamp-MGMT addons       | SRE → ArgoCD    | Helm + ArgoCD     |
| Stamp Regional (infra)  | Sindri          | Crossplane + CAPI |
| Stamp Regional (addons) | Sindri → ArgoCD | Helm + ArgoCD     |
| Cells dentro do Stamp   | Brokkr          | K8s API direta    |

---

## 12. Dependências Entre Camadas

```mermaid
graph TD
    TF["Terraform<br/>(VPC, Cluster, IAM)"]
    CP["Crossplane + CAPI<br/>(Stamps dinâmicos)"]
    CNI["Cilium/Calico<br/>(Network Policies)"]
    SPIRE["SPIFFE/SPIRE<br/>(Workload Identity)"]
    Vault["Vault<br/>(Secrets)"]
    OPA["OPA/Gatekeeper<br/>(Admission Control)"]
    Prom["Prometheus + Thanos<br/>(Métricas)"]
    Loki["Loki<br/>(Logs)"]
    OTEL["OTEL + Tempo<br/>(Traces)"]
    Argo["ArgoCD<br/>(GitOps)"]
    Harbor["Harbor<br/>(Registry)"]
    YB["YugabyteDB<br/>(Data)"]
    RMQ["RabbitMQ<br/>(Events)"]
    DF["Dragonfly<br/>(Cache)"]
    MinIO["MinIO<br/>(Object Storage)"]
    CM["cert-manager<br/>(TLS)"]
    Ingress["Ingress Controller"]

    TF --> CNI
    TF --> CP
    CNI --> SPIRE
    CNI --> Vault
    Vault --> CM
    CM --> Ingress
    SPIRE --> OPA
    Vault --> YB
    Vault --> RMQ
    OPA --> Prom
    Prom --> Loki
    Prom --> OTEL
    Prom --> Argo
    Argo --> Harbor
    Argo --> YB
    Argo --> RMQ
    Argo --> DF
    Argo --> MinIO

    style TF fill:#e8eaf6,stroke:#283593
    style CP fill:#e0f2f1,stroke:#00695c
    style Vault fill:#fce4ec,stroke:#b71c1c
    style Prom fill:#f3e5f5,stroke:#6a1b9a
    style Argo fill:#fff8e1,stroke:#f57f17
    style YB fill:#fff3e0,stroke:#e65100
```

---

## 13. Referências

- `bifrost-provisioning-plan.md` — Plano detalhado de provisionamento multi-cloud com esqueleto Terraform.
- `crossplane-vs-terraform-analysis.md` — Análise de fronteiras Crossplane vs Terraform.
- `Sindri/docs/ARCHITECTURE-OVERVIEW.md` — Provisionamento de Stamps (The Forge).
- `Brokkr/docs/ARCHITECTURE-OVERVIEW.md` — Provisionamento de Cells (Mitose).
- `Svalinn/docs/ARCHITECTURE-OVERVIEW.md` — PKI, SPIFFE/SPIRE, Vault integration.
- `Yggdrasil/docs/ARCHITECTURE-OVERVIEW.md` — Data Platform (YugabyteDB + immuDB).
- `.dev-environment/overview.md` — Tabela de ambientes e ciclo de promoção.
