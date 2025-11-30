# NAT Gateway Module

This module provides NAT Gateway functionality for private subnet egress. Currently, NAT Gateways are created and managed directly within the VPC module for simplicity.

## Note

In the current Bifrost implementation, NAT Gateway creation is handled by the **VPC module** (`../vpc/`) to maintain consistency and reduce module complexity. This module serves as a reference implementation for cases where you might want to manage NAT Gateways independently.

## Architecture

NAT Gateways enable private subnets to communicate with the internet while remaining isolated from inbound internet traffic.

```
┌───────────────────────────────┐
│        VPC (10.x.0.0/16)       │
│                               │
│  ┌──────────────────────────┐ │
│  │  Public Subnet (AZ-1)    │ │
│  │  ┌────────────────────┐  │ │
│  │  │  NAT Gateway 1     │  │ │
│  │  │  (EIP: 1.2.3.4)    │  │ │
│  │  └────────────────────┘  │ │
│  └──────────────────────────┘ │
│          │                     │
│          ▼                     │
│  ┌──────────────────────────┐ │
│  │  Private Subnet (AZ-1)   │ │
│  │  ┌────────────────────┐  │ │
│  │  │   EC2 Instance     │  │ │
│  │  │   (10.1.10.x)      │  │ │
│  │  └────────────────────┘  │ │
│  └──────────────────────────┘ │
│                               │
└───────────────────────────────┘
         │
    Route: 0.0.0.0/0 → NAT GW
         │
    ┌────▼─────┐
    │ Internet  │
    └──────────┘
```

## Features

- **Multiple NAT Gateways**: One per availability zone for high availability
- **Elastic IPs**: Static public IP for each NAT Gateway
- **Route Table Automation**: Private route tables automatically configured
- **HA Design**: Failure in one AZ doesn't affect others

## Usage

### Current (via VPC Module)

```hcl
module "vpc" {
  source = "../modules/vpc"

  region                = "us-east-1"
  vpc_cidr              = "10.1.0.0/16"
  public_subnet_cidrs   = ["10.1.1.0/24", "10.1.2.0/24"]
  private_subnet_cidrs  = ["10.1.10.0/24", "10.1.11.0/24"]
  enable_nat_gateway    = true  # Creates NAT Gateways
  environment           = "dev"

  common_tags = {
    Environment = "dev"
    Project     = "bifrost"
    ManagedBy   = "Terraform"
  }
}

# Access NAT Gateway outputs
output "nat_eips" {
  value = module.vpc.nat_gateway_eips
}
```

### Alternative (Standalone Module)

If you want to manage NAT Gateways separately:

```hcl
module "nat_gateway" {
  source = "../modules/nat-gateway"

  vpc_id          = module.vpc.vpc_id
  public_subnet_ids   = module.vpc.public_subnet_ids
  private_subnet_ids  = module.vpc.private_subnet_ids
  project_name    = "bifrost"
  environment     = "dev"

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
| `public_subnet_ids` | Public subnet IDs for NAT placement | `list(string)` | - | yes |
| `private_subnet_ids` | Private subnet IDs to route through NAT | `list(string)` | - | yes |
| `project_name` | Project name | `string` | `bifrost` | no |
| `environment` | Environment name | `string` | - | yes |
| `common_tags` | Common tags for resources | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `nat_gateway_ids` | List of NAT Gateway IDs |
| `nat_gateway_details` | Detailed information about NAT Gateways |

## Best Practices

1. **One NAT per AZ**: Deploy NAT Gateway in each availability zone
2. **Elastic IPs**: Always use static Elastic IPs for consistent egress
3. **Monitoring**: Track NAT Gateway bandwidth and dropped packets
4. **Cost Control**: Monitor data transfer costs (high egress can be expensive)

## High Availability Configuration

For production, deploy NAT Gateways in multiple AZs:

```hcl
# Private Route Table 1 (AZ-1) → NAT Gateway 1
# Private Route Table 2 (AZ-2) → NAT Gateway 2
# Private Route Table 3 (AZ-3) → NAT Gateway 3
```

Each route table routes to the NAT Gateway in its own AZ to avoid inter-AZ traffic.

## Cost Optimization

### NAT Gateway vs Alternatives

| Feature | NAT Gateway | NAT Instance | S3 Endpoint | TGW |
|---------|-------------|--------------|-------------|-----|
| **Setup** | Managed service | Manual EC2 | Native | For multi-VPC |
| **Cost/Hour** | $0.045 | EC2 cost | Free | $0.05 |
| **Data Transfer** | $0.045/GB | EC2 charges | Free (S3) | $0.02/GB (inter-region) |
| **HA** | Automatic | Manual | N/A | Built-in |
| **Best For** | Standard egress | Custom logic | S3 access | Multi-VPC/region |

For Bifrost:
- Use **NAT Gateway** for general egress (ALB health checks, package updates)
- Use **S3 VPC Endpoint** for container image registry (ECR) to reduce costs
- Use **Transit Gateway** for inter-region YugabyteDB replication

## Monitoring

### CloudWatch Metrics

```bash
# Check NAT Gateway bytes/packets
aws cloudwatch get-metric-statistics \
  --namespace AWS/NatGateway \
  --metric-name BytesOutToDestination \
  --dimensions Name=NatGatewayId,Value=natgw-xxxxx \
  --start-time 2025-11-29T00:00:00Z \
  --end-time 2025-11-29T23:59:59Z \
  --period 3600 \
  --statistics Sum
```

### VPC Flow Logs

Enable VPC Flow Logs to see which traffic goes through NAT:

```bash
aws logs filter-log-events \
  --log-group-name /aws/vpc/bifrost-dev \
  --filter-pattern "[version, account, eni, local_addr=10.1.*, remote_addr!=10.1.*, ...]"
```

## Troubleshooting

### NAT Gateway Connection Issues

Check NAT Gateway status:

```bash
aws ec2 describe-nat-gateways \
  --filter Name=vpc-id,Values=vpc-xxxxx \
  --region us-east-1
```

Expected state: `available`

### No Outbound Connectivity

1. Verify private route table has route: `0.0.0.0/0 → natgw-xxxxx`
2. Check security group allows egress
3. Verify NAT Gateway is in `available` state
4. Check VPC Flow Logs for dropped packets

## Scaling and Limits

- **NAT Gateways per VPC**: Unlimited
- **Connections per NAT**: 55,000 concurrent connections
- **Connection rate**: Up to 900,000 new connections/second

For Bifrost with moderate traffic, 1-3 NAT Gateways should be sufficient.

## Notes

- In current setup, NAT Gateways are created by the VPC module
- Each NAT Gateway requires one Elastic IP
- NAT Gateway is available only in public subnets
- All private subnets in an AZ should route to the NAT Gateway in their own AZ
