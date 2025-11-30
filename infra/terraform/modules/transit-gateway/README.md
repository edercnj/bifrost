# Transit Gateway Module

This module creates an AWS Transit Gateway for multi-region VPC connectivity, enabling inter-region communication for data replication and disaster recovery.

## Features

- **Single Transit Gateway** in primary region (us-east-1)
- **VPC Attachments** for both primary and secondary regions
- **Automatic Route Propagation** between regions
- **DNS Support** enabled for cross-region hostname resolution
- **Separate Route Tables** for each region for fine-grained control

## Architecture

```
┌────────────────────────────────────────────────────────────┐
│                       AWS Cloud                             │
├────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────────────┐              ┌────────────────────┐  │
│  │  us-east-1       │              │  sa-east-1         │  │
│  │  Region          │              │  Region            │  │
│  │  (Primary)       │              │  (Secondary/DR)    │  │
│  │                  │              │                    │  │
│  │ ┌──────────────┐ │              │ ┌────────────────┐ │  │
│  │ │ VPC          │ │              │ │ VPC            │ │  │
│  │ │ 10.1.0.0/16  │ │              │ │ 10.2.0.0/16    │ │  │
│  │ │              │ │              │ │                │ │  │
│  │ │ Private      │ │              │ │ Private        │ │  │
│  │ │ Subnets ───┐ │              │ │ Subnets ───┐ │  │
│  │ └────────────┼─┘              │ └────────────┼─┘  │  │
│  │              │                 │              │     │  │
│  └──────────────┼─────────────────┼──────────────┼─────┘  │
│                 │                 │              │         │
│  ┌──────────────┴────────────┬────┴──────────────┴──────┐  │
│  │   Transit Gateway (TGW)    │                          │  │
│  │   ┌──────────────────────┐                            │  │
│  │   │ Route Tables:        │                            │  │
│  │   │ - Primary RT         │ Routes inter-region CIDR   │  │
│  │   │ - Secondary RT       │ blocks to appropriate      │  │
│  │   │                      │ attachments                │  │
│  │   └──────────────────────┘                            │  │
│  └────────────────────────────────────────────────────────┘  │
│                                                              │
└────────────────────────────────────────────────────────────┘
```

## Use Cases

1. **Multi-Region Data Replication**: YugabyteDB replication between us-east-1 and sa-east-1
2. **Disaster Recovery**: Failover from primary to secondary region
3. **Low-Latency Private Connectivity**: Avoid internet gateway for inter-region communication
4. **Centralized Network Management**: Single TGW for multiple VPCs

## Usage

```hcl
module "transit_gateway" {
  source = "../modules/transit-gateway"

  primary_region        = "us-east-1"
  secondary_region      = "sa-east-1"
  primary_vpc_id        = module.vpc_primary.vpc_id
  secondary_vpc_id      = module.vpc_secondary.vpc_id
  primary_subnet_ids    = module.vpc_primary.private_subnet_ids
  secondary_subnet_ids  = module.vpc_secondary.private_subnet_ids
  primary_vpc_cidr      = module.vpc_primary.vpc_cidr
  secondary_vpc_cidr    = module.vpc_secondary.vpc_cidr
  enable_dns_support    = true
  environment           = "prod"
  project_name          = "bifrost"

  common_tags = {
    Environment = "prod"
    Project     = "bifrost"
    ManagedBy   = "Terraform"
  }
}
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|----------|
| `primary_region` | Primary region for Transit Gateway | `string` | `us-east-1` | no |
| `secondary_region` | Secondary region for attachment | `string` | `sa-east-1` | no |
| `primary_vpc_id` | VPC ID in primary region | `string` | - | yes |
| `secondary_vpc_id` | VPC ID in secondary region | `string` | - | yes |
| `primary_subnet_ids` | Subnet IDs in primary region (private recommended) | `list(string)` | - | yes |
| `secondary_subnet_ids` | Subnet IDs in secondary region (private recommended) | `list(string)` | - | yes |
| `primary_vpc_cidr` | CIDR of primary VPC | `string` | - | yes |
| `secondary_vpc_cidr` | CIDR of secondary VPC | `string` | - | yes |
| `enable_dns_support` | Enable DNS support over Transit Gateway | `bool` | `true` | no |
| `project_name` | Project name for resource naming | `string` | `bifrost` | no |
| `environment` | Environment name | `string` | - | yes |
| `common_tags` | Common tags for all resources | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `transit_gateway_id` | ID of the Transit Gateway |
| `tgw_primary_attachment_id` | ID of the TGW attachment in primary region |
| `tgw_secondary_attachment_id` | ID of the TGW attachment in secondary region |
| `tgw_primary_route_table_id` | ID of the TGW route table for primary region |
| `tgw_secondary_route_table_id` | ID of the TGW route table for secondary region |
| `tgw_arn` | ARN of the Transit Gateway |

## Network Traffic Flow

### From Primary to Secondary

```
EC2 Instance (us-east-1)
│ 10.1.x.x → 10.2.x.x (YugabyteDB)
│
VPC Subnet (Private) → Private Route Table
│ Route: 10.2.0.0/16 via TGW
│
┌─── Transit Gateway ───┐
│ Primary Attachment    │ → Routes to Secondary Attachment
│ Secondary Attachment  │ ← Routes to Primary Attachment
└──────────────────────┘
│
VPC Subnet (sa-east-1, Private) → YugabyteDB
```

## Best Practices

1. **Use Private Subnets**: Attach private subnets to TGW (not public)
2. **Enable DNS**: Allow DNS name resolution across regions
3. **Separate Route Tables**: Use different route tables for primary and secondary for flexibility
4. **Monitor Attachments**: Check attachment status and propagated routes
5. **Security Groups**: Ensure security groups allow inter-region traffic (typically 5432 for YugabyteDB)

## Troubleshooting

### Check TGW Attachment Status

```bash
aws ec2 describe-transit-gateway-attachments \
  --filters Name=transit-gateway-id,Values=tgw-xxxxx \
  --region us-east-1
```

### View TGW Route Table

```bash
aws ec2 describe-transit-gateway-routes \
  --transit-gateway-route-table-id tgw-rtb-xxxxx \
  --region us-east-1
```

### Test Connectivity

From a pod in primary region:

```bash
kubectl exec -it pod-name -n namespace -- \
  ping yugabytedb.sa-east-1.internal
```

### Check Propagated Routes

```bash
aws ec2 search-transit-gateway-routes \
  --transit-gateway-route-table-id tgw-rtb-xxxxx \
  --filters Name=state,Values=blackhole,active \
  --region us-east-1
```

## Monitoring

### CloudWatch Metrics

TGW publishes metrics under `AWS/TransitGateway`:

- `BytesDropped`
- `BytesIn`
- `BytesOut`
- `PacketsDropped`
- `PacketsIn`
- `PacketsOut`

### VPC Flow Logs

Enable VPC Flow Logs on both VPCs to monitor inter-region traffic:

```bash
# Check for TGW traffic
aws logs filter-log-events \
  --log-group-name /aws/vpc/bifrost-prod \
  --filter-pattern "[version, account, eni, local_addr, remote_addr=10.2.*, ...]" \
  --region us-east-1
```

## Cost Considerations

- **TGW Attachment Hours**: $0.05/hour per attachment
- **TGW Data Transfer**: $0.02/GB for inter-region traffic
- **No egress charges**: Unlike NAT Gateway (more cost-effective for high-volume replication)

For YugabyteDB with continuous replication, TGW is more cost-effective than NAT Gateway.

## Notes

- Transit Gateway is created in the primary region (us-east-1)
- Routes are automatically propagated based on VPC CIDR blocks
- Bidirectional traffic is supported
- TGW maintains consistent DNS names across regions when DNS support is enabled
