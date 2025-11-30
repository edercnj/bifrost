variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs for NAT Gateway placement (one per AZ)"
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Private subnet IDs to attach NAT Gateway routes"
  type        = list(string)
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
