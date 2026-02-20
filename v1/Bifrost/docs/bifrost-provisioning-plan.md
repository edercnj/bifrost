---
id: bifrost-provisioning-plan
title: Plano de Provisionamento Multi-Cloud do Bifrost
type: Infrastructure-Plan
version: 3.0.0
status: Final
owner: Platform Engineering
---

# Plano de Provisionamento Multi‑Cloud do Bifrost

## (Everything in Kubernetes + Terraform‑First)

Este documento define o **plano de provisionamento** do ecossistema Bifrost em
**AWS, GCP e Azure**, seguindo a máxima:

> **Everything in Kubernetes – a nuvem fornece infraestrutura bruta; o resto é
> pod.**

Ele é pensado para ser consumido tanto por humanos quanto por IA (como “contrato
mental” do que existe e de como deve ser criado via Terraform).

---

## 1. Premissas Gerais

- Toda a lógica de plataforma roda em **Kubernetes**:
  - Vault, Keycloak, YugabyteDB, RabbitMQ, MinIO, Svalinn, Vanir, Sindri,
    Heimdall, Brokkr, Huginn, Muninn etc.
- Cada **Stamp** é uma unidade completa:
  - 1 cluster K8s + 1 cluster Yugabyte + rede + observabilidade local.
- A nuvem (AWS/GCP/Azure) é usada para:
  - Rede (VPC/VNet, subnets, firewall/SG/NSG)
  - Stamp gerenciado (EKS/GKE/AKS)
  - Storage (EBS/PD/Managed Disks, buckets)
  - DNS
  - IAM/KMS equivalentes
- Tudo é provisionado via **Terraform**, com modules reutilizáveis e backends
  por ambiente/região.

---

## 2. Componentes em Kubernetes

### 2.1 Control Plane Global (Stamp de Gestão)

> 1+ clusters K8s que hospedam o _cérebro_ da plataforma.

**Infra / Segurança:**

- **HashiCorp Vault (HA)**

  - Engine PKI para emissão de certificados internos.
  - Armazenamento de segredos globais (DB, tokens, integrações).

- **Svalinn (PKI Global / Cert Authority)**

  - API + distribuidores de CRL.
  - Integração com Vault e com clusters dos Stamps para mTLS/rotina de
    certificados.

- **Keycloak**
  - Realms de backoffice, operadores e serviços internos.
  - Integração com Vanir e com Svalinn (fluxo de ActivationCode, por exemplo).

**Orquestração Multi‑Stamp (Control Plane):**

- **Sindri**

  - Controlador global (CRDs de Stamp).
  - Orquestra criação de clusters por Stamp via Crossplane / Stamp API.
  - Integra com Terraform como “single source of infra” (estado versionado).

- **Thanos / Prometheus Global**
  - Prometheus central + Thanos Querier/Store/Compactor.
  - Consolida métricas de todos os Stamps.

**Master Data / Descoberta Global:**

- **Vanir**

  - Hub de Master Data global (merchants, devices, tenants, etc.).
  - Banco baseado em Yugabyte (cluster global próprio ou cluster de gestão).
  - CDC/distribuição de catálogos para Stamps.

- **Heimdall (Global Publisher)**
  - Responsável por gerar e publicar **Topology Maps** para Muninn/SDKs.
  - Publica mapas em armazenamento (S3/GCS/Azure Blob) e/ou CDN.

**Observabilidade Global:**

- **Stack Observabilidade do Control Plane**
  - Prometheus (global), Loki, Tempo, OpenTelemetry Collector.
  - Grafana com painéis globais (Sindri, Vanir, Svalinn, etc.).
- Possível GitOps (ArgoCD/Flux) para gerenciar manifestos do control plane.

---

### 2.2 Componentes por Stamp (Stamp de Dados / Pagamentos)

Cada Stamp é um cluster K8s completo (EKS/GKE/AKS ou K8s self‑managed) com:

**Infra do Stamp:**

- Ingress Controller (NGINX / Kong / Traefik).
- CNI (Calico/Cilium ou do provedor).
- cert-manager integrado com Svalinn/Vault.
- SPIRE / SPIFFE para identidade de workload (opcional, mas desejável).

**Plano de Dados (Data Plane local):**

- **YugabyteDB**

  - Operator + Stamp (StatefulSets) por Stamp.
  - Schemas: journal, projeções, caches locais, metadata do Stamp.

- **Dragonfly (L2 Cache / Redis‑compatible)**

  - Cache para projeções frequentes e dados compartilhados.

- **RabbitMQ**

  - Barramento de eventos interno: replication, projeções, integrações
    assíncronas.

- **MinIO**
  - Buckets locais para anexos, logs, backups, buffers, etc.

**Plano de Domínio (Serviços Bifrost):**

- **Huginn**

  - Orquestrador de transações de pagamento.

- **Yggdrasil Sidecar**

  - Sidecar acoplado ao Huginn, com acesso local ao cluster Yugabyte.
  - Responsável por operações de dados sensíveis.

- **Conectores (adquirentes, ISO8583, gRPC, REST)**

  - Serviços específicos por parceiro/integradora.
  - Sempre como serviços separados (Bulkheads), nunca dentro do Huginn.

- Serviços auxiliares de projeção, APIs administrativas locais, etc.

**Orquestração de Capacidade / Tenancy:**

- **Brokkr**

  - Operator que gerencia Cells (unidades de negócio).
  - CRDs de Cell, The Forge (criação de namespace + deploy das cells).

- Autoscales (HPA, KEDA, métricas customizadas).

**Segurança Local no Stamp:**

- Sidecars de mTLS e validação de CRL (consumindo Svalinn).
- Integração de secrets com Vault (Vault Agent Injector / CSI Provider).

**Observabilidade Local:**

- Prometheus local (scraping de serviços do Stamp).
- OTEL Collector (envio para Thanos/Tempo global).
- Logs para Loki (local ou global) / Cloud provider (eventualmente).

---

## 3. Recursos a Provisionar na Nuvem

Tudo abaixo é via **Terraform**, usando módulos por cloud.

### 3.1 AWS

**Rede / Stamp (por Stamp):**

- `aws_vpc`
- Subnets públicas/privadas (multi‑AZ se necessário).
- Internet Gateway, NAT Gateways, route tables.
- Security Groups, NACLs.

- **EKS Cluster**:

  - Control plane gerenciado.
  - Node Groups (EC2) ou Fargate profiles para nodes.

- Load Balancers:
  - ALB (Ingress HTTP/HTTPS).
  - NLB para tráfego TCP específico (se necessário).

**Storage / Estado:**

- Buckets S3 para:

  - State do Terraform (por ambiente/região).
  - Backups de Yugabyte, MinIO, arquivos grandes.
  - Topology Maps do Heimdall (se optar por S3).

- EBS (implícito, via StorageClass) para PVCs de:

  - Yugabyte, RabbitMQ, MinIO, etc.

- DynamoDB para lock de Terraform (remote state backs).

**DNS / IAM / KMS:**

- Route 53 Hosted Zones:

  - Domínio global (ex: `bifrost.io`)
  - Subdomínios por região/Stamp.

- IAM:

  - Roles para nodes EKS (IRSA).
  - Roles para Crossplane/Sindri se eles criarem infra diretamente.
  - Policies finas para acesso a S3/Dynamo/KMS.

- KMS:
  - Criptografia de volumes (EBS).
  - Criptografia de buckets S3.
  - Eventual integração com Vault (ex.: envelope encryption, transit).

---

### 3.2 GCP

**Rede / Stamp (por Stamp):**

- VPC + Subnets regionais.
- Firewall rules (ingress/egress).
- **GKE Stamp** (regional/zonal).
- Node Pools por perfil de workload.

- Load Balancers:
  - HTTP(S) LB para ingress.
  - Opcional TCP/UDP LB se necessário.

**Storage / Estado:**

- Buckets GCS para:

  - State Terraform (`gcs` backend).
  - Backups MinIO/Yugabyte, assets de integração, Topology Maps.

- Persistent Disks (PD) para PVCs de:
  - Yugabyte, RabbitMQ, MinIO, etc.

**DNS / IAM / KMS:**

- Cloud DNS zones (caso use GCP como DNS autoritativo de algum domínio/região).

- Service Accounts:

  - Nodes GKE.
  - Crossplane/Sindri.
  - Acesso a GCS, KMS etc.

- KMS keys para:
  - Criptografia de disks/buckets.

---

### 3.3 Azure

**Rede / Stamp (por Stamp):**

- Resource Groups (global e por Stamp).
- Virtual Network + Subnets.
- Network Security Groups (NSGs).
- **AKS Stamp**.
- Node pools (System/User) configurados.

- Azure Load Balancer / Application Gateway (para ingress/HTTP).

**Storage / Estado:**

- Storage Accounts:

  - Containers para state do Terraform (`azurerm` backend).
  - Containers para backups, assets, Topology Maps, etc.

- Managed Disks para:
  - PVCs de Yugabyte, RabbitMQ, MinIO.

**DNS / IAM:**

- Azure DNS Zones se necessário.

- Managed Identities:
  - Para nodes do AKS.
  - Para Crossplane/Sindri.
  - Para acesso a Storage Accounts/KMS.

---

## 4. Organização Terraform (Camadas)

Estratégia:

- **Backends** separados por ambiente e região.
- **States independentes** para Control Plane e para cada Stamp.
- **Modules reutilizáveis** para clouds distintas.

Camadas:

1. `global-backend`
   - Cria storage para state (S3/Dynamo, GCS, Azure Storage).
2. `control-plane`
   - Cria cluster K8s de gestão, DNS global, etc.
3. `stamp/<cloud>/<regiao>`
   - Cria infra de cada Stamp (VPC + cluster + storage + DNS local).
4. `modules/*`
   - Building blocks (network, k8s, storage, addons, apps).

---

## 5. Boas Práticas Críticas

- **Everything in Kubernetes**:  
  Evitar RDS, MSK, etc. para manter consistência multi‑cloud (Yugabyte,
  RabbitMQ, MinIO como pods/statefulsets).

- **Cloud como infra bruta**:  
  Rede, cluster, disco, DNS, object storage e KMS.

- **States separados**:  
  Control Plane !== Stamps.  
  Diferentes repositórios de state para evitar “big bang applies”.

- **Outputs padronizados** dos módulos:  
  `cluster_name`, `cluster_endpoint`, `kubeconfig`, `region`, `dns_zone`, etc.,
  para ajudar automações e IA.

---

## 6. Estrutura de Diretórios Terraform (Esqueleto)

A seguir, uma proposta de árvore para o repositório de IaC.

```text
infra/
  terraform/
    global-backend/
      main.tf
      variables.tf
      outputs.tf

    control-plane/
      aws/
        main.tf
        variables.tf
        outputs.tf
      gcp/
        main.tf
        variables.tf
        outputs.tf
      azure/
        main.tf
        variables.tf
        outputs.tf

    stamp/
      aws/
        br-south-1/
          main.tf
          variables.tf
          outputs.tf
        us-east-1/
          main.tf
          variables.tf
          outputs.tf
      gcp/
        southamerica-east1/
          main.tf
          variables.tf
          outputs.tf
      azure/
        brazilsouth/
          main.tf
          variables.tf
          outputs.tf

    modules/
      network/
        aws-vpc/
          main.tf
          variables.tf
          outputs.tf
        gcp-vpc/
          main.tf
          variables.tf
          outputs.tf
        azure-vnet/
          main.tf
          variables.tf
          outputs.tf

      k8s/
        aws-eks/
          main.tf
          variables.tf
          outputs.tf
        gcp-gke/
          main.tf
          variables.tf
          outputs.tf
        azure-aks/
          main.tf
          variables.tf
          outputs.tf

      storage/
        aws-s3-tfstate/
          main.tf
          variables.tf
          outputs.tf
        gcp-gcs-tfstate/
          main.tf
          variables.tf
          outputs.tf
        azure-storage-tfstate/
          main.tf
          variables.tf
          outputs.tf

      dns/
        aws-route53-zone/
          main.tf
          variables.tf
          outputs.tf
        gcp-cloud-dns/
          main.tf
          variables.tf
          outputs.tf
        azure-dns-zone/
          main.tf
          variables.tf
          outputs.tf

      k8s-addons/
        base/
          main.tf
          variables.tf
        data-plane/
          main.tf
          variables.tf
        bifrost-apps/
          main.tf
          variables.tf
        control-plane/
          main.tf
          variables.tf
```

---

## 7. Exemplos de `main.tf` (Esqueleto)

### 7.1 `terraform/global-backend/main.tf`

Exemplo enxuto focado em AWS para state (análogo em GCP/Azure):

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "bifrost-tfstate-global"
    key            = "global-backend/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "bifrost-tf-locks"
    encrypt        = true
  }
}

provider "aws" {
  region = var.region
}

module "aws_tf_state" {
  source = "../modules/storage/aws-s3-tfstate"

  bucket_name     = var.tf_state_bucket_name
  dynamodb_table  = var.tf_lock_table_name
  force_destroy   = false
}
```

### 7.2 `terraform/modules/storage/aws-s3-tfstate/main.tf`

```hcl
resource "aws_s3_bucket" "tf_state" {
  bucket = var.bucket_name

  versioning {
    enabled = true
  }

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        sse_algorithm = "AES256"
      }
    }
  }
}

resource "aws_dynamodb_table" "tf_locks" {
  name         = var.dynamodb_table
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}

output "bucket_name" {
  value = aws_s3_bucket.tf_state.id
}

output "dynamodb_table" {
  value = aws_dynamodb_table.tf_locks.name
}
```

---

### 7.3 `terraform/stamp/aws/br-south-1/main.tf`

Cria VPC + EKS para um Stamp:

```hcl
terraform {
  required_version = ">= 1.6.0"

  backend "s3" {
    bucket         = "bifrost-tfstate-br-south-1"
    key            = "stamp/aws/br-south-1/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "bifrost-tf-locks"
    encrypt        = true
  }
}

provider "aws" {
  region = var.region
}

module "network" {
  source = "../../../modules/network/aws-vpc"

  name_prefix = "bifrost-br-south-1"
  cidr_block  = var.vpc_cidr

  az_count           = 2
  enable_nat_gateway = true
}

module "eks" {
  source = "../../../modules/k8s/aws-eks"

  cluster_name = "bifrost-stamp-br-south-1"
  vpc_id       = module.network.vpc_id
  subnet_ids   = module.network.private_subnet_ids

  node_instance_type = var.node_instance_type
  desired_capacity   = var.node_desired_capacity
}
```

---

### 7.4 Addons Kubernetes por Stamp (`k8s-addons/base`, etc.)

Exemplo bem simplificado de `modules/k8s-addons/base/main.tf`:

```hcl
terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.26"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
  }
}

provider "kubernetes" {
  host                   = var.kube_host
  cluster_ca_certificate = base64decode(var.kube_ca)
  token                  = var.kube_token
}

provider "helm" {
  kubernetes {
    host                   = var.kube_host
    cluster_ca_certificate = base64decode(var.kube_ca)
    token                  = var.kube_token
  }
}

# Exemplo: cert-manager
resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  namespace  = "cert-manager"
  create_namespace = true

  set {
    name  = "installCRDs"
    value = "true"
  }
}

# Exemplo: ingress controller
resource "helm_release" "nginx_ingress" {
  name       = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  namespace  = "ingress-nginx"
  create_namespace = true
}
```

---

### 7.5 Addons do Data Plane (`k8s-addons/data-plane`)

Aqui entram Yugabyte, RabbitMQ, MinIO, Dragonfly, etc., todos via
Helm/manifesto:

```hcl
resource "helm_release" "yugabyte" {
  name       = "yugabyte"
  repository = "https://charts.yugabyte.com"
  chart      = "yugabyte"
  namespace  = "yugabyte"
  create_namespace = true

  values = [
    file("${path.module}/values-yugabyte.yaml")
  ]
}

resource "helm_release" "rabbitmq" {
  name       = "rabbitmq"
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "rabbitmq"
  namespace  = "rabbitmq"
  create_namespace = true
}
```

---

### 7.6 Addons de Apps Bifrost (`k8s-addons/bifrost-apps`)

Huginn, Yggdrasil, Brokkr, etc. também via Helm ou manifests:

```hcl
resource "helm_release" "huginn" {
  name       = "huginn"
  repository = "https://repo.bifrost.local/helm"
  chart      = "huginn"
  namespace  = "bifrost-core"
  create_namespace = true

  values = [
    file("${path.module}/values-huginn.yaml")
  ]
}

resource "helm_release" "brokkr" {
  name       = "brokkr"
  repository = "https://repo.bifrost.local/helm"
  chart      = "brokkr"
  namespace  = "bifrost-system"
  create_namespace = true
}
```

---

## 8. Próximos Passos

- Refinar **módulos** (variáveis, outputs, naming convention).
- Adicionar **módulo de control-plane** com Vault, Keycloak, Sindri, Svalinn,
  Vanir, Heimdall Publisher e observabilidade global.
- Criar **valores de exemplo** (`*.tfvars`) por ambiente (dev/staging/prod) e
  por cloud.
- Integrar estes módulos nos **pipelines de CI/CD**, para que a IA possa
  planejar/rodar:
  - `terraform plan` / `apply`
  - Deploy de charts Bifrost
  - Testes de sanidade do Stamp (health check completo).

Este `.md` serve como blueprint do que provisionar, onde provisionar e como
organizar o código Terraform para que humanos e IA falem a mesma língua.
