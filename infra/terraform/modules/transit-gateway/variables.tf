variable "primary_region" {
  description = "Primary region for Transit Gateway"
  type        = string
  default     = "us-east-1"
}

variable "secondary_region" {
  description = "Secondary region for attachment"
  type        = string
  default     = "sa-east-1"
}

variable "primary_vpc_id" {
  description = "VPC ID in primary region"
  type        = string
}

variable "secondary_vpc_id" {
  description = "VPC ID in secondary region"
  type        = string
}

variable "primary_subnet_ids" {
  description = "Subnet IDs in primary region for TGW attachment (private subnets recommended)"
  type        = list(string)
}

variable "secondary_subnet_ids" {
  description = "Subnet IDs in secondary region for TGW attachment (private subnets recommended)"
  type        = list(string)
}

variable "primary_vpc_cidr" {
  description = "CIDR of primary VPC"
  type        = string
}

variable "secondary_vpc_cidr" {
  description = "CIDR of secondary VPC"
  type        = string
}

variable "enable_dns_support" {
  description = "Enable DNS support over Transit Gateway"
  type        = bool
  default     = true
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "bifrost"
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "common_tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
