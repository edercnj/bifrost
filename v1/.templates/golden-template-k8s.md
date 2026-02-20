# 🟩 Bifrost — Golden Template Kubernetes (v2.0)

Padrão oficial de manifestos Kubernetes / Helm Charts para serviços do Bifrost.

Aplicável a APIs, workers e sidecars implantados via Helm Charts.

---

## 1. Objetivo

- Padronizar estrutura dos charts Helm.
- Aplicar Pod Security Standards (restricted).
- Garantir observabilidade (metrics, tracing, logs).
- Fornecer base para segurança (RBAC mínimo, seccomp, rootless, NP).
- Suportar multi-tenant, multi-stamp e labels Bifrost.

---

## 2. Estrutura de Pastas

O Chart deve residir dentro da pasta de infraestrutura do componente:

```text
(Raiz do Componente, ex: Huginn/)
└── infra/
   └── helm/
       └── bifrost-<service>/       # Ex: bifrost-huginn
           ├── Chart.yaml
           ├── values.yaml          # Values padrao (DEV)
           ├── values-prod.yaml     # Overrides de Producao
           └── templates/
              ├── _helpers.tpl
              ├── deployment.yaml
              ├── service.yaml
              ├── ingress.yaml
              ├── hpa.yaml
              ├── serviceaccount.yaml
              └── ...
```

---

## 3. Labels e Annotations

### Labels Kubernetes + Bifrost

```yaml
labels:
  app.kubernetes.io/name: { { include "bifrost.name" . } }
  app.kubernetes.io/instance: { { .Release.Name } }
  app.kubernetes.io/part-of: bifrost
  app.kubernetes.io/managed-by: Helm

  bifrost.io/bounded-context: { { .Values.bifrost.boundedContext } }
  bifrost.io/service: { { .Values.bifrost.serviceName } }
  bifrost.io/stamp: { { .Values.bifrost.stamp } }
  bifrost.io/tenant-mode: { { .Values.bifrost.tenantMode } }
```

### Observabilidade

```yaml
annotations:
  instrumentation.opentelemetry.io/inject-go: "true"
  prometheus.io/scrape: "true"
  prometheus.io/port: "8080"
  prometheus.io/path: "/metrics"
```

---

## 4. Segurança — Deployment Padrão

- Non-root (UID/GID 1000)
- `readOnlyRootFilesystem: true`
- `allowPrivilegeEscalation: false`
- `seccompProfile: RuntimeDefault`
- Todas as `capabilities.drop: [ALL]`
- Token da SA não é montado automaticamente

---

## 5. Service

ClusterIP padrão para comunicação interna.

---

## 6. Ingress

TLS obrigatório em qualquer rota pública.

---

## 7. HPA

Usar autoscaling baseado em CPU/Memory e opcionalmente métricas customizadas.

---

## 8. PDB

Obrigatório para serviços críticos.

---

## 9. NetworkPolicy

Default deny egress/ingress, com exceções explícitas por namespace/serviço.

---

## 10. ConfigMap e Secret

- ConfigMap: apenas variáveis não sensíveis.
- Secrets: sempre via External Secrets.

---

## 11. RBAC e SA

- SA criada por serviço.
- Roles somente quando o pod precisa da API do K8s.
- Não montar token automaticamente.

---

## 12. Resources e QoS

Requests e limits obrigatórios.

---

## 13. Observabilidade

- ServiceMonitor para métricas Prometheus.
- Annotations para injeção de tracing com OTel.
- Logs estruturados.

---

## 14. values.yaml Modelo

```
image:
  repository: ghcr.io/bifrost/<service>
  tag: "v1.0.0"

bifrost:
  boundedContext: "core"
  serviceName: "<service>"
  stamp: "stamp-a"
  tenantMode: "multi"

ports:
  http: 8080
  grpc: 9090

hpa:
  enabled: true
  minReplicas: 2
  maxReplicas: 10

resources:
  requests:
    cpu: 100m
    memory: 256Mi
  limits:
    cpu: 500m
    memory: 512Mi
```

---

## 15. Checklist para IA

- Sempre gerar o chart com a estrutura recomendada.
- Usar Deployment seguro (restricted).
- Adicionar probes.
- Adicionar NP default-deny.
- Configurar observabilidade.
- Aplicar labels e annotations Bifrost.
- Utilizar External Secrets.
- Adotar Requests/Limits, HPA e PDB.

---

Golden Template Kubernetes v2.0
