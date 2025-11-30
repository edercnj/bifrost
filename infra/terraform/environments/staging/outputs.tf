# ========================================
# VPC Outputs - Primary
# ========================================
output "vpc_primary_id" {
  description = "ID of the primary VPC"
  value       = module.vpc_primary.vpc_id
}

output "vpc_primary_cidr" {
  description = "CIDR block of the primary VPC"
  value       = module.vpc_primary.vpc_cidr
}

output "vpc_primary_public_subnet_ids" {
  description = "IDs of public subnets in primary region"
  value       = module.vpc_primary.public_subnet_ids
}

output "vpc_primary_private_subnet_ids" {
  description = "IDs of private subnets in primary region"
  value       = module.vpc_primary.private_subnet_ids
}

output "vpc_primary_nat_eips" {
  description = "Elastic IPs of NAT Gateways in primary region"
  value       = module.vpc_primary.nat_gateway_eips
}

# ========================================
# VPC Outputs - Secondary
# ========================================
output "vpc_secondary_id" {
  description = "ID of the secondary VPC"
  value       = module.vpc_secondary.vpc_id
}

output "vpc_secondary_cidr" {
  description = "CIDR block of the secondary VPC"
  value       = module.vpc_secondary.vpc_cidr
}

output "vpc_secondary_public_subnet_ids" {
  description = "IDs of public subnets in secondary region"
  value       = module.vpc_secondary.public_subnet_ids
}

output "vpc_secondary_private_subnet_ids" {
  description = "IDs of private subnets in secondary region"
  value       = module.vpc_secondary.private_subnet_ids
}

output "vpc_secondary_nat_eips" {
  description = "Elastic IPs of NAT Gateways in secondary region"
  value       = module.vpc_secondary.nat_gateway_eips
}

# ========================================
# Security Group Outputs - Primary
# ========================================
output "sg_primary_default_id" {
  description = "ID of default Deny All security group in primary region"
  value       = module.sg_primary.default_sg_id
}

output "sg_primary_alb_id" {
  description = "ID of ALB security group in primary region"
  value       = module.sg_primary.alb_sg_id
}

output "sg_primary_k8s_nodes_id" {
  description = "ID of K8s nodes security group in primary region"
  value       = module.sg_primary.k8s_nodes_sg_id
}

output "sg_primary_database_id" {
  description = "ID of database security group in primary region"
  value       = module.sg_primary.database_sg_id
}

output "sg_primary_cache_id" {
  description = "ID of cache security group in primary region"
  value       = module.sg_primary.cache_sg_id
}

# ========================================
# Security Group Outputs - Secondary
# ========================================
output "sg_secondary_default_id" {
  description = "ID of default Deny All security group in secondary region"
  value       = module.sg_secondary.default_sg_id
}

output "sg_secondary_alb_id" {
  description = "ID of ALB security group in secondary region"
  value       = module.sg_secondary.alb_sg_id
}

output "sg_secondary_k8s_nodes_id" {
  description = "ID of K8s nodes security group in secondary region"
  value       = module.sg_secondary.k8s_nodes_sg_id
}

output "sg_secondary_database_id" {
  description = "ID of database security group in secondary region"
  value       = module.sg_secondary.database_sg_id
}

output "sg_secondary_cache_id" {
  description = "ID of cache security group in secondary region"
  value       = module.sg_secondary.cache_sg_id
}

# ========================================
# Transit Gateway Outputs
# ========================================
output "transit_gateway_id" {
  description = "ID of the Transit Gateway"
  value       = module.transit_gateway.transit_gateway_id
}

output "tgw_primary_attachment_id" {
  description = "ID of Transit Gateway attachment in primary region"
  value       = module.transit_gateway.tgw_primary_attachment_id
}

output "tgw_secondary_attachment_id" {
  description = "ID of Transit Gateway attachment in secondary region"
  value       = module.transit_gateway.tgw_secondary_attachment_id
}

output "tgw_arn" {
  description = "ARN of the Transit Gateway"
  value       = module.transit_gateway.tgw_arn
}

# ========================================
# Summary
# ========================================
output "deployment_summary" {
  description = "Summary of deployed resources"
  value = {
    environment              = var.environment
    primary_region           = var.primary_region
    secondary_region         = var.secondary_region
    primary_vpc_cidr         = var.primary_vpc_cidr
    secondary_vpc_cidr       = var.secondary_vpc_cidr
    transit_gateway_enabled  = true
    nat_gateways_enabled     = true
    multi_az_deployment      = true
  }
}
