terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  common_tags = {
    Project     = "Bifrost"
    Environment = var.environment
    Owner       = var.owner
  }

  use_localstack = !var.enable_k8s_stamp

  stamp_node_groups = {
    stateless = {
      desired_size   = 3
      min_size       = 3
      max_size       = 6
      instance_types = ["m6i.large", "m6a.large"]
      disk_size      = 50
      labels = {
        pool     = "stateless"
        topology = "spot"
      }
    }

    stateful = {
      desired_size   = 2
      min_size       = 2
      max_size       = 4
      instance_types = ["m6i.xlarge"]
      disk_size      = 200
      labels = {
        pool     = "stateful"
        topology = "ondemand"
      }
    }
  }
}



provider "aws" {
  region                      = "us-east-1"
  alias                       = "use1"
  skip_credentials_validation = local.use_localstack
  skip_metadata_api_check     = local.use_localstack
  skip_requesting_account_id  = local.use_localstack
  s3_use_path_style           = local.use_localstack

  dynamic "endpoints" {
    for_each = local.use_localstack ? [1] : []

    content {
      ec2      = var.localstack_endpoint
      sts      = var.localstack_endpoint
      iam      = var.localstack_endpoint
      route53  = var.localstack_endpoint
      s3       = var.localstack_endpoint
      dynamodb = var.localstack_endpoint
    }
  }
}

provider "aws" {
  region                      = "sa-east-1"
  alias                       = "sae1"
  skip_credentials_validation = local.use_localstack
  skip_metadata_api_check     = local.use_localstack
  skip_requesting_account_id  = local.use_localstack
  s3_use_path_style           = local.use_localstack

  dynamic "endpoints" {
    for_each = local.use_localstack ? [1] : []

    content {
      ec2      = var.localstack_endpoint
      sts      = var.localstack_endpoint
      iam      = var.localstack_endpoint
      route53  = var.localstack_endpoint
      s3       = var.localstack_endpoint
      dynamodb = var.localstack_endpoint
    }
  }
}

data "aws_caller_identity" "current" {
  provider = aws.use1
}

module "network_use1" {

  source = "../../modules/network"

  providers = {

    aws = aws.use1

  }



  cidr_block = "10.1.0.0/16"

  environment = var.environment

  bounded_context = var.bounded_context

  service_name = "VPC-Primary"

  tags = local.common_tags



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



  cidr_block = "10.2.0.0/16"

  environment = var.environment

  bounded_context = var.bounded_context

  service_name = "VPC-Secondary"

  tags = local.common_tags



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
  provider                        = aws.use1
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"
  tags                            = merge(local.common_tags, { Name = "tgw-use1" })
}

resource "aws_ec2_transit_gateway" "sae1" {
  provider                        = aws.sae1
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"
  tags                            = merge(local.common_tags, { Name = "tgw-sae1" })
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


data "aws_iam_policy_document" "kms_use1" {
  statement {
    sid    = "AllowRootAccount"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }

    actions   = ["kms:*"]
    resources = ["*"]
  }

  statement {
    sid    = "AllowEKSService"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }

    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:DescribeKey",
      "kms:CreateGrant"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["eks.us-east-1.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "kms_sae1" {
  statement {
    sid    = "AllowRootAccount"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }

    actions   = ["kms:*"]
    resources = ["*"]
  }

  statement {
    sid    = "AllowEKSService"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }

    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:DescribeKey",
      "kms:CreateGrant"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["eks.sa-east-1.amazonaws.com"]
    }
  }
}

resource "aws_kms_key" "stamp_use1" {
  count                   = var.enable_k8s_stamp ? 1 : 0
  provider                = aws.use1
  description             = "Bifrost Stamp use1 secrets encryption"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_use1.json

  tags = merge(local.common_tags, {
    Name = "bifrost-stamp-use1-kms"
  })
}

resource "aws_kms_key" "stamp_sae1" {
  count                   = var.enable_k8s_stamp ? 1 : 0
  provider                = aws.sae1
  description             = "Bifrost Stamp sae1 secrets encryption"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_sae1.json

  tags = merge(local.common_tags, {
    Name = "bifrost-stamp-sae1-kms"
  })
}

module "stamp_use1" {
  count  = var.enable_k8s_stamp ? 1 : 0
  source = "../../modules/k8s_stamp"

  providers = {
    aws = aws.use1
  }

  cluster_name                   = "bifrost-stamp-use1"
  kubernetes_version             = var.kubernetes_version
  vpc_id                         = module.network_use1.vpc_id
  cluster_subnet_ids             = module.network_use1.private_subnet_ids
  node_subnet_ids                = module.network_use1.private_subnet_ids
  environment                    = var.environment
  bounded_context                = var.bounded_context
  service_name                   = "Stamp-Primary"
  tags                           = local.common_tags
  stateless_node_group           = local.stamp_node_groups.stateless
  stateful_node_group            = local.stamp_node_groups.stateful
  cluster_encryption_kms_key_arn = var.enable_k8s_stamp ? aws_kms_key.stamp_use1[0].arn : null
}

module "stamp_sae1" {
  count  = var.enable_k8s_stamp ? 1 : 0
  source = "../../modules/k8s_stamp"

  providers = {
    aws = aws.sae1
  }

  cluster_name                   = "bifrost-stamp-sae1"
  kubernetes_version             = var.kubernetes_version
  vpc_id                         = module.network_sae1.vpc_id
  cluster_subnet_ids             = module.network_sae1.private_subnet_ids
  node_subnet_ids                = module.network_sae1.private_subnet_ids
  environment                    = var.environment
  bounded_context                = var.bounded_context
  service_name                   = "Stamp-Secondary"
  tags                           = local.common_tags
  stateless_node_group           = local.stamp_node_groups.stateless
  stateful_node_group            = local.stamp_node_groups.stateful
  cluster_encryption_kms_key_arn = var.enable_k8s_stamp ? aws_kms_key.stamp_sae1[0].arn : null
}
