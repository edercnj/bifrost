# YugabyteDB Helm Chart for Bifrost

This Helm chart deploys YugabyteDB as the distributed database layer for the Bifrost payment platform.

## Prerequisites

- Kubernetes 1.29+
- Helm 3.12+
- EKS Cluster with EBS CSI Driver enabled
- AWS IAM credentials configured

## Installation

### 1. Add YugabyteDB Repository (Optional - for upstream chart)

```bash
helm repo add yugabytedb https://charts.yugabyte.com
helm repo update
```

### 2. Install YugabyteDB for Development

```bash
# Development environment (single-replica)
helm install yb-bifrost ./yb-bifrost \
  --namespace data-plane \
  --create-namespace \
  -f yb-bifrost/values.yaml \
  -f yb-bifrost/values-dev.yaml
```

### 3. Install YugabyteDB for Production

```bash
# Production environment (3-replica, multi-AZ)
helm install yb-bifrost ./yb-bifrost \
  --namespace data-plane \
  --create-namespace \
  -f yb-bifrost/values.yaml \
  -f yb-bifrost/values-prod.yaml
```

### 4. Verify Installation

```bash
# Check StatefulSet and pods
kubectl get statefulsets -n data-plane
kubectl get pods -n data-plane -o wide

# Expected output (development):
# NAME              READY   AGE
# yb-master         1/1     2m
# yb-tserver        1/1     2m

# Expected output (production):
# NAME              READY   AGE
# yb-master         3/3     5m
# yb-tserver        3/3     5m
```

## Configuration

### Key Values

| Parameter | Description | Default |
|-----------|-------------|---------|
| `replicaCount.master` | Number of YServer (master) replicas | 3 |
| `replicaCount.tserver` | Number of TServer (tablet server) replicas | 3 |
| `resources.tserver.requests.cpu` | CPU request per TServer | 4 |
| `resources.tserver.requests.memory` | Memory request per TServer | 8Gi |
| `persistence.size` | PersistentVolume size | 100Gi |
| `storageClass.name` | StorageClass name | yb-gp3 |
| `affinity.podAntiAffinity` | Pod anti-affinity strategy | required |
| `replicationFactor` | YugabyteDB replication factor (RF) | 3 |

### Custom Values

Create `values-custom.yaml` to override defaults:

```yaml
replicaCount:
  master: 3
  tserver: 5  # Scale up TServers

resources:
  tserver:
    requests:
      cpu: 16
      memory: 32Gi
    limits:
      cpu: 32
      memory: 64Gi

persistence:
  size: 1000Gi  # 1TB for large deployments

backup:
  enabled: true
  storageLocation: s3://my-backups/yugabytedb/
```

Install with custom values:

```bash
helm install yb-bifrost ./yb-bifrost \
  -f yb-bifrost/values.yaml \
  -f values-custom.yaml
```

## Connecting to YugabyteDB

### YSQL (PostgreSQL-compatible)

```bash
# Port-forward to YSQL service
kubectl port-forward svc/yb-ysql 5433:5433 -n data-plane

# Connect with ysqlsh
ysqlsh -h localhost -U yugabyte

# Or use JDBC driver
# Connection string: jdbc:postgresql://localhost:5433/yugabyte?user=yugabyte

# Or use psql
psql -h localhost -U yugabyte
```

### YEDIS (Redis-compatible)

```bash
# Port-forward to YEDIS service (if enabled)
kubectl port-forward svc/yb-yedis 6379:6379 -n data-plane

# Connect with redis-cli
redis-cli -h localhost
```

### Huginn (Payment Orchestrator) Integration

Huginn connects to YugabyteDB via internal headless service:

```
yb-tservers.data-plane.svc.cluster.local:9100
```

## Monitoring

### Prometheus Metrics

YugabyteDB exposes metrics on port 7100:

```bash
# Port-forward to metrics endpoint
kubectl port-forward svc/yb-tservers 7100:7100 -n data-plane

# Scrape metrics
curl -s http://localhost:7100/metrics | head -20
```

### Grafana Dashboards

Import pre-built YugabyteDB dashboards:

1. Access Grafana
2. Add Prometheus as data source (if not already added)
3. Import dashboard ID: `12114` (YugabyteDB Cluster Overview)
4. Import dashboard ID: `12115` (YugabyteDB Nodes)

### CloudWatch Logs

View EKS logs:

```bash
# Check pod logs
kubectl logs -f yb-tserver-0 -n data-plane -c yb-tserver

# Check pod events
kubectl describe pod yb-tserver-0 -n data-plane
```

## Testing

### Verify Multi-AZ Distribution

```bash
# Check pod distribution across AZs
kubectl get pods -n data-plane -o wide | grep yb-tserver

# Expected: TServers spread across different zones
```

### Create Test Table

```bash
ysqlsh -h localhost -U yugabyte

CREATE TABLE test_replication (
  id INT PRIMARY KEY,
  data TEXT
);

INSERT INTO test_replication VALUES (1, 'distributed');

-- Verify replication
SELECT count(*) FROM test_replication;
```

### Failover Test

```bash
# Kill a TServer pod
kubectl delete pod yb-tserver-0 -n data-plane

# Monitor recovery
kubectl logs -f yb-tserver-1 -n data-plane -c yb-tserver | grep "Raft:"

# Verify data integrity
ysqlsh -h localhost -U yugabyte -c "SELECT count(*) FROM test_replication;"
```

## Troubleshooting

### Pod stuck in Pending

```bash
# Check pod events
kubectl describe pod yb-tserver-0 -n data-plane

# Common causes:
# - Insufficient resources: scale node group
# - Pod anti-affinity violated: check node availability
# - Storage provisioning: check EBS CSI driver
```

### Replication Lag

```bash
# Check cluster status
kubectl port-forward svc/yb-masters 7000:7000 -n data-plane
curl -s http://localhost:7000/api/v1/cluster_config | jq '.tablet_servers'

# Check TServer logs for slowness
kubectl logs yb-tserver-0 -n data-plane -c yb-tserver --tail=100 | grep "Slow"
```

### Connection Refused

```bash
# Verify service exposure
kubectl get svc -n data-plane

# Check pod readiness
kubectl get pods -n data-plane -o jsonpath='{.items[].status.conditions[?(@.type=="Ready")].status}'

# Test internal connectivity
kubectl run -it --rm debug --image=ubuntu --restart=Never -n data-plane -- \
  bash -c "apt-get update && apt-get install -y postgresql-client && \
  psql -h yb-ysql.data-plane.svc.cluster.local -U yugabyte -c 'SELECT version();'"
```

## Upgrade

```bash
# Upgrade to newer version
helm upgrade yb-bifrost ./yb-bifrost \
  -n data-plane \
  -f yb-bifrost/values.yaml \
  -f yb-bifrost/values-prod.yaml
```

## Uninstall

```bash
# Remove Helm release
helm uninstall yb-bifrost -n data-plane

# Remove namespace and data
kubectl delete namespace data-plane
```

## References

- [YugabyteDB Documentation](https://docs.yugabyte.com/)
- [YugabyteDB Kubernetes Deployment](https://docs.yugabyte.com/latest/deploy/kubernetes/)
- [Helm Chart Upstream](https://github.com/yugabyte/charts)
- [Bifrost Architecture ADR-04](../../docs/architecture/Bifrost/ADR/ADR-BIFROST-04.md)
