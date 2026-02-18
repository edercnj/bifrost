# Regra 19 — DevOps e Infraestrutura

## Princípios
- **Cloud-Agnostic:** ZERO dependências de cloud providers
- **Kubernetes-Native:** Usar apenas recursos nativos K8S
- **Quarkus Native:** Produção SEMPRE com build nativo
- **Infrastructure as Code:** Tudo versionado no Git
- **Observabilidade:** OpenTelemetry Collector no cluster

## Docker

### Arquivos Docker Obrigatórios
```
src/main/docker/
├── Dockerfile.jvm              → Dev/Test (JVM mode)
├── Dockerfile.native           → Staging/Produção (Native)
└── Dockerfile.native-micro     → Produção otimizada (distroless)
```

### Regras de Container
- Multi-stage build SEMPRE
- Non-root user (USER 1001)
- Labels OCI padrão (org.opencontainers.image.*)
- HEALTHCHECK instruction
- Apenas portas necessárias expostas (8080, 8583)
- Sem ferramentas de debug em produção

### Tagging Strategy
```
authorizer-simulator:latest           → última build (dev)
authorizer-simulator:v0.1.0           → versão semântica
authorizer-simulator:v0.1.0-native    → build nativo
authorizer-simulator:sha-abc123       → commit SHA (CI)
```

## Kubernetes

### Estrutura Kustomize
```
k8s/
├── base/
│   ├── kustomization.yaml
│   ├── namespace.yaml
│   ├── app/
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   ├── configmap.yaml
│   │   ├── secret.yaml
│   │   └── hpa.yaml
│   ├── database/
│   │   ├── statefulset.yaml
│   │   ├── service.yaml
│   │   ├── configmap.yaml
│   │   ├── secret.yaml
│   │   └── pvc.yaml
│   └── observability/
│       ├── otel-collector-deployment.yaml
│       ├── otel-collector-service.yaml
│       └── otel-collector-configmap.yaml
└── overlays/
    ├── dev/
    │   ├── kustomization.yaml
    │   └── patches/
    ├── staging/
    │   ├── kustomization.yaml
    │   └── patches/
    └── prod/
        ├── kustomization.yaml
        └── patches/
```

### Configuração por Ambiente
| Config | Dev | Staging | Prod |
|--------|-----|---------|------|
| Réplicas | 1 | 2 | 3+ |
| Build | JVM | Native | Native |
| Memory Request | 256Mi | 64Mi | 64Mi |
| Memory Limit | 512Mi | 128Mi | 128Mi |
| CPU Request | 250m | 100m | 200m |
| DB | PostgreSQL local | StatefulSet | StatefulSet |
| OTel | Desabilitado | Habilitado | Habilitado |
| Log Format | Text | JSON | JSON |

### Probes
```yaml
livenessProbe:
  httpGet:
    path: /q/health/live
    port: 8080
  initialDelaySeconds: 5      # native = rápido
  periodSeconds: 10
  failureThreshold: 3

readinessProbe:
  httpGet:
    path: /q/health/ready
    port: 8080
  initialDelaySeconds: 3
  periodSeconds: 5

startupProbe:
  httpGet:
    path: /q/health/started
    port: 8080
  initialDelaySeconds: 1      # native inicia em < 100ms
  periodSeconds: 2
  failureThreshold: 5
```

### HPA (Horizontal Pod Autoscaler)
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: authorizer-simulator
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: authorizer-simulator
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
```

## Docker Compose (Dev Local)
```yaml
version: '3.8'
services:
  simulator:
    build:
      context: .
      dockerfile: src/main/docker/Dockerfile.jvm
    ports:
      - "8080:8080"
      - "8583:8583"
    environment:
      DB_URL: jdbc:postgresql://db:5432/simulator
      DB_USER: simulator
      DB_PASSWORD: simulator
    depends_on:
      db:
        condition: service_healthy

  db:
    image: postgres:16-alpine
    ports:
      - "5432:5432"
    environment:
      POSTGRES_DB: simulator
      POSTGRES_USER: simulator
      POSTGRES_PASSWORD: simulator
    volumes:
      - pgdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U simulator"]
      interval: 5s
      timeout: 5s
      retries: 5

  otel-collector:
    image: otel/opentelemetry-collector-contrib:latest
    ports:
      - "4317:4317"
      - "4318:4318"
    profiles:
      - observability

volumes:
  pgdata:
```

## Checklist de Deploy
- [ ] Build nativo sem erros
- [ ] Docker image criada e testada
- [ ] K8S manifests validados (`kubectl apply --dry-run=client`)
- [ ] Probes respondendo
- [ ] Métricas expostas em /q/metrics
- [ ] Logs em JSON
- [ ] Secrets configurados (não hardcoded)
- [ ] HPA configurado
- [ ] PDB configurado
