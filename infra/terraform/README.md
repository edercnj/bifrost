# Bifrost Terraform Infrastructure

This directory contains all Infrastructure as Code (IaC) for the Bifrost project using Terraform.

## Directory Structure

```
infra/terraform/
├── modules/              # Reusable Terraform modules
│   ├── vpc/             # VPC with subnets and NAT Gateways
│   ├── security-group/  # Security groups with Zero-Trust approach
│   ├── transit-gateway/ # Multi-region connectivity
│   └── nat-gateway/     # NAT Gateway reference module
│
├── environments/        # Environment-specific configurations
│   ├── dev/            # Development environment
│   ├── staging/        # Staging environment
│   └── prod/           # Production environment
│
├── shared/             # Shared configurations (providers, locals)
├── tests/              # Terraform and infrastructure tests
├── docs/               # Infrastructure documentation
└── README.md           # This file
```

## Quick Start

### Prerequisites

1. **Terraform >= 1.5.0**
   ```bash
   terraform version
   ```

2. **AWS CLI configured**
   ```bash
   aws sts get-caller-identity
   ```

3. **AWS Credentials**
   ```bash
   export AWS_PROFILE=bifrost-dev
   # or
   export AWS_ACCESS_KEY_ID=...
   export AWS_SECRET_ACCESS_KEY=...
   ```

### Initialize and Deploy DEV Environment

```bash
cd infra/terraform/environments/dev

# Initialize Terraform (downloads modules and configures backend)
terraform init

# Validate configuration
terraform validate

# Check format
terraform fmt -recursive -check

# Preview changes
terraform plan -out=tfplan

# Apply changes
terraform apply tfplan
```

### Initialize and Deploy STAGING or PROD

```bash
cd infra/terraform/environments/staging  # or prod
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

## Modules

### VPC Module (`modules/vpc/`)

Creates a VPC with:
- Public subnets (for ALBs)
- Private subnets (for K8s nodes)
- Internet Gateway
- NAT Gateways (one per AZ)
- Route tables with automatic routing

**Usage:**
```hcl
module "vpc" {
  source = "../../modules/vpc"

  region                = "us-east-1"
  vpc_cidr              = "10.1.0.0/16"
  public_subnet_cidrs   = ["10.1.1.0/24", "10.1.2.0/24"]
  private_subnet_cidrs  = ["10.1.10.0/24", "10.1.11.0/24"]
  enable_nat_gateway    = true
  environment           = "dev"
  project_name          = "bifrost"

  common_tags = var.common_tags
}
```

### Security Group Module (`modules/security-group/`)

Creates security groups with Zero-Trust approach (Default Deny All):
- Default (Deny All)
- ALB (HTTP/HTTPS)
- K8s Nodes (NodePort, inter-node, Kubernetes API)
- Database (PostgreSQL, YugabyteDB replication)
- Cache (Redis)

**Usage:**
```hcl
module "security_groups" {
  source = "../../modules/security-group"

  vpc_id              = module.vpc.vpc_id
  vpc_cidr            = module.vpc.vpc_cidr
  environment         = "dev"
  allow_ssh           = true
  ssh_cidr_blocks     = ["203.0.113.0/24"]
  project_name        = "bifrost"

  common_tags = var.common_tags
}
```

### Transit Gateway Module (`modules/transit-gateway/`)

Creates a Transit Gateway for multi-region VPC connectivity:
- Single TGW in primary region
- Attachments for primary and secondary VPCs
- Automatic route propagation
- DNS support enabled

**Usage:**
```hcl
module "transit_gateway" {
  source = "../../modules/transit-gateway"

  primary_region        = "us-east-1"
  secondary_region      = "sa-east-1"
  primary_vpc_id        = module.vpc_primary.vpc_id
  secondary_vpc_id      = module.vpc_secondary.vpc_id
  primary_subnet_ids    = module.vpc_primary.private_subnet_ids
  secondary_subnet_ids  = module.vpc_secondary.private_subnet_ids
  primary_vpc_cidr      = module.vpc_primary.vpc_cidr
  secondary_vpc_cidr    = module.vpc_secondary.vpc_cidr
  environment           = "dev"
  project_name          = "bifrost"

  common_tags = var.common_tags
}
```

## Environments

Each environment (dev, staging, prod) has its own configuration:

### DEV Environment

- **Purpose**: Development and testing
- **Location**: `environments/dev/`
- **Features**:
  - SSH enabled from anywhere (⚠️ only for dev!)
  - Fewer AZs (cost optimization)
  - Minimal tags
  - 30-day log retention

### STAGING Environment

- **Purpose**: Pre-production testing
- **Location**: `environments/staging/`
- **Features**:
  - SSH restricted to specific CIDR (VPN/Bastion)
  - Multi-AZ deployment
  - Same configuration as prod (except non-prod tags)
  - 30-day log retention

### PROD Environment

- **Purpose**: Production workloads
- **Location**: `environments/prod/`
- **Features**:
  - No SSH access (use AWS Systems Manager Session Manager)
  - Full Multi-AZ deployment
  - Enhanced tagging (Criticality, BackupPolicy)
  - 90-day log retention
  - Daily backups

## CIDR Planning

**Bifrost CIDR Blocks:**

| Region | VPC CIDR | Public Subnets | Private Subnets |
|--------|----------|---|---|
| us-east-1 | 10.1.0.0/16 | 10.1.1.0/24, 10.1.2.0/24, 10.1.3.0/24 | 10.1.10.0/24, 10.1.11.0/24, 10.1.12.0/24 |
| sa-east-1 | 10.2.0.0/16 | 10.2.1.0/24, 10.2.2.0/24, 10.2.3.0/24 | 10.2.10.0/24, 10.2.11.0/24, 10.2.12.0/24 |

**Non-overlapping guarantee**: All CIDR blocks are in different /16 networks (10.1.x.x vs 10.2.x.x).

## Common Tasks

### Validate Configuration

```bash
cd infra/terraform/environments/dev
terraform validate
terraform fmt -recursive -check
```

### Format Code

```bash
cd infra/terraform
terraform fmt -recursive
```

### Lint with TFLint

```bash
cd infra/terraform
tflint --init
tflint -f json
```

### Run Security Scan

```bash
checkov -d infra/terraform --framework terraform
```

### View Current State

```bash
terraform state list
terraform state show module.vpc_primary.aws_vpc.main
```

### Destroy Resources

```bash
# Plan destroy
terraform plan -destroy

# Apply destroy
terraform destroy
```

## Troubleshooting

### Module Not Found

```bash
# Re-download modules
terraform get -update
```

### State Lock

If you see a state lock error:

```bash
# Check lock
aws dynamodb scan --table-name bifrost-terraform-lock-dev --region us-east-1

# Force unlock (use with caution!)
terraform force-unlock LOCK_ID
```

### Backend Issues

```bash
# Migrate state back to local
terraform init -migrate-state

# Reconfigure backend
terraform init -reconfigure
```

### VPC Creation Fails

1. Check AWS quotas: `aws service-quotas list-service-quotas --service-code vpc --region us-east-1`
2. Check IAM permissions
3. Check if CIDR blocks are already in use

### Transit Gateway Connection Issues

1. Verify attachments are in `available` state
2. Check route tables have routes for remote CIDR
3. Verify security groups allow inter-region traffic

See `docs/TROUBLESHOOTING.md` for more.

## State Management

### Remote State

State is stored in S3:
- **Bucket**: `bifrost-terraform-state-{env}`
- **Lock Table**: `bifrost-terraform-lock-{env}`
- **Encryption**: AES256

### Local State (Development Only)

For local testing without S3:

```bash
cd environments/dev
terraform init -backend=false
terraform plan
# ⚠️ Never commit local state to Git!
```

## Security Best Practices

1. **Version Lock**: Use `required_version` and `required_providers`
2. **Variables**: Never commit `.tfvars` with secrets
3. **State**: Always use remote state with encryption
4. **IAM**: Use least-privilege IAM roles
5. **Tags**: Apply consistent tags for cost tracking
6. **Drift**: Regularly check for configuration drift

## Monitoring and Observability

### VPC Flow Logs

Enabled in VPC module. View logs:

```bash
aws logs tail /aws/vpc/bifrost-dev --follow
```

### CloudTrail

Audit resource changes:

```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=bifrost-vpc-dev-us-east-1
```

### CloudWatch Metrics

View Transit Gateway metrics:

```bash
aws cloudwatch get-metric-statistics \
  --namespace AWS/TransitGateway \
  --metric-name BytesIn \
  --start-time 2025-11-29T00:00:00Z \
  --end-time 2025-11-29T23:59:59Z \
  --period 3600 \
  --statistics Sum
```

## Testing

### Terraform Tests

```bash
cd infra/terraform
terraform init
terraform validate
```

### Terratest (Go)

```bash
cd tests
go test -v -timeout 30m
```

### Manual Testing

After deployment:

```bash
# Test primary VPC
aws ec2 describe-vpcs --region us-east-1 --vpc-ids vpc-xxxxx

# Test Transit Gateway
aws ec2 describe-transit-gateways --region us-east-1

# Test connectivity (from K8s pod)
kubectl exec -it pod-name -n namespace -- ping 10.2.x.x
```

## CI/CD Integration

Terraform is integrated with GitHub Actions:

- `.github/workflows/terraform-validate.yml` - Validate and lint
- `.github/workflows/terraform-plan.yml` - Plan for PRs
- `.github/workflows/terraform-apply.yml` - Apply on main branch

## Contributing

1. Modify code in your branch
2. Run `terraform validate` and `terraform fmt`
3. Run `terraform plan` to preview changes
4. Commit with descriptive message
5. Create PR and wait for CI/CD approval
6. Merge and auto-deploy

## Documentation

- `docs/ARCHITECTURE.md` - Detailed architecture and topology
- `docs/NETWORKING.md` - Network design and flow
- `docs/TROUBLESHOOTING.md` - Common issues and solutions
- Module READMEs - Specific module documentation

## Support

For issues or questions:

1. Check `docs/TROUBLESHOOTING.md`
2. Review module README
3. Check AWS documentation
4. Open an issue in the repository

## References

- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS VPC Documentation](https://docs.aws.amazon.com/vpc/)
- [AWS Transit Gateway](https://docs.aws.amazon.com/vpc/latest/tgw/)
- [Terraform Best Practices](https://www.terraform.io/language/settings/backends/s3)

---

**Last Updated**: 2025-11-29
**Maintained By**: Platform Team
