variable "environment" {
  description = "Environment name"
  type        = string
}

variable "project_name" {
  description = "Project name"
  type        = string
}

variable "primary_region" {
  description = "Primary AWS region"
  type        = string
}

variable "secondary_region" {
  description = "Secondary AWS region"
  type        = string
}

variable "primary_vpc_cidr" {
  description = "CIDR block for primary VPC"
  type        = string
}

variable "secondary_vpc_cidr" {
  description = "CIDR block for secondary VPC"
  type        = string
}

variable "primary_public_subnet_cidrs" {
  description = "Public subnet CIDRs in primary region"
  type        = list(string)
}

variable "primary_private_subnet_cidrs" {
  description = "Private subnet CIDRs in primary region"
  type        = list(string)
}

variable "secondary_public_subnet_cidrs" {
  description = "Public subnet CIDRs in secondary region"
  type        = list(string)
}

variable "secondary_private_subnet_cidrs" {
  description = "Private subnet CIDRs in secondary region"
  type        = list(string)
}

variable "allow_ssh_dev" {
  description = "Allow SSH access"
  type        = bool
  default     = false
}

variable "ssh_cidr_blocks" {
  description = "CIDR blocks for SSH access"
  type        = list(string)
  default     = []
}

variable "common_tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default     = {}
}
