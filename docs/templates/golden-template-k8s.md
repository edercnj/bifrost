# 🟩 Bifrost — Golden Template Kubernetes

Padrão oficial de manifestos K8s / Helm para serviços Go do Bifrost.

---

## 1. Objetivo

Garantir que todos os serviços Bifrost deployados em Kubernetes:

- usem a **mesma estrutura de manifests**;
- sigam **mesmo padrão de labels/annotations**;
- exponham healthchecks e métricas de forma consistente;
- sejam seguros (non-root, network policy, resource limits);
- sejam fáceis de observar via OTel.

---

## 2. Estrutura de Pastas (Helm)

Padrão recomendado para cada serviço:

```text
deploy/helm/bifrost-<service>/
  Chart.yaml
  values.yaml
  values-dev.yaml
  values-staging.yaml
  values-prod.yaml
  templates/
    deployment.yaml
    service.yaml
    hpa.yaml
    pdb.yaml
    configmap.yaml
    secret.yaml
    networkpolicy.yaml
    servicemonitor.yaml   # se estiver usando Prometheus Operator
```

Regra: a IA deve gerar **sempre** esse esqueleto para novos serviços.

---

## 3. Labels e Annotations

### 3.1. Labels obrigatórios (Deployment, Pod, Service)

```yaml
labels:
  app.kubernetes.io/name: {{ include "bifrost-service.name" . }}
  app.kubernetes.io/instance: {{ .Release.Name }}
  app.kubernetes.io/part-of: bifrost
  app.kubernetes.io/component: api # ou worker, sidecar
  bifrost.io/bounded-context: {{ .Values.bifrost.boundedContext }}
  bifrost.io/service: {{ .Values.bifrost.serviceName }}
  bifrost.io/stamp: {{ .Values.bifrost.stamp }}
  bifrost.io/tenant-mode: {{ .Values.bifrost.tenantMode }} # single|multi
```

### 3.2. Annotations recomendadas

- Para tracing e observabilidade:
  ```yaml
  annotations:
    instrumentation.opentelemetry.io/inject-nodejs: "false"
    instrumentation.opentelemetry.io/inject-go: "true"
  ```

- Para Prometheus (se não usar ServiceMonitor):

  ```yaml
  annotations:
    prometheus.io/scrape: "true"
    prometheus.io/port: "8080"
    prometheus.io/path: "/metrics"
  ```

---

## 4. Spec de Deployment Padrão

Trecho base:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "bifrost-service.fullname" . }}
  labels:
    {{- include "bifrost-service.labels" . | nindent 4 }}
spec:
  replicas: {{ .Values.replicaCount }}
  selector:
    matchLabels:
      app.kubernetes.io/name: {{ include "bifrost-service.name" . }}
      app.kubernetes.io/instance: {{ .Release.Name }}
  template:
    metadata:
      labels:
        {{- include "bifrost-service.labels" . | nindent 8 }}
      annotations:
        {{- toYaml .Values.podAnnotations | nindent 8 }}
    spec:
      serviceAccountName: {{ include "bifrost-service.serviceAccountName" . }}
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        runAsGroup: 1000
        fsGroup: 1000
      containers:
        - name: api
          image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
          imagePullPolicy: {{ .Values.image.pullPolicy }}
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
          ports:
            - name: http
              containerPort: 8080
          envFrom:
            - configMapRef:
                name: {{ include "bifrost-service.configMapName" . }}
            - secretRef:
                name: {{ include "bifrost-service.secretName" . }}
          readinessProbe:
            httpGet:
              path: /health/ready
              port: http
            initialDelaySeconds: 5
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health/live
              port: http
            initialDelaySeconds: 10
            periodSeconds: 20
          resources:
            {{- toYaml .Values.resources | nindent 12 }}
```

---

## 5. Service Padrão

```yaml
apiVersion: v1
kind: Service
metadata:
  name: {{ include "bifrost-service.fullname" . }}
  labels:
    {{- include "bifrost-service.labels" . | nindent 4 }}
spec:
  type: ClusterIP
  ports:
    - name: http
      port: 80
      targetPort: 8080
  selector:
    app.kubernetes.io/name: {{ include "bifrost-service.name" . }}
    app.kubernetes.io/instance: {{ .Release.Name }}
```

Se gRPC for exposto internamente, padrão:

- porta 9090, nome `grpc`.

---

## 6. HPA (Horizontal Pod Autoscaler)

Exemplo:

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: {{ include "bifrost-service.fullname" . }}
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: {{ include "bifrost-service.fullname" . }}
  minReplicas: {{ .Values.hpa.minReplicas }}
  maxReplicas: {{ .Values.hpa.maxReplicas }}
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: {{ .Values.hpa.targetCPUUtilizationPercentage }}
```

---

## 7. PodDisruptionBudget (PDB)

Padrão:

```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ include "bifrost-service.fullname" . }}
spec:
  minAvailable: {{ .Values.pdb.minAvailable }}
  selector:
    matchLabels:
      app.kubernetes.io/name: {{ include "bifrost-service.name" . }}
      app.kubernetes.io/instance: {{ .Release.Name }}
```

---

## 8. NetworkPolicy

Padrão: **default-deny** + allow específico.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ include "bifrost-service.fullname" . }}
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: {{ include "bifrost-service.name" . }}
  policyTypes:
    - Ingress
    - Egress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              istio: ingressgateway # exemplo
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              name: databases
        - namespaceSelector:
            matchLabels:
              name: observability
```

---

## 9. ConfigMap e Secret

- Config via ConfigMap (não sensível).
- Secrets só via provider seguro (ex.: External Secrets).

ConfigMap básico:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: {{ include "bifrost-service.configMapName" . }}
data:
  HTTP_PORT: "8080"
  GRPC_PORT: "9090"
```

---

## 10. Sidecars

Se forem necessários sidecars (ex.: OTel Collector agent, proxy, sidecar de cache):

- Devem ser definidos em `values.yaml` (ex.: `.Values.sidecars`).
- A IA nunca injeta sidecar “hardcoded” no template; sempre parametrizável.

---

## 11. Checklist para IA (K8s)

Todo novo serviço deve:

1. Usar este chart base ou estrutura idêntica.
2. Aplicar labels/annotations obrigatórias.
3. Expor `/health/live` e `/health/ready`.
4. Definir `resources.requests` e `resources.limits`.
5. Rodar como `runAsNonRoot`.
6. Ter NetworkPolicy padrão (default-deny + regras específicas).
7. Ser configurado via ConfigMap + Secret, nunca valores fixos no manifest.
