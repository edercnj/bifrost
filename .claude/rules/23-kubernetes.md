# Regra 23 — Kubernetes Best Practices

## Principios
- **Cloud-Agnostic:** ZERO dependencias de cloud providers (AWS, GCP, Azure)
- **Kustomize:** Unica ferramenta de templating (NUNCA Helm)
- **Pod Security Standards:** Modo `restricted` obrigatorio
- **Least Privilege:** ServiceAccounts minimos, RBAC explicito
- **Imutabilidade:** Containers read-only filesystem, sem escrita em disco
- **Observabilidade:** Probes, metricas e logs padronizados

## Estrutura Kustomize

```
k8s/
├── base/                          # Manifests compartilhados
│   ├── kustomization.yaml
│   ├── namespace.yaml
│   ├── app/                       # Aplicacao principal
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   ├── configmap.yaml
│   │   ├── secret.yaml
│   │   ├── hpa.yaml
│   │   ├── pdb.yaml
│   │   ├── networkpolicy.yaml
│   │   └── serviceaccount.yaml
│   ├── database/                  # PostgreSQL StatefulSet
│   │   ├── statefulset.yaml
│   │   ├── service.yaml
│   │   ├── configmap.yaml
│   │   └── secret.yaml
│   └── observability/             # OpenTelemetry Collector
│       ├── otel-collector-deployment.yaml
│       ├── otel-collector-service.yaml
│       └── otel-collector-configmap.yaml
└── overlays/                      # Patches por ambiente
    ├── dev/
    │   └── kustomization.yaml
    ├── staging/
    │   └── kustomization.yaml
    └── prod/
        └── kustomization.yaml
```

## Labels Obrigatorias

Todos os recursos DEVEM ter estas labels:

```yaml
metadata:
  labels:
    app.kubernetes.io/name: authorizer-simulator
    app.kubernetes.io/instance: authorizer-simulator
    app.kubernetes.io/version: "0.1.0"
    app.kubernetes.io/component: api          # api | database | collector
    app.kubernetes.io/part-of: bifrost
    app.kubernetes.io/managed-by: kustomize
```

## Security Context — Restricted PSS

```yaml
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1001
    runAsGroup: 1001
    fsGroup: 1001
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: app
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop:
          - ALL
    volumeMounts:
    - name: tmp
      mountPath: /tmp
  volumes:
  - name: tmp
    emptyDir:
      sizeLimit: 64Mi
```

**Regras:**
- `runAsNonRoot: true` — SEMPRE
- `readOnlyRootFilesystem: true` — SEMPRE (usar emptyDir para /tmp)
- `allowPrivilegeEscalation: false` — SEMPRE
- `capabilities.drop: ["ALL"]` — SEMPRE
- `seccompProfile.type: RuntimeDefault` — SEMPRE

## Probes

### Aplicacao Quarkus Native
```yaml
startupProbe:
  httpGet:
    path: /q/health/started
    port: 8080
  initialDelaySeconds: 1
  periodSeconds: 2
  failureThreshold: 5

livenessProbe:
  httpGet:
    path: /q/health/live
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 10
  failureThreshold: 3

readinessProbe:
  httpGet:
    path: /q/health/ready
    port: 8080
  initialDelaySeconds: 3
  periodSeconds: 5
  failureThreshold: 3
```

### Aplicacao Quarkus JVM (dev overlay)
```yaml
startupProbe:
  httpGet:
    path: /q/health/started
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 5
  failureThreshold: 10

livenessProbe:
  httpGet:
    path: /q/health/live
    port: 8080
  initialDelaySeconds: 15
  periodSeconds: 10
  failureThreshold: 3

readinessProbe:
  httpGet:
    path: /q/health/ready
    port: 8080
  initialDelaySeconds: 10
  periodSeconds: 5
  failureThreshold: 3
```

### PostgreSQL
```yaml
livenessProbe:
  exec:
    command:
    - pg_isready
    - -U
    - simulator
  initialDelaySeconds: 15
  periodSeconds: 10
  failureThreshold: 3

readinessProbe:
  exec:
    command:
    - pg_isready
    - -U
    - simulator
  initialDelaySeconds: 5
  periodSeconds: 5
  failureThreshold: 3
```

## Resources e QoS por Ambiente

| Config | Dev (JVM) | Staging (Native) | Prod (Native) |
|--------|-----------|-------------------|----------------|
| Replicas | 1 | 2 | 3+ |
| Memory Request | 256Mi | 64Mi | 64Mi |
| Memory Limit | 512Mi | 128Mi | 128Mi |
| CPU Request | 250m | 100m | 200m |
| CPU Limit | 500m | 500m | 1000m |
| QoS Class | Burstable | Burstable | Burstable |

## StatefulSet para Databases

PostgreSQL DEVE usar StatefulSet com:
- Headless Service (`clusterIP: None`) para DNS estavel
- PVC com `storageClassName` configuravel (NUNCA hardcoded)
- `subPath: postgres` no volumeMount para evitar issue com `lost+found`
- Probes com `pg_isready`

## NetworkPolicy

Default-deny com allowlist explicita:
- App ingress: portas 8080 (HTTP) e 8583 (ISO 8583)
- App egress: PostgreSQL (5432), OTel Collector (4317), DNS (53)

## ConfigMap vs Secret

| Dado | Tipo | Exemplo |
|------|------|---------|
| Socket port, ISO version, OTel endpoint | ConfigMap | `SOCKET_PORT=8583` |
| DB URL, DB user, DB password | Secret | `DB_PASSWORD=simulator` |
| TLS certificates | Secret (type: tls) | — |
| Feature flags | ConfigMap | `OTEL_ENABLED=false` |

**Regra:** Credenciais SEMPRE em Secret, NUNCA em ConfigMap.

## ServiceAccount

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: authorizer-simulator
automountServiceAccountToken: false
```

## Graceful Shutdown

```yaml
spec:
  terminationGracePeriodSeconds: 30
  containers:
  - name: app
    lifecycle:
      preStop:
        exec:
          command: ["/bin/sh", "-c", "sleep 5"]
```

O `sleep 5` no preStop permite que o Service remova o pod dos endpoints antes de enviar SIGTERM.

## Anti-Padroes (PROIBIDO)

### Seguranca
- ❌ Container rodando como root
- ❌ `allowPrivilegeEscalation: true`
- ❌ Filesystem read-write sem necessidade
- ❌ `automountServiceAccountToken: true` sem necessidade
- ❌ Capabilities nao dropadas
- ❌ Credenciais em ConfigMap
- ❌ Secrets em plain text no repositorio

### Recursos
- ❌ Pods sem resource requests/limits
- ❌ Sem HPA em producao
- ❌ Sem PDB em producao

### Networking
- ❌ Service type LoadBalancer em base (cloud-specific)
- ❌ Sem NetworkPolicy (default allow-all)
- ❌ hostNetwork ou hostPort sem justificativa

### Database
- ❌ Deployment para database (usar StatefulSet)
- ❌ PVC sem storageClassName configuravel
- ❌ Credenciais DB hardcoded em manifests

### Geral
- ❌ Helm charts (usar Kustomize)
- ❌ Recursos especificos de cloud provider
- ❌ `latest` tag em imagens de producao
- ❌ Sem probes (liveness, readiness, startup)
- ❌ Sem graceful shutdown (preStop hook)
- ❌ Namespace `default`
- ❌ Manifests sem labels padronizadas
