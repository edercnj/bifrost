# 🟨 Bifrost — Golden Template Terraform

Padrão oficial de estrutura e boas práticas de Terraform para o Bifrost.

---

## 1. Objetivo

- Padronizar **estrutura de pastas** de Terraform.
- Padronizar **remote state**, workspaces e naming.
- Definir **módulos reutilizáveis** (network, k8s, rabbitmq, db, serviço).
- Garantir tagging consistente entre clouds.

---

## 2. Estrutura de Diretórios

Padrão:

```text
infra/terraform/
  modules/
    network/
    k8s-cluster/
    rabbitmq/
    yugabyte/
    bifrost-service/
  envs/
    dev/
      main.tf
      backend.tf
      variables.tf
    staging/
    prod/
```

Regra:

- Toda definição de recurso deve estar:
  - em um módulo reutilizável, OU
  - nas pastas de `envs/<env>` consumindo módulos.

---

## 3. Remote State

Cada ambiente (`dev`, `staging`, `prod`) deve ter `backend.tf` definido.

Exemplo (S3 + DynamoDB):

```hcl
terraform {
  backend "s3" {
    bucket         = "bifrost-terraform-state"
    key            = "envs/dev/terraform.tfstate"
    region         = "sa-east-1"
    dynamodb_table = "bifrost-terraform-locks"
    encrypt        = true
  }
}
```

### Usando LocalStack (dev/CI)

Para evitar dependência de conta AWS em desenvolvimento/CI, o backend pode apontar para o **LocalStack** (S3+DynamoDB).
Referência: [ADR-BIFROST-23](../architecture/Bifrost/ADR/ADR-BIFROST-23.md).

1) Subir o LocalStack com serviços de `s3` e `dynamodb`:

```bash
docker run --rm -it -p 4566:4566 -e SERVICES="s3,dynamodb,sts" localstack/localstack:3
awslocal s3 mb s3://bifrost-terraform-state
awslocal dynamodb create-table \
  --table-name bifrost-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1
```

2) Exemplo de `backend.tf` para LocalStack:

```hcl
terraform {
  backend "s3" {
    bucket                      = "bifrost-terraform-state"
    key                         = "envs/dev/terraform.tfstate"
    region                      = "us-east-1"
    endpoint                    = "http://localhost:4566"
    dynamodb_table              = "bifrost-terraform-locks"
    dynamodb_endpoint           = "http://localhost:4566"
    force_path_style            = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
  }
}
```

3) Providers AWS apontando para o LocalStack:

```hcl
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  s3_use_path_style           = true
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true

  endpoints = {
    s3       = "http://localhost:4566"
    dynamodb = "http://localhost:4566"
    sts      = "http://localhost:4566"
  }
}
```

> Use apenas para `dev`/CI. Ambientes `staging`/`prod` devem continuar apontando para AWS real.
> Em pipelines CI, suba o container do LocalStack (`docker run ...localstack:3`) e crie bucket/tabela antes do `terraform init`.

---

## 4. Módulos Obrigatórios

### 4.1. `modules/network`

Responsável por:

- VPCs
- Subnets (public/private)
- NAT Gateways
- Route Tables
- Security Groups de base

### 4.2. `modules/k8s-cluster`

Responsável por:

- Cluster (EKS/AKS/GKE)
- Node groups / node pools
- Addons básicos (CNI, CoreDNS, etc.)

### 4.3. `modules/rabbitmq`

Responsável por:

- Instâncias/Clusters RabbitMQ gerenciados ou self-hosted.
- Configuração base (vhosts, users, etc.).

### 4.4. `modules/yugabyte`

Responsável por:

- Cluster Yugabyte/YSQL/YCQL.
- Config básica de redes, roles, databases.

### 4.5. `modules/bifrost-service`

Responsável por recursos relacionados a um serviço Bifrost:

- Namespaces K8s.
- ConfigMaps/Secrets (ou integration com external-secrets).
- Filas/Exchanges específicas (se o broker tiver suporte via Terraform).
- Quotas e policies específicas.

---

## 5. Tags / Labels Obrigatórias

Todos os recursos suportados devem ser criados com tags:

```hcl
locals {
  common_tags = {
    Project             = "Bifrost"
    BifrostBoundedContext = var.bounded_context
    BifrostService      = var.service_name
    Environment         = var.environment
    Owner               = var.owner
  }
}
```

Uso:

```hcl
resource "aws_s3_bucket" "example" {
  bucket = "bifrost-example-${var.environment}"

  tags = local.common_tags
}
```

---

## 6. Variáveis Padrão de Módulos

Todo módulo deve seguir convenções mínimas:

```hcl
variable "environment" {
  type        = string
  description = "Environment name (dev, staging, prod)"
}

variable "bounded_context" {
  type        = string
  description = "Bifrost bounded context"
}

variable "service_name" {
  type        = string
  description = "Bifrost service name"
}
```

---

## 7. Boas Práticas de Organização

- Cada `envs/<env>` tem seu próprio `main.tf`:
  - chama módulos (network, cluster, serviços).
- Workspaces opcionais; se usados, manter naming previsível.
- Nenhum recurso crítico deve ser criado fora de Terraform (infra “gambi”).

---

## 8. Política de Segurança

- State sempre criptografado (`encrypt = true`).
- Locks habilitados (DynamoDB / equivalente).
- Nunca commitar:
  - `*.tfstate`
  - `*.tfstate.backup`
  - `terraform.tfvars` com segredos.

---

## 9. Checklist para IA (Terraform)

Ao gerar IaC para Bifrost, a IA deve:

1. Respeitar a estrutura `infra/terraform/modules` + `envs`.
2. Usar `backend` remoto para state.
3. Usar `local.common_tags` para todos recursos.
4. Não criar recursos “avulsos” sem tags.
5. Nunca incluir segredos diretos em código Terraform.
