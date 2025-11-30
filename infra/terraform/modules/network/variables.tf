variable "cidr_block" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "public_subnets" {
  description = "List of public subnets with AZ and CIDR"
  type = list(object({
    az   = string
    cidr = string
  }))
}

variable "private_subnets" {
  description = "List of private subnets with AZ and CIDR"
  type = list(object({
    az   = string
    cidr = string
  }))
}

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

variable "owner" {
  type        = string
  description = "Owner of the resource"
  default     = "Bifrost Team"
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
