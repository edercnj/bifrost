variable "environment" {
  description = "Nome do ambiente (ex.: dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "bounded_context" {
  description = "Contexto lógico que receberá o Stamp"
  type        = string
  default     = "bifrost"
}

variable "service_name" {
  description = "Serviço associado ao cluster"
  type        = string
  default     = "k8s_stamp"
}
