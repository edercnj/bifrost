terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Note: This module is now part of the VPC module for simplicity
# It is included here for reference and to show the structure
# for decoupling later if needed.

# This is a placeholder module that would work with pre-created
# resources from the VPC module. In the current implementation,
# NAT Gateway is handled directly in the VPC module.

# If you want to manage NAT Gateway separately, you would:
# 1. Create Elastic IPs in the VPC module
# 2. Reference them here
# 3. Create NAT Gateways and route tables

# Example (not used in current setup):
# resource "aws_nat_gateway" "main" {
#   count         = length(var.public_subnet_ids)
#   subnet_id     = var.public_subnet_ids[count.index]
#   allocation_id = var.eip_ids[count.index]
#
#   tags = merge(
#     var.common_tags,
#     {
#       Name = "${var.project_name}-nat-gw-${count.index + 1}-${var.environment}"
#     }
#   )
# }

# Data source to track NAT Gateways in the VPC
data "aws_nat_gateways" "vpc" {
  vpc_id = var.vpc_id

  tags = {
    Project = var.project_name
  }
}
