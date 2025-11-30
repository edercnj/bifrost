terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Transit Gateway (created in primary region)
resource "aws_ec2_transit_gateway" "main" {
  description                     = "Transit Gateway for ${var.project_name} connecting ${var.primary_region} and ${var.secondary_region}"
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"
  dns_support                     = var.enable_dns_support ? "enable" : "disable"
  vpn_ecn_support                 = "enable"

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-tgw-${var.environment}"
    }
  )
}

# Transit Gateway Route Table (primary)
resource "aws_ec2_transit_gateway_route_table" "primary" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-tgw-rt-primary-${var.environment}"
    }
  )
}

# Transit Gateway Route Table (secondary)
resource "aws_ec2_transit_gateway_route_table" "secondary" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-tgw-rt-secondary-${var.environment}"
    }
  )
}

# VPC Attachment - Primary Region
resource "aws_ec2_transit_gateway_vpc_attachment" "primary" {
  subnet_ids             = var.primary_subnet_ids
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  vpc_id                 = var.primary_vpc_id
  transit_gateway_default_route_table_association = true
  transit_gateway_default_route_table_propagation = true

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-tgw-attachment-primary-${var.environment}"
    }
  )
}

# VPC Attachment - Secondary Region
resource "aws_ec2_transit_gateway_vpc_attachment" "secondary" {
  subnet_ids             = var.secondary_subnet_ids
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  vpc_id                 = var.secondary_vpc_id
  transit_gateway_default_route_table_association = true
  transit_gateway_default_route_table_propagation = true

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-tgw-attachment-secondary-${var.environment}"
    }
  )
}

# Route in primary VPC route table to secondary VPC via TGW
resource "aws_ec2_transit_gateway_route" "primary_to_secondary" {
  destination_cidr_block          = var.secondary_vpc_cidr
  transit_gateway_attachment_id   = aws_ec2_transit_gateway_vpc_attachment.primary.id
  transit_gateway_route_table_id  = aws_ec2_transit_gateway_route_table.primary.id

  depends_on = [
    aws_ec2_transit_gateway_vpc_attachment.primary,
    aws_ec2_transit_gateway_vpc_attachment.secondary
  ]
}

# Route in secondary VPC route table to primary VPC via TGW
resource "aws_ec2_transit_gateway_route" "secondary_to_primary" {
  destination_cidr_block          = var.primary_vpc_cidr
  transit_gateway_attachment_id   = aws_ec2_transit_gateway_vpc_attachment.secondary.id
  transit_gateway_route_table_id  = aws_ec2_transit_gateway_route_table.secondary.id

  depends_on = [
    aws_ec2_transit_gateway_vpc_attachment.primary,
    aws_ec2_transit_gateway_vpc_attachment.secondary
  ]
}

# Associate primary attachment with primary route table
resource "aws_ec2_transit_gateway_route_table_association" "primary" {
  transit_gateway_attachment_id   = aws_ec2_transit_gateway_vpc_attachment.primary.id
  transit_gateway_route_table_id  = aws_ec2_transit_gateway_route_table.primary.id
}

# Associate secondary attachment with secondary route table
resource "aws_ec2_transit_gateway_route_table_association" "secondary" {
  transit_gateway_attachment_id   = aws_ec2_transit_gateway_vpc_attachment.secondary.id
  transit_gateway_route_table_id  = aws_ec2_transit_gateway_route_table.secondary.id
}

# Propagate routes from primary attachment to secondary route table
resource "aws_ec2_transit_gateway_route_table_propagation" "primary_to_secondary_prop" {
  transit_gateway_attachment_id   = aws_ec2_transit_gateway_vpc_attachment.primary.id
  transit_gateway_route_table_id  = aws_ec2_transit_gateway_route_table.secondary.id
}

# Propagate routes from secondary attachment to primary route table
resource "aws_ec2_transit_gateway_route_table_propagation" "secondary_to_primary_prop" {
  transit_gateway_attachment_id   = aws_ec2_transit_gateway_vpc_attachment.secondary.id
  transit_gateway_route_table_id  = aws_ec2_transit_gateway_route_table.primary.id
}
