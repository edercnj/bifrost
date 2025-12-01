variable "environment" {
  type    = string
  default = "dev"
}

variable "localstack_endpoint" {
  type        = string
  description = "Endpoint for LocalStack services"
  default     = "http://localhost:4566"
}

variable "bounded_context" {
  type        = string
  description = "Bifrost bounded context"
  default     = "Sindri"
}

variable "service_name" {
  type        = string
  description = "Bifrost service name"
  default     = "VPC"
}

variable "owner" {
  type        = string
  description = "Owner of the resource"
  default     = "Bifrost Team"
}

variable "enable_k8s_stamp" {
  type        = bool
  description = "Controla a criação do cluster EKS (desabilitado para LocalStack)"
  default     = false
}

variable "kubernetes_version" {
  type        = string
  description = "Versão do Kubernetes utilizada nos Stamps"
  default     = "1.29"
}
