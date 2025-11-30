terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  # Using local backend for LocalStack simulation stability
  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "aws" {
  region                      = "us-east-1"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    ec2      = "http://localhost:4566"
    sts      = "http://localhost:4566"
    iam      = "http://localhost:4566"
    route53  = "http://localhost:4566"
    s3       = "http://localhost:4566"
    dynamodb = "http://localhost:4566"
  }
}

provider "aws" {
  region                      = "us-east-1"
  alias                       = "use1"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    ec2      = "http://localhost:4566"
    sts      = "http://localhost:4566"
    iam      = "http://localhost:4566"
    route53  = "http://localhost:4566"
    s3       = "http://localhost:4566"
    dynamodb = "http://localhost:4566"
  }
}

provider "aws" {
  region                      = "sa-east-1"
  alias                       = "sae1"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    ec2      = "http://localhost:4566"
    sts      = "http://localhost:4566"
    iam      = "http://localhost:4566"
    route53  = "http://localhost:4566"
    s3       = "http://localhost:4566"
    dynamodb = "http://localhost:4566"
  }
}

module "network_use1" {
  source = "../../modules/network"
  providers = {
    aws = aws.use1
  }

  cidr_block      = "10.1.0.0/16"
  environment     = var.environment
  bounded_context = "Sindri"
  service_name    = "VPC-Primary"

  public_subnets = [
    { az = "us-east-1a", cidr = "10.1.0.0/24" },
    { az = "us-east-1b", cidr = "10.1.1.0/24" }
  ]

  private_subnets = [
    { az = "us-east-1a", cidr = "10.1.10.0/24" },
    { az = "us-east-1b", cidr = "10.1.11.0/24" }
  ]
}

module "network_sae1" {
  source = "../../modules/network"
  providers = {
    aws = aws.sae1
  }

  cidr_block      = "10.2.0.0/16"
  environment     = var.environment
  bounded_context = "Sindri"
  service_name    = "VPC-Secondary"

  public_subnets = [
    { az = "sa-east-1a", cidr = "10.2.0.0/24" },
    { az = "sa-east-1b", cidr = "10.2.1.0/24" }
  ]

  private_subnets = [
    { az = "sa-east-1a", cidr = "10.2.10.0/24" },
    { az = "sa-east-1b", cidr = "10.2.11.0/24" }
  ]
}

# TGW and Peering (Simplified for brevity, but ensuring logic)
resource "aws_ec2_transit_gateway" "use1" {
  provider = aws.use1
  tags     = { Name = "tgw-use1" }
}

resource "aws_ec2_transit_gateway" "sae1" {
  provider = aws.sae1
  tags     = { Name = "tgw-sae1" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "use1" {
  provider           = aws.use1
  subnet_ids         = module.network_use1.private_subnet_ids
  transit_gateway_id = aws_ec2_transit_gateway.use1.id
  vpc_id             = module.network_use1.vpc_id
}

resource "aws_ec2_transit_gateway_vpc_attachment" "sae1" {
  provider           = aws.sae1
  subnet_ids         = module.network_sae1.private_subnet_ids
  transit_gateway_id = aws_ec2_transit_gateway.sae1.id
  vpc_id             = module.network_sae1.vpc_id
}

resource "aws_ec2_transit_gateway_peering_attachment" "peering" {
  provider                = aws.use1
  peer_account_id         = aws_ec2_transit_gateway.sae1.owner_id
  peer_region             = "sa-east-1"
  peer_transit_gateway_id = aws_ec2_transit_gateway.sae1.id
  transit_gateway_id      = aws_ec2_transit_gateway.use1.id
}

resource "aws_ec2_transit_gateway_peering_attachment_accepter" "peering" {
  provider                      = aws.sae1
  transit_gateway_attachment_id = aws_ec2_transit_gateway_peering_attachment.peering.id
}

# Routes
resource "aws_ec2_transit_gateway_route" "use1_to_sae1" {
  provider                       = aws.use1
  destination_cidr_block         = "10.2.0.0/16"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.peering.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway.use1.association_default_route_table_id
}

resource "aws_ec2_transit_gateway_route" "sae1_to_use1" {
  provider                       = aws.sae1
  destination_cidr_block         = "10.1.0.0/16"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.peering.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway.sae1.association_default_route_table_id
}
