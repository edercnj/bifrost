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


