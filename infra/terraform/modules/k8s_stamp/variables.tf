variable "cluster_name" {
  description = "Nome lógico do cluster/stamp"
  type        = string
}

variable "kubernetes_version" {
  description = "Versão do Kubernetes suportada pelo EKS"
  type        = string
}

variable "vpc_id" {
  description = "ID da VPC onde o cluster será criado"
  type        = string
}

variable "cluster_subnet_ids" {
  description = "Lista de subnets (públicas/privadas) usadas pelo control plane"
  type        = list(string)
}

variable "node_subnet_ids" {
  description = "Lista de subnets privadas usadas pelos node groups"
  type        = list(string)
}

variable "environment" {
  description = "Nome do ambiente (dev, stage, prod)"
  type        = string
}

variable "bounded_context" {
  description = "Bounded context do Bifrost/Sindri"
  type        = string
}

variable "service_name" {
  description = "Nome do serviço ou domínio associado ao Stamp"
  type        = string
}

variable "tags" {
  description = "Tags adicionais para todos os recursos gerados"
  type        = map(string)
  default     = {}
}

variable "cluster_log_types" {
  description = "Lista de logs a habilitar no control plane"
  type        = list(string)
  default     = ["api", "audit", "authenticator"]
}

variable "cluster_endpoint_public_access" {
  description = "Define se o endpoint público do EKS deve ser ativado"
  type        = bool
  default     = false
}

variable "cluster_endpoint_private_access" {
  description = "Define se o endpoint privado deve ser habilitado"
  type        = bool
  default     = true
}

variable "stateless_node_group" {
  description = "Configuração do node group voltado a workloads stateless"
  type = object({
    desired_size   = number
    min_size       = number
    max_size       = number
    instance_types = list(string)
    disk_size      = number
    labels         = map(string)
  })
}

variable "stateful_node_group" {
  description = "Configuração do node group voltado a workloads stateful"
  type = object({
    desired_size   = number
    min_size       = number
    max_size       = number
    instance_types = list(string)
    disk_size      = number
    labels         = map(string)
  })
}

variable "ebs_csi_service_account_namespace" {
  description = "Namespace do service account usado pelo EBS CSI driver"
  type        = string
  default     = "kube-system"
}

variable "ebs_csi_service_account_name" {
  description = "Nome do service account usado pelo EBS CSI driver"
  type        = string
  default     = "ebs-csi-controller-sa"
}

variable "cluster_encryption_kms_key_arn" {
  description = "KMS Key opcional para criptografia de Secrets do EKS"
  type        = string
  default     = null
}

variable "cluster_encryption_resources" {
  description = "Lista de recursos que devem ser criptografados pelo KMS"
  type        = list(string)
  default     = ["secrets"]
}
