locals {
  common_tags = merge({
    Project               = "Bifrost"
    BifrostBoundedContext = var.bounded_context
    BifrostService        = var.service_name
    Environment           = var.environment
    Owner                 = var.owner
  }, var.tags)
}

resource "aws_vpc" "main" {
  cidr_block           = var.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "bifrost-vpc-${var.environment}"
  })
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "bifrost-igw-${var.environment}"
  })
}

resource "aws_subnet" "public" {
  count = length(var.public_subnets)

  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnets[count.index].cidr
  availability_zone       = var.public_subnets[count.index].az
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "bifrost-public-subnet-${var.environment}-${count.index}"
    Tier = "Public"
  })
}

resource "aws_subnet" "private" {
  count = length(var.private_subnets)

  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnets[count.index].cidr
  availability_zone = var.private_subnets[count.index].az

  tags = merge(local.common_tags, {
    Name = "bifrost-private-subnet-${var.environment}-${count.index}"
    Tier = "Private"
  })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "bifrost-public-rt-${var.environment}"
  })
}

resource "aws_route" "public_internet" {
  count                  = 1 // Only one IGW per VPC, so one public route
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public" {
  count = length(var.public_subnets)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# NAT Gateway per AZ (assuming 1:1 mapping between public subnets and AZs for NAT placement)
resource "aws_eip" "nat" {
  count  = length(var.public_subnets)
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "bifrost-nat-eip-${var.environment}-${count.index}"
  })
}

resource "aws_nat_gateway" "main" {
  count = length(var.public_subnets)

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = merge(local.common_tags, {
    Name = "bifrost-nat-gw-${var.environment}-${count.index}"
  })

  depends_on = [aws_internet_gateway.main]
}

# Private Route Tables (one per AZ/NAT)
resource "aws_route_table" "private" {
  count = length(var.private_subnets)

  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "bifrost-private-rt-${var.environment}-${count.index}"
  })
}

resource "aws_route" "private_nat" {
  count = length(var.private_subnets)

  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[count.index].id
}

resource "aws_route_table_association" "private" {
  count = length(var.private_subnets)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# Default Security Group - Deny All
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id
  # No ingress/egress rules = deny all

  tags = merge(local.common_tags, {
    Name = "bifrost-default-sg-deny-all-${var.environment}"
  })
}
