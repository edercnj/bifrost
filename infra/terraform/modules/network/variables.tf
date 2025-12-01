variable "environment" {
  description = "Nome do ambiente (ex.: dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "bounded_context" {
  description = "Contexto lógico atendido por esta rede"
  type        = string
  default     = "bifrost"
}

variable "service_name" {
  description = "Serviço que consome esta rede"
  type        = string
  default     = "network"
}
