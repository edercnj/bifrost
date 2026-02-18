# Regra 07 — Infraestrutura (K8S, Docker, PostgreSQL)

## Docker

### Multi-Stage Build
```dockerfile
# Build stage
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml .
RUN mvn dependency:go-offline
COPY src ./src
RUN mvn package -DskipTests

# Runtime stage
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
COPY --from=build /app/target/quarkus-app/ ./
EXPOSE 8080 8583
ENTRYPOINT ["java", "-jar", "quarkus-run.jar"]
```

### Quarkus Native Build (Produção)
```dockerfile
# Native Build stage (using Mandrel)
FROM quay.io/quarkus/ubi-quarkus-mandrel-builder-image:jdk-21 AS native-build
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN ./mvnw package -Dnative -DskipTests \
    -Dquarkus.native.additional-build-args="--initialize-at-build-time"

# Native Runtime stage (minimal image)
FROM quay.io/quarkus/quarkus-micro-image:2.0
WORKDIR /app
COPY --from=native-build /app/target/*-runner /app/application
RUN chmod 775 /app/application
EXPOSE 8080 8583
USER 1001
ENTRYPOINT ["./application", "-Dquarkus.http.host=0.0.0.0"]
```

### Regras de Build
| Ambiente | Build | Imagem Base | Startup |
|----------|-------|-------------|---------|
| Dev | JVM (hot reload) | eclipse-temurin:21-jre-alpine | ~2s |
| Test/CI | JVM | eclipse-temurin:21-jre-alpine | ~2s |
| Staging | Native | quarkus-micro-image | < 100ms |
| **Produção** | **Native** | **quarkus-micro-image** | **< 100ms** |

> **REGRA:** Em produção, SEMPRE usar build nativo. JVM apenas para dev/test.

### Regras Docker
- SEMPRE usar multi-stage build
- Imagem base de runtime: `eclipse-temurin:21-jre-alpine` (mínimo footprint)
- Expor porta 8080 (REST API) e 8583 (TCP ISO 8583)
- Health check via `/q/health` (Quarkus SmallRye Health)
- Não rodar como root (usar USER 1001)
- Labels OCI padrão

## Kubernetes

### Princípios Cloud-Agnostic
- **NENHUM** recurso específico de cloud provider (LoadBalancer type pode ser alterado por overlay)
- **NENHUM** operador proprietário (ex: AWS RDS Operator)
- Usar apenas recursos nativos K8S: Deployment, Service, ConfigMap, Secret, StatefulSet, PVC
- PersistentVolumeClaim com `storageClassName` configurável (não hardcoded)

### Estrutura de Manifests
```
k8s/
├── base/
│   ├── namespace.yaml
│   ├── app/
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   ├── configmap.yaml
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
    │   └── kustomization.yaml
    ├── staging/
    │   └── kustomization.yaml
    └── prod/
        └── kustomization.yaml
```

### Aplicação (Deployment)
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: authorizer-simulator
spec:
  replicas: 2
  strategy:
    type: RollingUpdate
  template:
    spec:
      containers:
      - name: authorizer-simulator
        resources:
          requests:
            memory: "64Mi"
            cpu: "100m"
          limits:
            memory: "128Mi"
            cpu: "500m"
        livenessProbe:
          httpGet:
            path: /q/health/live
            port: 8080
          initialDelaySeconds: 10
        readinessProbe:
          httpGet:
            path: /q/health/ready
            port: 8080
          initialDelaySeconds: 5
        ports:
        - containerPort: 8080
          name: http
        - containerPort: 8583
          name: iso8583
```

### PostgreSQL (StatefulSet)
```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: postgresql
spec:
  serviceName: postgresql
  replicas: 1
  template:
    spec:
      containers:
      - name: postgresql
        image: postgres:16-alpine
        ports:
        - containerPort: 5432
        volumeMounts:
        - name: pgdata
          mountPath: /var/lib/postgresql/data
  volumeClaimTemplates:
  - metadata:
      name: pgdata
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 5Gi
```

### Configuração Externalizada
- **ConfigMap** para: configurações da aplicação, feature flags, regras de negócio
- **Secret** para: credenciais de banco, API keys
- **Environment Variables** mapeadas via Quarkus config:
  ```properties
  quarkus.datasource.jdbc.url=${DB_URL:jdbc:postgresql://postgresql:5432/simulator}
  quarkus.datasource.username=${DB_USER:simulator}
  quarkus.datasource.password=${DB_PASSWORD:simulator}
  simulator.socket.port=${SOCKET_PORT:8583}
  simulator.socket.timeout=${SOCKET_TIMEOUT:30}
  ```

## PostgreSQL

### Flyway Migrations
- Localização: `src/main/resources/db/migration/`
- Naming: `V{version}__{description}.sql`
  - Exemplo: `V1__create_transaction_table.sql`
  - Exemplo: `V2__create_merchant_terminal_tables.sql`
- NUNCA alterar uma migration já aplicada — criar nova migration
- SEMPRE usar transações explícitas em migrations

### Schema Padrão
```sql
-- Todas as tabelas no schema 'simulator'
CREATE SCHEMA IF NOT EXISTS simulator;

-- Timestamp columns padrão
created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
```

### Connection Pool
```properties
quarkus.datasource.jdbc.min-size=5
quarkus.datasource.jdbc.max-size=20
quarkus.datasource.jdbc.acquisition-timeout=5S
```

## Observabilidade (OpenTelemetry)

### Stack de Observabilidade
| Pilar | Tecnologia | Backend (sugestão) |
|-------|-----------|-------------------|
| Traces | OpenTelemetry SDK + OTLP Exporter | Jaeger / Tempo |
| Metrics | OpenTelemetry SDK + OTLP Exporter | Prometheus / Mimir |
| Logs | OpenTelemetry SDK + SLF4J Bridge | Loki / Elasticsearch |
| Health | SmallRye Health (Quarkus) | Kubernetes Probes |

> **REGRA:** Usar OpenTelemetry como padrão ÚNICO de instrumentação. NUNCA usar APIs proprietárias de observabilidade (Micrometer direto, Jaeger SDK, etc.)

### Configuração Quarkus
```properties
# OpenTelemetry
quarkus.otel.enabled=true
quarkus.otel.exporter.otlp.endpoint=http://otel-collector:4317
quarkus.otel.exporter.otlp.protocol=grpc
quarkus.otel.service.name=authorizer-simulator
quarkus.otel.resource.attributes=service.version=0.1.0,deployment.environment=${ENV:dev}

# Traces
quarkus.otel.traces.enabled=true
quarkus.otel.traces.sampler=parentbased_always_on

# Metrics
quarkus.otel.metrics.enabled=true

# Logs (via SLF4J bridge)
quarkus.otel.logs.enabled=true
quarkus.log.handler.open-telemetry.enabled=true
```

### Health Checks
- **Liveness:** `/q/health/live` — aplicação está rodando
- **Readiness:** `/q/health/ready` — DB conectado + socket listening
- **Startup:** `/q/health/started` — aplicação terminou startup

### Métricas Customizadas (via OpenTelemetry API)
```java
// ✅ CORRETO — Usar OpenTelemetry API diretamente
@ApplicationScoped
public class TransactionMetrics {
    private final Meter meter;
    private final LongCounter transactionCounter;
    private final DoubleHistogram transactionDuration;
    private final LongUpDownCounter activeConnections;

    @Inject
    public TransactionMetrics(Meter meter) {
        this.meter = meter;
        this.transactionCounter = meter.counterBuilder("simulator.transactions")
            .setDescription("Total transactions processed")
            .build();
        this.transactionDuration = meter.histogramBuilder("simulator.transaction.duration")
            .setDescription("Transaction processing duration in seconds")
            .setUnit("s")
            .build();
        this.activeConnections = meter.upDownCounterBuilder("simulator.connections.active")
            .setDescription("Active TCP connections")
            .build();
    }
}
```

### Métricas Obrigatórias
| Nome | Tipo | Tags | Descrição |
|------|------|------|-----------|
| `simulator.transactions` | Counter | mti, response_code, iso_version | Total de transações |
| `simulator.transaction.duration` | Histogram | mti, response_code | Duração do processamento |
| `simulator.connections.active` | UpDownCounter | protocol | Conexões TCP ativas |
| `simulator.timeout.simulations` | Counter | tid, mid | Timeouts simulados |
| `simulator.db.query.duration` | Histogram | query_type | Duração de queries SQL |

### Distributed Tracing
- Cada transação ISO 8583 cria um **span raiz**
- Sub-spans para: parsing, validation, decision, persistence, packing
- Span attributes obrigatórios: `mti`, `stan`, `response_code`, `merchant_id`
- **NUNCA** incluir PAN, PIN ou dados sensíveis em spans

### Logging Estruturado
- JSON format em produção (integrado ao OpenTelemetry Logs)
- Campos obrigatórios: timestamp, level, logger, message, trace_id, span_id, mdc (transaction_id, mti, mid)
- Correlação automática: `trace_id` e `span_id` em cada log line
- PAN e dados sensíveis NUNCA nos logs (usar masking)

### Kubernetes — OpenTelemetry Collector
```yaml
# k8s/base/observability/otel-collector.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: otel-collector
spec:
  replicas: 1
  template:
    spec:
      containers:
      - name: otel-collector
        image: otel/opentelemetry-collector-contrib:latest
        ports:
        - containerPort: 4317  # gRPC OTLP
          name: otlp-grpc
        - containerPort: 4318  # HTTP OTLP
          name: otlp-http
        - containerPort: 8889  # Prometheus metrics
          name: prometheus
```
