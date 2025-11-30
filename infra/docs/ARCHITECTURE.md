# Bifrost Network Architecture

## Overview

Bifrost uses a multi-region AWS architecture with isolated VPCs, Zero-Trust networking, and inter-region connectivity via Transit Gateway for data replication.

## Topology

```
┌──────────────────────────────────────────────────────────────────────┐
│                    AWS Account (Bifrost)                              │
├──────────────────────────────────────────────────────────────────────┤
│                                                                        │
│  ┌──────────────────────────────┐    ┌────────────────────────────┐  │
│  │   us-east-1 Region           │    │  sa-east-1 Region          │  │
│  │   (Primary)                  │    │  (Secondary/DR)            │  │
│  │                              │    │                            │  │
│  │  ┌────────────────────────┐  │    │  ┌──────────────────────┐  │  │
│  │  │ VPC 10.1.0.0/16        │  │    │  │ VPC 10.2.0.0/16      │  │  │
│  │  │                        │  │    │  │                      │  │  │
│  │  │ ┌─────┬─────┬─────┐   │  │    │  │ ┌─────┬─────┬─────┐  │  │  │
│  │  │ │ AZ1 │ AZ2 │ AZ3 │   │  │    │  │ │ AZ1 │ AZ2 │ AZ3 │  │  │  │
│  │  │ │     │     │     │   │  │    │  │ │     │     │     │  │  │  │
│  │  │ │ ┌──┐ ┌──┐ ┌──┐ │   │  │    │  │ │ ┌──┐ ┌──┐ ┌──┐  │  │  │  │
│  │  │ │ │Pu│ │Pu│ │Pu│ │   │  │    │  │ │ │Pu│ │Pu│ │Pu│  │  │  │  │
│  │  │ │ │bl│ │bl│ │bl│ │   │  │    │  │ │ │bl│ │bl│ │bl│  │  │  │  │
│  │  │ │ │ │ │ │ │ │ │ │   │  │    │  │ │ │ │ │ │ │ │ │  │  │  │  │
│  │  │ │ └─┬┘ └─┬┘ └─┬┘ │   │  │    │  │ │ └─┬┘ └─┬┘ └─┬┘  │  │  │  │
│  │  │ │   │NAT  │NAT  │NAT │   │  │    │  │ │   │NAT  │NAT  │NAT │   │  │  │
│  │  │ │   │ GW  │ GW  │ GW │   │  │    │  │ │   │ GW  │ GW  │ GW │   │  │  │
│  │  │ │   │    │ GW  │ GW │   │  │    │  │ │   │    │ GW  │ GW │   │  │  │
│  │  │ │ ┌──┐ ┌──┐ ┌──┐ │   │  │    │  │ │ ┌──┐ ┌──┐ ┌──┐  │  │  │  │
│  │  │ │ │Pr│ │Pr│ │Pr│ │   │  │    │  │ │ │Pr│ │Pr│ │Pr│  │  │  │  │
│  │  │ │ │iv│ │iv│ │iv│ │   │  │    │  │ │ │iv│ │iv│ │iv│  │  │  │  │
│  │  │ │ │K8│ │K8│ │K8│ │   │  │    │  │ │ │K8│ │K8│ │K8│  │  │  │  │
│  │  │ │ └──┘ └──┘ └──┘ │   │  │    │  │ │ └──┘ └──┘ └──┘  │  │  │  │
│  │  │ └────────────────────┘   │  │    │  │ └──────────────────────┘  │  │  │
│  │  │                          │  │    │  │                           │  │  │
│  │  └──────────────────────────┘  │  │    │  └────────────────────────┘  │  │
│  │           Internet Gateway      │    │           Internet Gateway      │  │
│  │                │                │    │                │                │  │
│  └────────────────┼────────────────┘    └────────────────┼────────────────┘  │
│                   │                                       │                    │
│  ┌────────────────┴───────────────┬──────────────────────┴──────────────┐   │
│  │                                                                         │   │
│  │  ┌─────────────────────────────────────────────────────────────────┐  │   │
│  │  │         Transit Gateway (us-east-1)                             │  │   │
│  │  │   Attachment: Primary VPC ─────── Attachment: Secondary VPC     │  │   │
│  │  │   Routes: 10.1.0.0/16 ◄────────────► Routes: 10.2.0.0/16       │  │   │
│  │  │                                                                  │  │   │
│  │  │   Enable DNS Support: Yes                                       │  │   │
│  │  │   Inter-Region Bandwidth: ~100 Gbps                             │  │   │
│  │  └─────────────────────────────────────────────────────────────────┘  │   │
│  │                                                                        │   │
│  └────────────────────────────────────────────────────────────────────────┘   │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## Components

### VPCs

#### Primary VPC (us-east-1)
- **CIDR**: 10.1.0.0/16
- **AZs**: us-east-1a, us-east-1b, us-east-1c
- **Public Subnets**: 10.1.1.0/24, 10.1.2.0/24, 10.1.3.0/24
  - Resources: Application Load Balancers (ALBs), NAT Gateways
  - Egress: Internet via Internet Gateway
- **Private Subnets**: 10.1.10.0/24, 10.1.11.0/24, 10.1.12.0/24
  - Resources: EKS Worker Nodes, RDS, ElastiCache, YugabyteDB (Primary)
  - Egress: Internet via NAT Gateway (only one per AZ)
  - Inter-region: Via Transit Gateway

#### Secondary VPC (sa-east-1)
- **CIDR**: 10.2.0.0/16
- **Purpose**: Disaster Recovery, Data Replication
- **Topology**: Identical to primary for seamless failover
- **Resources**: YugabyteDB replicas, standby K8s cluster

### Availability Zones

Each VPC spans 3 AZs for:
- **High Availability**: Failure in one AZ doesn't affect others
- **Multi-AZ NAT Gateway**: Each AZ has dedicated NAT Gateway
- **Multi-AZ Load Balancing**: ALBs distribute traffic across AZs
- **Multi-AZ Database**: RDS Multi-AZ with automatic failover

### Internet Connectivity

#### Public Subnets
- **Direct Internet Access**: Via Internet Gateway
- **Inbound**: ALB receives traffic from internet (HTTP/HTTPS)
- **Outbound**: Resources get public IPs for outbound

#### Private Subnets
- **No Direct Internet**: No internet-routable IPs
- **Outbound via NAT**: All traffic routed through NAT Gateway
- **Static Egress IP**: Uses Elastic IP of NAT Gateway
- **Inbound**: Only from ALB or internal VPC

### Security Groups

#### Hierarchy

```
Internet (0.0.0.0/0)
    │
    ├─ HTTP (80) ──────► ALB SG
    ├─ HTTPS (443) ────► ALB SG
    │
    └─ (Other: DENIED)

ALB SG
    │
    ├─ NodePort (30000-32767) ──────► K8s Nodes SG
    │
    └─ (Other: DENIED)

K8s Nodes SG
    │
    ├─ PostgreSQL (5432) ──────► Database SG
    ├─ YugabyteDB Repl (5433) ─► Database SG
    ├─ Redis (6379) ───────────► Cache SG
    ├─ Kubelet API (6443) ─────► K8s Nodes SG (inter-node)
    ├─ Custom Ports ───────────► K8s Nodes SG (inter-node)
    │
    └─ (Other: DENIED unless specific rule)

Database SG
    │
    ├─ PostgreSQL (5432) ◄─────── K8s Nodes SG
    ├─ YugabyteDB (5433) ◄─────── From other region (via TGW)
    │
    └─ (Other: DENIED)

Cache SG
    │
    ├─ Redis (6379) ◄──────────── K8s Nodes SG
    │
    └─ (Other: DENIED)
```

#### Default Deny All

All security groups implement Zero-Trust principle:
- **Ingress**: Default DENY (no rules = deny all)
- **Egress**: Allow all (can be restricted per environment)

Rules are explicit and require active approval:
- No "allow from 0.0.0.0/0" for database
- No unnecessary inter-region traffic
- SSH access restricted to specific IPs/bastions

### Transit Gateway

#### Purpose
- Connect VPCs across regions (us-east-1 ↔ sa-east-1)
- Enable YugabyteDB replication over private network
- Support Disaster Recovery failover
- Cost-effective alternative to NAT Gateway for inter-region traffic

#### Architecture
- **Type**: Single Transit Gateway (centralized model)
- **Location**: us-east-1 (primary region)
- **Attachments**: Both VPCs attach to same TGW
- **Route Propagation**: Automatic CIDR propagation
- **DNS Support**: Enabled for hostname resolution

#### Connectivity
```
Primary VPC (10.1.0.0/16)
    │
    ├─ Attachment 1
    │   │
    └───┤
        │
   Transit Gateway ◄─── Attachment 2
        │
    ┌───┤
    │   │
    ├─ Attachment 2
    │
Secondary VPC (10.2.0.0/16)
```

## Traffic Flows

### 1. Inbound Internet Traffic

```
Internet Client
    │ HTTP/HTTPS request
    │ (80 or 443)
    ▼
Internet Gateway
    │ Routes to public subnet
    │
    ▼
ALB (Public Subnet)
    │ Ingress: 80, 443 from 0.0.0.0/0
    │ Routes to K8s Service (NodePort 30000-32767)
    │
    ▼
K8s Service → Pod
```

**Security Groups**: Internet → ALB (allowed) → K8s Nodes (allowed) → Application

### 2. Private Subnet Outbound (to Internet)

```
EC2/Pod in Private Subnet
    │ Outbound request (e.g., package download)
    │ (random source port)
    │
    ▼
Private Route Table
    │ Destination: 0.0.0.0/0
    │ Next Hop: NAT Gateway
    │
    ▼
NAT Gateway (Public Subnet)
    │ Translates:
    │ Source IP: 10.1.10.x → EIP (e.g., 54.1.2.3)
    │ Source Port: 12345 → 443 (example)
    │
    ▼
Internet
    │ Response from external server
    │ Dest: EIP 54.1.2.3:443
    │
    ▼
NAT Gateway
    │ Translates back:
    │ Dest IP: 54.1.2.3 → 10.1.10.x
    │ Dest Port: 443 → 12345
    │
    ▼
EC2/Pod (Private Subnet)
```

**Security Groups**: Private Subnet → NAT GW (via route) → Internet

### 3. Intra-VPC Communication

```
Pod A (Private Subnet, AZ-1)
    │ Target: 10.1.11.x (same VPC, different AZ)
    │
    ▼
VPC Router
    │ Destination: 10.1.11.0/24 (local)
    │ Delivers directly
    │
    ▼
Pod B (Private Subnet, AZ-2)
```

**Security Groups**: K8s Nodes SG allows inter-node traffic

### 4. Inter-Region Communication (YugabyteDB Replication)

```
Primary YugabyteDB
(Private Subnet, us-east-1)
    │ Replication: 10.2.10.x:5433
    │ (Secondary VPC private subnet)
    │
    ▼
Private Route Table (Primary)
    │ Destination: 10.2.0.0/16
    │ Next Hop: Transit Gateway
    │
    ▼
Transit Gateway
    │ Routes inter-region traffic
    │ No egress charges (unlike NAT Gateway)
    │ Low latency (<10ms typical)
    │
    ▼
Private Route Table (Secondary)
    │ Receives route: 10.1.0.0/16 via TGW
    │
    ▼
Secondary YugabyteDB
(Private Subnet, sa-east-1)
```

**Security Groups**: Primary K8s Nodes (10.1.x.x) → Secondary Database (allow 5432-5433)

## High Availability Design

### Multi-AZ Deployment

**Each Region**:
- 3 Public Subnets (one per AZ) → 3 ALBs, 3 NAT Gateways
- 3 Private Subnets (one per AZ) → 3 K8s Worker Nodes, Database replicas

**Benefits**:
- Single AZ failure: Service continues in other 2 AZs
- Full region failure: Secondary region takes over via Route53

### Database Replication

**YugabyteDB**:
- Synchronous replication to secondary region (RPO ~0)
- Multi-master setup (both regions can serve reads/writes)
- Automatic conflict resolution

**RDS**:
- Multi-AZ within region (synchronous replication)
- Read replicas in secondary region

### Failover Strategy

**RTO < 15 min**, **RPO < 5 min**:

1. **Health Check**: Route53 monitors primary region health
2. **Detection**: Failed health check → failover triggered (< 1 min)
3. **DNS Update**: Route53 points to secondary region (< 1 min)
4. **App Redirect**: Clients connect to secondary region (< 1 min)
5. **Data Sync**: YugabyteDB replication is current (< 5 min)

## Cost Optimization

### Data Transfer Costs

| Traffic | Cost | Optimization |
|---------|------|---|
| Internet ↔ ALB | $0.02/GB | Compress, cache, CDN |
| Private → NAT → Internet | $0.045/GB | Use VPC Endpoints |
| Inter-VPC (same region) | $0.01/GB | TGW cheaper, use local routes |
| Inter-VPC (cross-region via TGW) | $0.02/GB | More cost-effective than NAT |

### NAT Gateway Costs

- **Hour**: $0.045/hour per NAT Gateway
- **Data**: $0.045/GB processed
- **Strategy**: 1 per AZ (3 in primary, 3 in secondary) = ~$216/month fixed

### Transit Gateway Costs

- **Attachment**: $0.05/hour per attachment (2 = $0.10/hour)
- **Data**: $0.02/GB inter-region
- **More cost-effective for**: YugabyteDB replication, high inter-region traffic

### Cost Reduction Tactics

1. **S3 Gateway Endpoint**: Free S3 access (saves NAT charges)
2. **ECR Endpoint**: VPC Endpoint for container images
3. **Compress Data**: Reduce data transfer volume
4. **Local Caching**: Minimize outbound traffic
5. **Off-peak Scaling**: Lower resources at night (dev/staging)

## Disaster Recovery

### Backup Strategy

| Component | Method | Frequency | Retention |
|-----------|--------|-----------|-----------|
| YugabyteDB | Continuous replication | Real-time | None (active-active) |
| RDS | Automated snapshots | Daily | 30 days |
| EBS Volumes | Snapshots | Weekly | 4 weeks |
| S3 Data | Versioning | On-write | Configurable |

### Recovery Procedures

**Database Failover**:
```
1. Detect primary failure (health check timeout)
2. Promote secondary YugabyteDB to primary
3. Update connection strings
4. Verify data consistency
5. Monitor replication lag
```

**Application Failover**:
```
1. Route53 health check fails
2. Update DNS to point to secondary region
3. Kubernetes autoscaling brings up secondary cluster
4. ALBs begin serving traffic
5. Monitor error rates
```

## Monitoring and Observability

### VPC Flow Logs

Enable on all VPCs:
- **Destination**: CloudWatch Logs
- **Format**: Version 5 (includes VPC endpoint info)
- **Analysis**: Filter REJECT packets to identify blocked traffic

### Transit Gateway Monitoring

CloudWatch metrics:
- **BytesIn/Out**: Data transfer rates
- **PacketsDropped**: Connectivity issues
- **Route Propagation**: Verify routes are active

### Security Group Audit

Track changes:
- **CloudTrail**: Log CreateSecurityGroup, AuthorizeIngress
- **CloudWatch Events**: Alert on modifications
- **Regular Review**: Monthly audit of rules

## Configuration Management

### Terraform State

- **Backend**: S3 with encryption and locking
- **State Locks**: DynamoDB prevents concurrent modifications
- **Versioning**: S3 versioning enabled (disaster recovery)
- **Access**: IAM roles restrict who can modify

### Code Review

All changes:
1. Create feature branch
2. Plan changes (terraform plan)
3. Code review via PR
4. Automatic CI/CD validation
5. Merge and auto-deploy

## Compliance and Security

### Network Segmentation

- **VPC Isolation**: Separate networks per environment
- **Subnet Segregation**: Public/private subnets
- **Security Groups**: Layered rules per component

### Encryption

- **In Transit**: TLS for all connections
- **At Rest**: EBS encryption, S3 encryption, RDS encryption
- **Transit Gateway**: Traffic encrypted over private network

### Access Control

- **Zero Trust**: Default Deny All principle
- **Least Privilege**: Only necessary ports/protocols
- **Bastion**: SSH via Systems Manager Session Manager (no SSH keys)

## Future Enhancements

1. **Multi-Account Setup**: Separate accounts per environment
2. **VPC Peering**: Additional direct connectivity for specific workloads
3. **AWS PrivateLink**: Expose internal services to partners
4. **VPN Access**: Remote office connectivity
5. **Firewall**: AWS Network Firewall for advanced filtering
