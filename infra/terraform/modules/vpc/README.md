# VPC Module

This module creates an isolated AWS VPC with public and private subnets across multiple availability zones.

## Features

- VPC with configurable CIDR block
- Public subnets with Internet Gateway access
- Private subnets with NAT Gateway for outbound internet access
- Multi-AZ deployment for high availability
- Automatic subnet distribution across availability zones
- Route tables configured for public and private subnets

## Usage

```hcl
module "vpc" {
  source = "../modules/vpc"

  region                = "us-east-1"
  vpc_cidr              = "10.1.0.0/16"
  public_subnet_cidrs   = ["10.1.1.0/24", "10.1.2.0/24", "10.1.3.0/24"]
  private_subnet_cidrs  = ["10.1.10.0/24", "10.1.11.0/24", "10.1.12.0/24"]
  enable_nat_gateway    = true
  environment           = "dev"
  project_name          = "bifrost"

  common_tags = {
    Environment = "dev"
    Project     = "bifrost"
    ManagedBy   = "Terraform"
  }
}
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|----------|
| `region` | AWS region | `string` | - | yes |
| `vpc_cidr` | CIDR block for VPC (must be valid and non-overlapping) | `string` | - | yes |
| `public_subnet_cidrs` | List of CIDR blocks for public subnets | `list(string)` | - | yes |
| `private_subnet_cidrs` | List of CIDR blocks for private subnets | `list(string)` | - | yes |
| `enable_nat_gateway` | Enable NAT Gateway for private subnet egress | `bool` | `true` | no |
| `environment` | Environment name (dev, staging, prod) | `string` | - | yes |
| `project_name` | Project name for resource naming | `string` | `bifrost` | no |
| `common_tags` | Common tags for all resources | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `vpc_id` | ID of the VPC |
| `vpc_cidr` | CIDR block of the VPC |
| `public_subnet_ids` | List of public subnet IDs |
| `public_subnet_cidrs` | List of public subnet CIDR blocks |
| `private_subnet_ids` | List of private subnet IDs |
| `private_subnet_cidrs` | List of private subnet CIDR blocks |
| `nat_gateway_ids` | List of NAT Gateway IDs |
| `nat_gateway_eips` | List of Elastic IPs for NAT Gateways |
| `igw_id` | Internet Gateway ID |
| `private_route_table_ids` | List of private route table IDs |
| `public_route_table_id` | Public route table ID |
| `availability_zones` | List of availability zones used |

## Architecture

```
┌─────────────────────────────────────────────────┐
│              VPC (10.x.0.0/16)                   │
│                                                  │
│  ┌────────────┐  ┌────────────┐  ┌────────────┐ │
│  │   AZ-1     │  │   AZ-2     │  │   AZ-3     │ │
│  │            │  │            │  │            │ │
│  │ ┌────────┐ │  │ ┌────────┐ │  │ ┌────────┐ │ │
│  │ │ Public │ │  │ │ Public │ │  │ │ Public │ │ │
│  │ │Subnet  │ │  │ │Subnet  │ │  │ │Subnet  │ │ │
│  │ │(ALB)   │ │  │ │(ALB)   │ │  │ │(ALB)   │ │ │
│  │ └────┬───┘ │  │ └────┬───┘ │  │ └────┬───┘ │ │
│  │      │     │  │      │     │  │      │     │ │
│  │   ┌──▼──┐  │  │   ┌──▼──┐  │  │   ┌──▼──┐  │ │
│  │   │ NAT │  │  │   │ NAT │  │  │   │ NAT │  │ │
│  │   │ GW  │  │  │   │ GW  │  │  │   │ GW  │  │ │
│  │   └─────┘  │  │   └─────┘  │  │   └─────┘  │ │
│  │            │  │            │  │            │ │
│  │ ┌────────┐ │  │ ┌────────┐ │  │ ┌────────┐ │ │
│  │ │Private │ │  │ │Private │ │  │ │Private │ │ │
│  │ │Subnet  │ │  │ │Subnet  │ │  │ │Subnet  │ │ │
│  │ │(K8s)   │ │  │ │(K8s)   │ │  │ │(K8s)   │ │ │
│  │ └────────┘ │  │ └────────┘ │  │ └────────┘ │ │
│  └────────────┘  └────────────┘  └────────────┘ │
│                                                  │
│              Internet Gateway (IGW)              │
│                      │                           │
└──────────────────────┼───────────────────────────┘
                       │
                   Internet
```

## CIDR Planning

The module automatically distributes subnets across available AZs in the region.

### Recommended CIDR Blocks (for Bifrost)

| Region | VPC CIDR | Public Subnets | Private Subnets |
|--------|----------|---|---|
| us-east-1 | 10.1.0.0/16 | 10.1.1.0/24, 10.1.2.0/24, 10.1.3.0/24 | 10.1.10.0/24, 10.1.11.0/24, 10.1.12.0/24 |
| sa-east-1 | 10.2.0.0/16 | 10.2.1.0/24, 10.2.2.0/24, 10.2.3.0/24 | 10.2.10.0/24, 10.2.11.0/24, 10.2.12.0/24 |

## Notes

- NAT Gateways are created one per public subnet (per AZ) for high availability
- Public subnets automatically assign public IPs to launched instances
- Private subnets route egress traffic through NAT Gateways
- Ensure CIDR blocks do not overlap with other VPCs (especially for Transit Gateway peering)

## Dependencies

- AWS Provider >= 5.0
- Terraform >= 1.5.0
