# Infrastructure Troubleshooting Guide

## VPC Issues

### Problem: VPC Creation Fails

**Symptoms:**
- terraform apply hangs or returns error
- "VPC limit exceeded" or permission denied

**Diagnosis:**
```bash
# Check AWS quotas
aws service-quotas list-service-quotas \
  --service-code vpc \
  --region us-east-1 \
  --query 'ServiceQuotas[?ServiceQuotaName==`VPCs per region`]'

# Check IAM permissions
aws iam simulate-principal-policy \
  --policy-source-arn $(aws sts get-caller-identity --query Arn --output text) \
  --action-names ec2:CreateVpc \
  --resource-arns '*'
```

**Solutions:**
1. **Quota reached**: Request quota increase via AWS Console
2. **IAM denied**: Add `ec2:CreateVpc` to IAM role
3. **Account limit**: Check AWS limits documentation

---

### Problem: Subnets Not Created

**Symptoms:**
- terraform apply succeeds but subnets don't exist
- "subnet not found" in kubectl

**Diagnosis:**
```bash
# Verify VPC exists
aws ec2 describe-vpcs \
  --region us-east-1 \
  --filters Name=cidr,Values=10.1.0.0/16

# Check subnets
aws ec2 describe-subnets \
  --region us-east-1 \
  --filters Name=vpc-id,Values=vpc-xxxxx
```

**Solutions:**
1. **Check terraform state**: `terraform state list`
2. **Re-run terraform**: `terraform apply -target=module.vpc_primary`
3. **Check variables**: Verify CIDR blocks are set correctly

---

## NAT Gateway Issues

### Problem: No Outbound Internet Access

**Symptoms:**
- Private subnet instances can't reach internet
- Package installation fails
- External API calls timeout

**Diagnosis:**
```bash
# 1. Check route tables
aws ec2 describe-route-tables \
  --region us-east-1 \
  --filters Name=vpc-id,Values=vpc-xxxxx \
  --query 'RouteTables[?Associations[0].SubnetId!=null]'

# 2. Check NAT Gateway status
aws ec2 describe-nat-gateways \
  --region us-east-1 \
  --filters Name=vpc-id,Values=vpc-xxxxx
# Expected State: available

# 3. Check NAT Gateway bandwidth
aws cloudwatch get-metric-statistics \
  --namespace AWS/NatGateway \
  --metric-name BytesOutToDestination \
  --dimensions Name=NatGatewayId,Value=natgw-xxxxx \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Sum
```

**Solutions:**
1. **Verify route**: Private route table should have `0.0.0.0/0 → natgw-xxxxx`
2. **Check NAT status**: `State` should be `available`
3. **Verify EIP**: NAT Gateway must have associated Elastic IP
4. **Check security groups**: Allow egress traffic

**NAT Gateway Troubleshooting Script:**
```bash
#!/bin/bash
VPC_ID="vpc-xxxxx"
REGION="us-east-1"

echo "=== NAT Gateway Status ==="
aws ec2 describe-nat-gateways \
  --region $REGION \
  --filters Name=vpc-id,Values=$VPC_ID \
  --query 'NatGateways[*].[NatGatewayId,State,SubnetId,PublicIp]' \
  --output table

echo "=== Private Route Tables ==="
aws ec2 describe-route-tables \
  --region $REGION \
  --filters Name=vpc-id,Values=$VPC_ID \
  --query 'RouteTables[?Associations[0].SubnetId!=null].[RouteTableId,Associations[0].SubnetId]' \
  --output table

echo "=== Routes to Internet ==="
aws ec2 describe-route-tables \
  --region $REGION \
  --filters Name=vpc-id,Values=$VPC_ID \
  --query 'RouteTables[?Routes[?DestinationCidrBlock==`0.0.0.0/0`]]' \
  --output json | jq '.RouteTables[] | {ID: .RouteTableId, Routes: .Routes}'
```

---

## Transit Gateway Issues

### Problem: Inter-Region Connectivity Fails

**Symptoms:**
- Can't ping from primary VPC to secondary VPC
- YugabyteDB replication fails
- "Network unreachable" errors

**Diagnosis:**
```bash
# 1. Check Transit Gateway exists
aws ec2 describe-transit-gateways \
  --region us-east-1 \
  --filters Name=tag:Project,Values=bifrost

# 2. Check attachments are available
aws ec2 describe-transit-gateway-attachments \
  --region us-east-1 \
  --filters Name=state,Values=available

# 3. View TGW routes
aws ec2 describe-transit-gateway-routes \
  --transit-gateway-route-table-id tgw-rtb-xxxxx \
  --region us-east-1

# 4. Check route propagation
aws ec2 search-transit-gateway-routes \
  --transit-gateway-route-table-id tgw-rtb-xxxxx \
  --filters Name=state,Values=active,blackhole \
  --region us-east-1
```

**Solutions:**
1. **Check attachment status**: All should be `available`
2. **Verify routes propagated**: 10.1.0.0/16 and 10.2.0.0/16 should appear in route tables
3. **Check route table association**: Subnets should be in private route tables
4. **Verify security groups**: Allow 5432-5433 for database

### Problem: High Latency Between Regions

**Symptoms:**
- YugabyteDB replication slow
- Database queries to DR slow
- Network timeouts

**Diagnosis:**
```bash
# Test connectivity from pod
kubectl run -it test-pod --image=amazon/aws-cli -- bash
ping 10.2.10.x  # Private IP of secondary subnet
telnet 10.2.10.x 5432  # Database port

# From primary region to secondary
time ssh ec2-user@primary-node-ip -c "curl -w '\n%{time_total}\n' http://10.2.10.x:8080"
```

**Solutions:**
1. **Check TGW bandwidth**: May be throttled
2. **Regional latency**: us-east-1 to sa-east-1 typical latency is ~30-50ms
3. **Route optimization**: Ensure shortest path via TGW
4. **Monitor**: Use CloudWatch metrics for TGW traffic

---

## Security Group Issues

### Problem: Traffic Blocked

**Symptoms:**
- Connection timeout
- "Connection refused"
- Unreachable from ALB to nodes

**Diagnosis:**
```bash
# 1. Check security group rules
aws ec2 describe-security-groups \
  --group-ids sg-xxxxx \
  --region us-east-1

# 2. Check ingress rules detail
aws ec2 describe-security-groups \
  --group-ids sg-xxxxx \
  --region us-east-1 \
  --query 'SecurityGroups[0].IpPermissions'

# 3. Test connectivity with VPC Reachability Analyzer
aws ec2 create-network-interface-permission \
  --network-interface-id eni-xxxxx \
  --permission description,egress

# Use VPC Reachability Analyzer in AWS Console to test paths
```

**Solutions:**
1. **Verify rule exists**: Check IpPermissions for expected port
2. **Check source**: Rule must allow source SG or CIDR
3. **Check TCP vs UDP**: Protocol must match
4. **Add missing rule**:
   ```bash
   aws ec2 authorize-security-group-ingress \
     --group-id sg-xxxxx \
     --protocol tcp \
     --port 5432 \
     --source-group sg-yyyyy \
     --region us-east-1
   ```

### Problem: SSH Access Denied

**Symptoms:**
- Can't SSH to instances
- "Permission denied" or timeout
- Key works but connection refused

**Solutions:**
1. **Check allow_ssh flag**:
   ```hcl
   # In terraform.tfvars
   allow_ssh_dev = true  # for dev only
   ```

2. **Check ssh_cidr_blocks**:
   ```bash
   # Your IP should be in this list
   curl https://checkip.amazonaws.com
   ```

3. **Use Systems Manager Session Manager** (production):
   ```bash
   aws ssm start-session --target i-xxxxx --region us-east-1
   ```

---

## Terraform Issues

### Problem: State Lock Error

**Symptoms:**
- "Error acquiring the lease"
- "Resource is locked"
- terraform apply hangs

**Diagnosis:**
```bash
# Check lock table
aws dynamodb scan \
  --table-name bifrost-terraform-lock-dev \
  --region us-east-1

# View locked resources
aws dynamodb get-item \
  --table-name bifrost-terraform-lock-dev \
  --key '{"LockID":{"S":"vpc/terraform.tfstate"}}'
```

**Solutions:**
1. **Wait for other deployment**: Check if someone is currently deploying
2. **Force unlock** (use with caution):
   ```bash
   terraform force-unlock LOCK_ID
   ```
3. **Reset lock table**:
   ```bash
   aws dynamodb delete-item \
     --table-name bifrost-terraform-lock-dev \
     --key '{"LockID":{"S":"vpc/terraform.tfstate"}}'
   ```

### Problem: Module Not Found

**Symptoms:**
- "Module not found" error
- terraform init fails
- "Could not read module..."

**Solutions:**
```bash
# 1. Re-initialize
terraform init

# 2. Update modules
terraform get -update

# 3. Clear cache
rm -rf .terraform

# 4. Check path
ls -la modules/vpc/main.tf  # Should exist
```

### Problem: Invalid CIDR Block

**Symptoms:**
- "Invalid CIDR block"
- Validation error on vpc_cidr
- "Invalid address family"

**Solutions:**
```bash
# Verify CIDR format
terraform validate

# Check terraform.tfvars
grep "vpc_cidr" terraform.tfvars
# Should be: 10.1.0.0/16 (not 10.1.0.0/16.0 or 10.1.0/16)

# Test CIDR validity
python3 -c "
import ipaddress
cidr = '10.1.0.0/16'
try:
    ipaddress.IPv4Network(cidr)
    print('Valid')
except:
    print('Invalid')
"
```

---

## CIDR Block Validation

### Overlap Detection Script

```bash
#!/bin/bash

# Check for overlapping CIDR blocks
CIDRS=(
  "10.1.0.0/16"    # Primary VPC
  "10.2.0.0/16"    # Secondary VPC
)

check_overlap() {
  local cidr1=$1
  local cidr2=$2
  local net1=$(echo $cidr1 | cut -d'/' -f1)
  local net2=$(echo $cidr2 | cut -d'/' -f1)

  # Convert to binary and compare
  # Simplified: check first octet
  local prefix1=$(echo $net1 | cut -d'.' -f1-2)
  local prefix2=$(echo $net2 | cut -d'.' -f1-2)

  if [ "$prefix1" = "$prefix2" ]; then
    echo "ERROR: Overlapping CIDR blocks: $cidr1 and $cidr2"
    return 1
  fi
  return 0
}

for i in "${!CIDRS[@]}"; do
  for j in "${!CIDRS[@]}"; do
    if [ $i -ne $j ]; then
      check_overlap "${CIDRS[$i]}" "${CIDRS[$j]}" || exit 1
    fi
  done
done

echo "SUCCESS: All CIDR blocks are non-overlapping"
```

---

## Validation After Deployment

### Health Check Script

```bash
#!/bin/bash
set -e

ENV=${1:-dev}
REGION_PRIMARY="us-east-1"
REGION_SECONDARY="sa-east-1"

echo "=== Infrastructure Health Check for $ENV ==="

# 1. VPCs exist
echo -n "✓ Primary VPC... "
VPC_PRIMARY=$(aws ec2 describe-vpcs \
  --region $REGION_PRIMARY \
  --filters Name=tag:Environment,Values=$ENV Name=tag:Project,Values=bifrost \
  --query 'Vpcs[0].VpcId' --output text)
[ -z "$VPC_PRIMARY" ] && echo "FAILED" && exit 1 || echo "OK ($VPC_PRIMARY)"

echo -n "✓ Secondary VPC... "
VPC_SECONDARY=$(aws ec2 describe-vpcs \
  --region $REGION_SECONDARY \
  --filters Name=tag:Environment,Values=$ENV Name=tag:Project,Values=bifrost \
  --query 'Vpcs[0].VpcId' --output text)
[ -z "$VPC_SECONDARY" ] && echo "FAILED" && exit 1 || echo "OK ($VPC_SECONDARY)"

# 2. Subnets exist
echo -n "✓ Public Subnets (Primary)... "
PUB_SUBNETS=$(aws ec2 describe-subnets \
  --region $REGION_PRIMARY \
  --filters Name=vpc-id,Values=$VPC_PRIMARY Name=tag:Type,Values=Public \
  --query 'length(Subnets)')
[ "$PUB_SUBNETS" -eq 0 ] && echo "FAILED" && exit 1 || echo "OK ($PUB_SUBNETS)"

# 3. NAT Gateways exist
echo -n "✓ NAT Gateways (Primary)... "
NAT_GWS=$(aws ec2 describe-nat-gateways \
  --region $REGION_PRIMARY \
  --filters Name=vpc-id,Values=$VPC_PRIMARY Name=state,Values=available \
  --query 'length(NatGateways)')
[ "$NAT_GWS" -eq 0 ] && echo "FAILED" && exit 1 || echo "OK ($NAT_GWS)"

# 4. Transit Gateway
echo -n "✓ Transit Gateway... "
TGW=$(aws ec2 describe-transit-gateways \
  --region $REGION_PRIMARY \
  --filters Name=tag:Project,Values=bifrost Name=tag:Environment,Values=$ENV \
  --query 'TransitGateways[0].TransitGatewayId' --output text)
[ -z "$TGW" ] && echo "FAILED" && exit 1 || echo "OK ($TGW)"

# 5. TGW Attachments
echo -n "✓ TGW Attachments... "
ATTACHMENTS=$(aws ec2 describe-transit-gateway-attachments \
  --region $REGION_PRIMARY \
  --filters Name=transit-gateway-id,Values=$TGW Name=state,Values=available \
  --query 'length(TransitGatewayAttachments)')
[ "$ATTACHMENTS" -lt 2 ] && echo "FAILED (need 2)" && exit 1 || echo "OK ($ATTACHMENTS)"

# 6. Security Groups
echo -n "✓ Security Groups... "
SGs=$(aws ec2 describe-security-groups \
  --region $REGION_PRIMARY \
  --filters Name=vpc-id,Values=$VPC_PRIMARY \
  --query 'length(SecurityGroups)')
[ "$SGs" -lt 5 ] && echo "FAILED (need at least 5)" && exit 1 || echo "OK ($SGs)"

echo ""
echo "=== All checks passed! ==="
echo "Primary VPC: $VPC_PRIMARY"
echo "Secondary VPC: $VPC_SECONDARY"
echo "Transit Gateway: $TGW"
```

---

## Common Error Messages

### "InvalidCidrBlock.Malformed"
- **Cause**: Invalid CIDR format
- **Fix**: Use valid CIDR like `10.1.0.0/16`

### "InvalidVpcID.NotFound"
- **Cause**: VPC doesn't exist or wrong region
- **Fix**: Verify VPC exists in specified region

### "InvalidSubnetID.NotFound"
- **Cause**: Subnet doesn't exist or already deleted
- **Fix**: Run `terraform refresh` to sync state

### "InvalidGroup.NotFound"
- **Cause**: Security group deleted or wrong account
- **Fix**: Recreate or update references

### "NetworkInterface.LimitExceeded"
- **Cause**: Too many ENIs attached to instance
- **Fix**: Request quota increase or reduce ENIs

---

## Performance Tuning

### Slow Transit Gateway

**Check metrics:**
```bash
aws cloudwatch get-metric-statistics \
  --namespace AWS/TransitGateway \
  --metric-name BytesIn \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Sum
```

**Optimization:**
- Use bandwidth optimization: Enable flow logs to identify bottlenecks
- Consider regional failover if latency > 100ms
- Check for DDoS or unusual traffic patterns

### Slow NAT Gateway

**Optimization:**
- Monitor `PacketsDropped` metric
- Consider S3 Gateway Endpoint for S3 access
- Scale out with additional NAT Gateways if needed

---

## Getting Help

1. **Check logs**:
   ```bash
   terraform show
   terraform state list
   aws ec2 describe-vpc-attribute --vpc-id vpc-xxxxx --attribute-name enableDnsHostnames
   ```

2. **Enable debug logging**:
   ```bash
   export TF_LOG=DEBUG
   terraform apply
   ```

3. **AWS Support**: File support ticket with relevant terraform plans and AWS resource IDs

4. **Repository Issues**: Open GitHub issue with:
   - Terraform version
   - AWS region
   - Error message
   - `terraform plan` output
