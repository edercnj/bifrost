# 🟨 Bifrost — Golden Template Terraform (v2.0)

Padrão oficial de organização, segurança e boas práticas de Terraform para a plataforma Bifrost.

Aplica-se a todos os repositórios/projetos que provisionem infraestrutura da plataforma (global, plataforma, serviços, stamps/cells, etc.).

---

## 1. Objetivo

- Padronizar **estrutura de diretórios** de Terraform no Bifrost.
- Definir **convenções de ambientes** (dev, staging, prod, etc.).
- Padronizar uso de **remote state**, locking, versionamento de provider e segurança.
- Definir **módulos obrigatórios** alinhados ao stack Bifrost:
  - Network, Kubernetes, RabbitMQ, Yugabyte, cache (Dragonfly), auth (Keycloak), PKI (Svalinn), observabilidade, object storage, serviços Bifrost.
- Garantir **tags, naming e variáveis padrão** consistentes.
- Servir como **fonte de verdade** para a IA gerar Terraform aderente ao Bifrost.

---

## 2. Escopo

Este template cobre:

- Organização de repositório Terraform para:
  - **Global** (conta/org, DNS raiz, buckets de state, IAM base, etc.).
  - **Platform** (clusters, bancos, mensageria, observabilidade, etc.).
  - **Services** (Huginn, Yggdrasil, Muninn, etc.).
- Ambientes: `dev`, `staging`, `prod` (e derivados como `sandbox`, `qa`, etc.).
- Convenções de:
  - `backend` remoto,
  - providers,
  - módulos,
  - tags,
  - variáveis,
  - segurança e CI.

---

## 3. Estrutura de Diretórios

### 3.1 Visão geral

O Bifrost adota uma estrutura **Híbrida/Distribuída**:

- **Infraestrutura Compartilhada (Global/Platform):** Fica na raiz do Bifrost em `Bifrost/infra/`.
- **Infraestrutura do Serviço:** Fica dentro da pasta do próprio componente/domínio (ex: `Huginn/infra/`).

```text
(Raiz do Bifrost)
├── Bifrost/                        # Componente Core / Shared Resources
│   └── infra/                      # Infraestrutura Compartilhada
│       ├── terraform/
│       │   ├── global/                 # DNS raiz, IAM base, Buckets State, ECR Registry
│       │   ├── platform/               # K8s Clusters, YugabyteDB, RabbitMQ, Observability Stack
│       │   └── modules/                # Módulos reutilizáveis (source of truth)
│       │       ├── network/
│       │       ├── k8s-cluster/
│       │       ├── yugabyte/
│       │       └── bifrost-service/
│       └── helm/                       # Charts genéricos ou de plataforma (ex: ingress-nginx)
│
├── Huginn/                         # Componente / Serviço
│   ├── src/                        # Código Fonte (Ver golden-template-go.md)
│   ├── docs/                       # Documentação
│   └── infra/                      # Infraestrutura Deste Componente
│       ├── terraform/
│       │   ├── main.tf             # Chama modulo `bifrost-service`
│       │   ├── backend.tf          # State isolado deste serviço
│       │   └── providers.tf        # Providers injetados ou configurados
│       └── helm/                   # Chart específico do Huginn (Ver golden-template-k8s.md)
│
├── Yggdrasil/                      # Outro Componente...
│   └── infra/
│       └── terraform/
│
└── ...
```

### 3.2 Regras de organização

- **`infra/terraform/modules/`**: Contém a biblioteca de módulos oficiais.
  - O serviço (`Huginn/infra/terraform`) deve chamar esses módulos, nunca recriar infra do zero.
- **`Bifrost/infra/terraform/{global,platform}`**: Gerenciado pelo time de Platform/SRE.
  - Define a "base" onde os serviços vão rodar.
- **`{Component}/infra/terraform`**: Gerenciado pelo time do serviço (com review de SRE).
  - Define recursos exclusivos do serviço: filas específicas, databases lógicos, users, secrets, configs.
  - **NÃO** deve criar VPCs, Clusters K8s ou Instâncias de Banco Fim-a-Fim (deve usar recursos compartilhados da Platform).

---

## 4. Versionamento do Terraform & Providers

Todo stack deve declarar explicitamente:

```hcl
terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.25"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    # Adicionar aqui outros providers usados pelo stack
  }
}
```

Boas práticas:

- Nunca usar `version = "*"`.
- Atualizações de versão de provider devem passar por PR revisado.
- Versão de Terraform e de providers deve ser **alinhada entre stacks críticos** (platform, services core, etc.).

---

## 5. Remote State, Contas e Ambientes

### 5.1 Remote state

- **Obrigatório** o uso de remote state em todos os stacks não triviais.
- Deve usar:
  - Criptografia em repouso (`encrypt = true`),
  - Locking (DynamoDB ou equivalente),
  - Buckets/tabelas **por conta/ambiente** ou com prefixos bem definidos.

Exemplo (AWS, ambiente `prod`, stack `platform`):

```hcl
terraform {
  backend "s3" {
    bucket         = "bifrost-terraform-state-prod"
    key            = "platform/terraform.tfstate"
    region         = "sa-east-1"
    dynamodb_table = "bifrost-terraform-locks-prod"
    encrypt        = true
  }
}
```

### 5.2 Contas / projetos por ambiente

Recomendação:

- **Uma conta/projeto por ambiente**:
  - `bifrost-dev`
  - `bifrost-staging`
  - `bifrost-prod`
- Em cada conta:
  - `global/` para recursos globais da conta.
  - `platform/` para plataforma compartilhada.
  - `services/*` para serviços específicos.

### 5.3 Workspaces

- Não usar workspaces para separar `dev`/`staging`/`prod`.
- Workspaces só podem ser usados em casos muito específicos (ex.: múltiplos clientes homogêneos em um mesmo ambiente).
- Regra: **ambiente deve ser separado por diretório/backend, não por workspace**.

### 5.4 Desenvolvimento local e CI (LocalStack ou equivalente)

- Para desenvolvimento local/CI que precise simular AWS:
  - Usar LocalStack ou equivalente, **somente em ambientes não produtivos**.
  - Backends e providers devem apontar para o endpoint local e usar credenciais “dummy”.
  - O template deve deixar explícito que isso não é permitido para `staging`/`prod`.

---

## 6. Módulos Padrão do Bifrost

Todos os projetos Terraform devem, quando aplicável, reutilizar os módulos padrão do Bifrost.

### 6.1 `modules/network`

Responsável por:

- VPC(s),
- Subnets públicas/privadas,
- NAT Gateways,
- Route Tables,
- Security Groups base,
- Regras de egress/ingress padrão.

### 6.2 `modules/k8s-cluster`

Responsável por:

- Cluster Kubernetes (EKS/AKS/GKE),
- Node groups / node pools,
- Addons essenciais (CNI, CoreDNS, etc.),
- Integração com o provider `kubernetes`/`helm`.

### 6.3 `modules/rabbitmq` (Event Bus)

Responsável por:

- Instâncias/clusters de RabbitMQ (versão padrão definida pelo Bifrost),
- VHosts, users e permissions padrão,
- Policies de DLQ/retries recomendadas,
- Networking e exposição segura (apenas interna, por padrão),
- Export de endpoints/credenciais via outputs (integrados com Vault/Secrets Manager).

### 6.4 `modules/yugabyte` (Distributed DB)

Responsável por:

- Cluster(s) YugabyteDB (YSQL/YCQL),
- Networking, roles e databases padrão,
- Parâmetros mínimos alinhados com os ADRs do Bifrost,
- Outputs para endpoints, databases, usuários, etc.

### 6.5 `modules/cache-dragonfly` (L2 Cache)

Responsável por:

- Instâncias/cluster de Dragonfly (ou cache padrão definido),
- Configuração básica (TTL default, memória, etc.),
- Networking e policies de acesso,
- Integração com observabilidade.

### 6.6 `modules/auth-keycloak`

Responsável por:

- Instância(s) de Keycloak para autenticação humana (console, portais),
- Realms, clients e roles mínimos,
- Configuração de rede e TLS (integração com PKI do Svalinn),
- Outputs relevantes (URLs, realm, client IDs).

### 6.7 `modules/pki-svalinn`

Responsável por:

- Recursos de PKI necessários (Vault, cert-manager, issuers),
- ClusterIssuer/Issuer para certificados mTLS entre serviços,
- Política de renovação/revogação básica,
- Outputs para uso nos demais módulos.

### 6.8 `modules/observability`

Responsável por:

- Stack de observabilidade:
  - Prometheus / Thanos,
  - Possível Loki/Grafana ou equivalente.
- Dashboards mínimos para:
  - Cluster,
  - RabbitMQ,
  - Yugabyte,
  - Cache,
  - Serviços core (Huginn, Yggdrasil, Muninn, etc.).
- Alert rules mínimas (latência, erro, saturação).

### 6.9 `modules/object-storage`

Responsável por:

- MinIO ou S3 compatível para:
  - Topology Maps (Heimdall),
  - Backups,
  - Artefatos de configuração,
- Versioning e criptografia habilitados,
- Policies de acesso por serviço.

### 6.10 `modules/bifrost-service`

Responsável por abstrair recursos padrão de um serviço Bifrost:

- Namespaces Kubernetes,
- ResourceQuotas e LimitRanges,
- ConfigMaps e Secrets (ou referências a external-secrets),
- Filas/exchanges específicas no RabbitMQ,
- Labels e annotations padrão,
- Integração com observabilidade (ServiceMonitors, etc.),
- Dependências declaradas para DB/cache/mensageria (via inputs).

Regra: **serviços não devem criar infra base própria** (bancos, clusters, mensageria). Devem consumir o que foi criado pelos módulos de plataforma.

---

## 7. Ambientes e Stacks

### 7.1 Stacks recomendados

No mínimo:

- `infra/terraform/global/`
- `infra/terraform/platform/`
- `infra/terraform/services/<service>/`

Cada um com seu `backend.tf`.

### 7.2 Arquivos padrão em cada stack

Cada stack deve conter:

- `main.tf`  
  Orquestra módulos e recursos daquele stack.
- `providers.tf`  
  Declara providers e configurações (região, assumable roles, etc.).
- `variables.tf`  
  Declara variáveis com `type`, `description` e, quando possível, `validation`.
- `outputs.tf`  
  Exporta apenas o que precisa ser consumido por outros stacks.
- Arquivos por domínio quando fizer sentido:
  - `network.tf`, `k8s.tf`, `messaging.tf`, `db.tf`, `security.tf`, etc.

---

## 8. Variáveis Padrão de Módulos

Todo módulo deve seguir um conjunto mínimo de variáveis:

```hcl
variable "environment" {
  type        = string
  description = "Environment name (dev, staging, prod, etc.)"
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "bounded_context" {
  type        = string
  description = "Bounded context do Bifrost ao qual este recurso pertence."
}

variable "service_name" {
  type        = string
  description = "Nome do serviço Bifrost (ex.: huginn, yggdrasil, muninn, etc.)."
}

variable "stamp" {
  type        = string
  description = "Identificador de stamp/cell/unidade lógica (quando aplicável)."
  default     = ""
}

variable "owner" {
  type        = string
  description = "Responsável técnico principal pelo recurso/stack."
}

variable "cost_center" {
  type        = string
  description = "Centro de custo associado."
  default     = ""
}

variable "data_classification" {
  type        = string
  description = "Classificação dos dados: Public, Internal, Confidential."
  default     = "Internal"
}
```

---

## 9. Tags e Naming

### 9.1 Tags obrigatórias

Todos os recursos que suportam tags/labels devem receber no mínimo:

```hcl
locals {
  common_tags = {
    Project            = "Bifrost"
    Environment        = var.environment
    BoundedContext     = var.bounded_context
    Service            = var.service_name
    Stamp              = var.stamp
    Owner              = var.owner
    CostCenter         = var.cost_center
    DataClassification = var.data_classification
    ManagedBy          = "terraform"
  }
}
```

Uso:

```hcl
resource "aws_s3_bucket" "example" {
  bucket = "bifrost-${var.service_name}-${var.environment}"

  tags = local.common_tags
}
```

### 9.2 Naming

Recomenda-se o padrão:

```text
bifrost-<bounded-context>-<service>-<env>[-sufixos]
```

Exemplos:

- `bifrost-core-huginn-dev`
- `bifrost-routing-yggdrasil-prod`
- `bifrost-observability-platform-prod`

---

## 10. Segurança

### 10.1 Segredos

Proibido:

- Segredos em `.tf`, `.tfvars` versionado, `README`, etc.

Os segredos devem:

- Ficar em Vault / Secrets Manager / SSM / KMS, etc.
- Ser injetados em runtime (ex.: via External Secrets Operator no K8s).
- Variáveis sensíveis em Terraform devem ser marcadas com `sensitive = true`.

```hcl
variable "db_password" {
  type        = string
  description = "Senha do banco."
  sensitive   = true
}
```

### 10.2 IAM & acesso ao state

- Roles/policies específicas para CI e humanos:
  - CI: permissão de leitura/escrita no bucket/tabela de state e recursos target.
  - Humanos: acesso controlado (pode ser somente leitura do state em muitos casos).
- Buckets de state:
  - Devem ter versionamento habilitado.
  - Devem registrar logs de acesso.

### 10.3 Auditoria

- Versionamento do bucket de state ativado.
- CloudTrail/Logs equivalentes ativados nas contas de infra.
- Mudanças de Terraform devem ser sempre via PR revisado.

---

## 11. Qualidade e CI

### 11.1 Convenções locais

Antes de commitar, deve-se:

```bash
terraform fmt -recursive
terraform validate
tflint            # quando configurado
```

### 11.2 Pipeline CI padrão

Para cada PR que toca em infra Terraform:

1. `terraform fmt -recursive` (falhar se houver diff).
2. `terraform validate`.
3. `tflint` (se habilitado).
4. `terraform plan -out=planfile` (por stack afetado).
5. Publicar o plano como artifact ou comentário no PR.

Em `staging`/`prod`:

- `terraform apply` deve ser feito:
  - Via pipeline,
  - Com plano aprovado,
  - Nunca direto de máquina pessoal em produção.

---

## 12. Checklist para IA (Terraform no Bifrost)

Sempre que a IA for gerar ou ajustar código Terraform para o Bifrost, deve seguir esse checklist:

1. **Estrutura**

   - Usar a estrutura `infra/terraform/global`, `platform`, `services`, `modules`, `envs`.
   - Não criar arquivos soltos fora desse padrão.

2. **Terraform & providers**

   - Incluir `terraform { required_version ... required_providers ... }`.
   - Travar versões de providers com `~>` ou intervalo explícito.

3. **Backend remoto**

   - Usar backend remoto com locking e criptografia.
   - Separar state por stack (`global`, `platform`, `services/<service>`).
   - Não usar workspaces para separar ambientes.

4. **Módulos padrão**

   - Para banco transacional: usar `modules/yugabyte`.
   - Para mensageria/event bus: usar `modules/rabbitmq`.
   - Para cache: usar `modules/cache-dragonfly` (ou cache padrão definido).
   - Para autenticação humana: usar `modules/auth-keycloak`.
   - Para PKI/certificados: usar `modules/pki-svalinn`.
   - Para observabilidade: usar `modules/observability`.
   - Para storage S3-compatível: usar `modules/object-storage`.
   - Para serviços: usar `modules/bifrost-service`.

5. **Tags & variáveis**

   - Sempre declarar `environment`, `bounded_context`, `service_name`, `stamp`, `owner`, `cost_center`, `data_classification`.
   - Aplicar `local.common_tags` em todos os recursos que suportam tags.

6. **Segurança**

   - Nunca colocar segredos diretamente em `.tf` ou `.tfvars` versionado.
   - Marcar variáveis sensíveis com `sensitive = true`.
   - Evitar recursos públicos por padrão (buckets, security groups, etc.).

7. **Qualidade**

   - Garantir que o código passa em:
     - `terraform fmt`,
     - `terraform validate`,
     - `tflint` (quando configurado).

8. **Documentação mínima**
   - Adicionar comentários ou `README.md` por stack explicando:
     - O que é criado,
     - Quais módulos são usados,
     - Variáveis principais.

---

## 13. Exemplo mínimo de stack de serviço Bifrost

```hcl
// services/huginn/main.tf

terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.25"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
  }

  backend "s3" {
    bucket         = "bifrost-terraform-state-dev"
    key            = "services/huginn/terraform.tfstate"
    region         = "sa-east-1"
    dynamodb_table = "bifrost-terraform-locks-dev"
    encrypt        = true
  }
}

provider "aws" {
  region = "sa-east-1"
}

# Providers kubernetes/helm configurados via kubeconfig ou assumable role...

module "huginn_service" {
  source = "../../modules/bifrost-service"

  environment         = var.environment
  bounded_context     = var.bounded_context
  service_name        = "huginn"
  stamp               = var.stamp
  owner               = var.owner
  cost_center         = var.cost_center
  data_classification = var.data_classification

  # Demais parâmetros específicos...
}
```

---

> Este documento deve ser versionado como `golden-template-terraform.md` e servir como referência única para qualquer projeto Terraform do Bifrost.
