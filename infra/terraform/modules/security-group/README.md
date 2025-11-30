# Security Group Module

This module creates a comprehensive set of security groups implementing Zero-Trust networking (Default Deny All).

## Features

- **Default Deny All**: All ingress traffic is denied by default
- **Explicit Allow Rules**: Only specific traffic is allowed
- **Role-Based Security Groups**: Separate groups for ALB, K8s nodes, database, and cache
- **Environment-Specific**: Different rules for dev, staging, and prod

## Security Groups Created

### 1. Default (Deny All)
- Blocks all ingress traffic
- Allows all egress

### 2. ALB (Application Load Balancer)
- Allows HTTP (80) from anywhere
- Allows HTTPS (443) from anywhere
- Used for public-facing load balancers

### 3. K8s Nodes (Kubernetes Workers)
- Allows ALB to K8s NodePort range (30000-32767)
- Allows inter-node communication (all ports/protocols)
- Allows Kubernetes API (6443) from within VPC (if enabled)
- Allows SSH (22) from specific CIDR blocks (if enabled)

### 4. Database (RDS, YugabyteDB)
- Allows PostgreSQL (5432) from K8s nodes
- Allows YugabyteDB replication (5433) within VPC
- Isolates database from direct internet access

### 5. Cache (Redis, ElastiCache)
- Allows Redis (6379) from K8s nodes
- Isolates cache from direct internet access

## Usage

```hcl
module "security_groups" {
  source = "../modules/security-group"

  vpc_id          = module.vpc.vpc_id
  vpc_cidr        = module.vpc.vpc_cidr
  environment     = "dev"
  allow_ssh       = true
  ssh_cidr_blocks = ["203.0.113.0/24"]
  allow_k8s_api   = true
  project_name    = "bifrost"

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
| `vpc_id` | VPC ID | `string` | - | yes |
| `vpc_cidr` | VPC CIDR block | `string` | - | yes |
| `environment` | Environment name | `string` | - | yes |
| `allow_ssh` | Allow SSH access (only for dev/staging) | `bool` | `false` | no |
| `ssh_cidr_blocks` | CIDR blocks allowed for SSH | `list(string)` | `[]` | no |
| `allow_k8s_api` | Allow Kubernetes API access | `bool` | `true` | no |
| `project_name` | Project name for resource naming | `string` | `bifrost` | no |
| `common_tags` | Common tags for all resources | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `default_sg_id` | ID of the default Deny All security group |
| `alb_sg_id` | ID of the ALB security group |
| `k8s_nodes_sg_id` | ID of the Kubernetes nodes security group |
| `database_sg_id` | ID of the database security group |
| `cache_sg_id` | ID of the cache security group |

## Traffic Flow Diagram

```
Internet
  │
  ├─HTTP/HTTPS (80, 443)
  │
  ▼
┌──────────────────┐
│   ALB SG         │
│ (Public)         │
└────────┬─────────┘
         │
         │ NodePort (30000-32767)
         │ Service traffic
         │
         ▼
┌──────────────────────┐
│  K8s Nodes SG        │
│  (Private)           │
└────────┬─────────────┘
         │
    ┌────┼────┐
    │    │    │
    │   Port 5432 (DB)
    │   Port 5433 (Replication)
    │   Port 6379 (Cache)
    │
    ▼    ▼    ▼
┌─────────────────────┐
│ Database SG │ Cache SG
│ (Isolated)  │
└─────────────────────┘
```

## Security Best Practices

1. **Default Deny All**: All security groups start with no ingress rules
2. **Least Privilege**: Only specific ports and protocols are allowed
3. **Source Restriction**: Cross-group rules use security group references (not CIDR)
4. **VPC Isolation**: Inter-VPC traffic is restricted and controlled
5. **Environment Segmentation**: SSH and other debugging features are environment-specific

## Common Use Cases

### Add Custom Application Port

```hcl
resource "aws_security_group_rule" "custom_app" {
  type                     = "ingress"
  from_port                = 8080
  to_port                  = 8080
  protocol                 = "tcp"
  security_group_id        = module.security_groups.k8s_nodes_sg_id
  source_security_group_id = module.security_groups.alb_sg_id
  description              = "Allow custom app traffic from ALB"
}
```

### Allow SSH from Bastion

```hcl
# Assuming you have a bastion security group
resource "aws_security_group_rule" "ssh_from_bastion" {
  type                     = "ingress"
  from_port                = 22
  to_port                  = 22
  protocol                 = "tcp"
  security_group_id        = module.security_groups.k8s_nodes_sg_id
  source_security_group_id = aws_security_group.bastion.id
  description              = "Allow SSH from bastion"
}
```

## Monitoring and Auditing

Monitor security group changes with CloudTrail:

```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=bifrost-k8s-nodes-sg-dev \
  --region us-east-1
```

View VPC Flow Logs for network traffic:

```bash
aws logs tail /aws/vpc/bifrost-dev --follow
```

## Notes

- SSH access should be restricted to specific CIDR blocks in production
- Consider using AWS Systems Manager Session Manager instead of SSH
- Regularly audit security group rules for unnecessary permissions
- Use CloudWatch Events to alert on unauthorized changes
