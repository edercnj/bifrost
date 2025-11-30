terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Default Security Group (Deny All)
resource "aws_security_group" "default" {
  name        = "${var.project_name}-default-sg-${var.environment}"
  description = "Default Deny All security group for ${var.environment}"
  vpc_id      = var.vpc_id

  # Explicitly deny all ingress (default behavior, but making it explicit)
  # No ingress rules = Deny All

  # Allow all egress by default (can be restricted per environment)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-default-sg-${var.environment}"
    }
  )
}

# ALB Security Group
resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb-sg-${var.environment}"
  description = "Security group for Application Load Balancers"
  vpc_id      = var.vpc_id

  # Allow HTTP from anywhere
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow HTTP from anywhere"
  }

  # Allow HTTPS from anywhere
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow HTTPS from anywhere"
  }

  # Allow all egress
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-alb-sg-${var.environment}"
    }
  )
}

# Kubernetes Nodes Security Group
resource "aws_security_group" "k8s_nodes" {
  name        = "${var.project_name}-k8s-nodes-sg-${var.environment}"
  description = "Security group for Kubernetes worker nodes"
  vpc_id      = var.vpc_id

  # Allow traffic from ALB to node ports
  ingress {
    from_port       = 30000
    to_port         = 32767
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
    description     = "Allow ALB to K8s NodePort range"
  }

  # Allow inter-node communication
  ingress {
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
    description = "Allow inter-node TCP communication within VPC"
  }

  ingress {
    from_port   = 0
    to_port     = 65535
    protocol    = "udp"
    cidr_blocks = [var.vpc_cidr]
    description = "Allow inter-node UDP communication within VPC"
  }

  # Allow Kubernetes API (if enabled)
  dynamic "ingress" {
    for_each = var.allow_k8s_api ? [1] : []
    content {
      from_port   = 6443
      to_port     = 6443
      protocol    = "tcp"
      cidr_blocks = [var.vpc_cidr]
      description = "Allow Kubernetes API access from within VPC"
    }
  }

  # Allow SSH if enabled (for debugging)
  dynamic "ingress" {
    for_each = var.allow_ssh ? [1] : []
    content {
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = var.ssh_cidr_blocks
      description = "Allow SSH access"
    }
  }

  # Allow all egress
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-k8s-nodes-sg-${var.environment}"
    }
  )
}

# Database Security Group
resource "aws_security_group" "database" {
  name        = "${var.project_name}-database-sg-${var.environment}"
  description = "Security group for databases (RDS, YugabyteDB)"
  vpc_id      = var.vpc_id

  # Allow PostgreSQL/YugabyteDB from K8s nodes
  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.k8s_nodes.id]
    description     = "Allow PostgreSQL from K8s nodes"
  }

  # Allow inter-database replication (for YugabyteDB)
  ingress {
    from_port   = 5433
    to_port     = 5433
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
    description = "Allow YugabyteDB replication traffic"
  }

  # Allow all egress
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-database-sg-${var.environment}"
    }
  )
}

# Cache Security Group (for Redis/ElastiCache)
resource "aws_security_group" "cache" {
  name        = "${var.project_name}-cache-sg-${var.environment}"
  description = "Security group for caching systems (Redis, ElastiCache)"
  vpc_id      = var.vpc_id

  # Allow Redis from K8s nodes
  ingress {
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [aws_security_group.k8s_nodes.id]
    description     = "Allow Redis from K8s nodes"
  }

  # Allow all egress
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-cache-sg-${var.environment}"
    }
  )
}

# Allow ALB to communicate with K8s nodes (for health checks and traffic)
resource "aws_security_group_rule" "alb_to_k8s" {
  type                     = "ingress"
  from_port                = 0
  to_port                  = 65535
  protocol                 = "tcp"
  security_group_id        = aws_security_group.k8s_nodes.id
  source_security_group_id = aws_security_group.alb.id
  description              = "Allow ALB to communicate with K8s nodes"
}
