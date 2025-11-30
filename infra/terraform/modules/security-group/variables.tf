variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "allow_ssh" {
  description = "Allow SSH access (only for dev/staging)"
  type        = bool
  default     = false
}

variable "ssh_cidr_blocks" {
  description = "CIDR blocks allowed for SSH"
  type        = list(string)
  default     = []
}

variable "allow_k8s_api" {
  description = "Allow Kubernetes API access"
  type        = bool
  default     = true
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "bifrost"
}

variable "common_tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
