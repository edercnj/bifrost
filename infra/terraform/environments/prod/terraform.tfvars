environment = "prod"
project_name = "bifrost"

# Primary Region (us-east-1)
primary_region = "us-east-1"
primary_vpc_cidr = "10.1.0.0/16"
primary_public_subnet_cidrs = ["10.1.1.0/24", "10.1.2.0/24", "10.1.3.0/24"]
primary_private_subnet_cidrs = ["10.1.10.0/24", "10.1.11.0/24", "10.1.12.0/24"]

# Secondary Region (sa-east-1)
secondary_region = "sa-east-1"
secondary_vpc_cidr = "10.2.0.0/16"
secondary_public_subnet_cidrs = ["10.2.1.0/24", "10.2.2.0/24", "10.2.3.0/24"]
secondary_private_subnet_cidrs = ["10.2.10.0/24", "10.2.11.0/24", "10.2.12.0/24"]

# Security
allow_ssh_dev = false
ssh_cidr_blocks = []

# Tags
common_tags = {
  Environment = "prod"
  Project     = "bifrost"
  ManagedBy   = "Terraform"
  CostCenter  = "operations"
  Owner       = "platform-team"
  CreatedAt   = "2025-11-29"
  BackupPolicy = "daily"
  Criticality = "high"
}
