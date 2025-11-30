terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  required_version = ">= 1.5.0"

  backend "s3" {
    bucket         = "bifrost-terraform-state-dev"
    key            = "vpc/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "bifrost-terraform-lock-dev"
  }
}

provider "aws" {
  region = var.primary_region

  default_tags {
    tags = local.common_tags
  }
}

provider "aws" {
  alias  = "secondary"
  region = var.secondary_region

  default_tags {
    tags = local.common_tags
  }
}

locals {
  common_tags = merge(
    var.common_tags,
    {
      Environment = var.environment
      Terraform   = true
      CreatedBy   = "Terraform"
    }
  )
}

# ========================================
# VPC Primária (us-east-1)
# ========================================
module "vpc_primary" {
  source = "../../modules/vpc"

  region                = var.primary_region
  vpc_cidr              = var.primary_vpc_cidr
  public_subnet_cidrs   = var.primary_public_subnet_cidrs
  private_subnet_cidrs  = var.primary_private_subnet_cidrs
  enable_nat_gateway    = true
  environment           = var.environment
  project_name          = var.project_name
  common_tags           = local.common_tags
}

# ========================================
# VPC Secundária (sa-east-1)
# ========================================
module "vpc_secondary" {
  source    = "../../modules/vpc"
  providers = { aws = aws.secondary }

  region                = var.secondary_region
  vpc_cidr              = var.secondary_vpc_cidr
  public_subnet_cidrs   = var.secondary_public_subnet_cidrs
  private_subnet_cidrs  = var.secondary_private_subnet_cidrs
  enable_nat_gateway    = true
  environment           = var.environment
  project_name          = var.project_name
  common_tags           = local.common_tags
}

# ========================================
# Security Groups - Primary
# ========================================
module "sg_primary" {
  source = "../../modules/security-group"

  vpc_id              = module.vpc_primary.vpc_id
  vpc_cidr            = module.vpc_primary.vpc_cidr
  environment         = var.environment
  allow_ssh           = var.allow_ssh_dev
  ssh_cidr_blocks     = var.ssh_cidr_blocks
  allow_k8s_api       = true
  project_name        = var.project_name
  common_tags         = local.common_tags
}

# ========================================
# Security Groups - Secondary
# ========================================
module "sg_secondary" {
  source    = "../../modules/security-group"
  providers = { aws = aws.secondary }

  vpc_id              = module.vpc_secondary.vpc_id
  vpc_cidr            = module.vpc_secondary.vpc_cidr
  environment         = var.environment
  allow_ssh           = var.allow_ssh_dev
  ssh_cidr_blocks     = var.ssh_cidr_blocks
  allow_k8s_api       = true
  project_name        = var.project_name
  common_tags         = local.common_tags
}

# ========================================
# Transit Gateway (gerenciado em us-east-1)
# ========================================
module "transit_gateway" {
  source = "../../modules/transit-gateway"

  primary_region          = var.primary_region
  secondary_region        = var.secondary_region
  primary_vpc_id          = module.vpc_primary.vpc_id
  secondary_vpc_id        = module.vpc_secondary.vpc_id
  primary_subnet_ids      = module.vpc_primary.private_subnet_ids
  secondary_subnet_ids    = module.vpc_secondary.private_subnet_ids
  primary_vpc_cidr        = module.vpc_primary.vpc_cidr
  secondary_vpc_cidr      = module.vpc_secondary.vpc_cidr
  enable_dns_support      = true
  environment             = var.environment
  project_name            = var.project_name
  common_tags             = local.common_tags
}

# ========================================
# Add Transit Gateway routes to private subnets
# ========================================
resource "aws_route" "primary_to_secondary" {
  count                  = length(module.vpc_primary.private_route_table_ids)
  route_table_id         = module.vpc_primary.private_route_table_ids[count.index]
  destination_cidr_block = var.secondary_vpc_cidr
  transit_gateway_id     = module.transit_gateway.transit_gateway_id
}

resource "aws_route" "secondary_to_primary" {
  count                  = length(module.vpc_secondary.private_route_table_ids)
  provider               = aws.secondary
  route_table_id         = module.vpc_secondary.private_route_table_ids[count.index]
  destination_cidr_block = var.primary_vpc_cidr
  transit_gateway_id     = module.transit_gateway.transit_gateway_id
}

# ========================================
# Cross-Region Security Group Rules for inter-VPC communication
# ========================================

# Allow primary nodes to reach secondary database
resource "aws_security_group_rule" "primary_to_secondary_db" {
  type              = "ingress"
  from_port         = 5432
  to_port           = 5433
  protocol          = "tcp"
  security_group_id = module.sg_secondary.database_sg_id
  cidr_blocks       = [var.primary_vpc_cidr]
  description       = "Allow YugabyteDB replication from primary region"
}

# Allow secondary nodes to reach primary database
resource "aws_security_group_rule" "secondary_to_primary_db" {
  provider          = aws.secondary
  type              = "ingress"
  from_port         = 5432
  to_port           = 5433
  protocol          = "tcp"
  security_group_id = module.sg_primary.database_sg_id
  cidr_blocks       = [var.secondary_vpc_cidr]
  description       = "Allow YugabyteDB replication from secondary region"
}
