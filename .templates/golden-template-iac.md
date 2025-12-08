# 🧭 Bifrost — Golden Template IaC & Observability (v1.0)

Este documento integra:

- **Golden Template Terraform v2.0** (`golden-template-terraform.md`)
- **Golden Template Kubernetes v2.0** (`golden-template-k8s.md`)

e consolida as **melhores práticas de observabilidade para infraestrutura e aplicações** no ecossistema Bifrost, cobrindo o fluxo completo **IaC → K8s → Observabilidade**.

---

## 1. Objetivo

Garantir que toda a infraestrutura Bifrost (cloud + Kubernetes + serviços) seja:

- **Provisionada via IaC** (Terraform + Helm), de forma reprodutível;
- **Observável por padrão**, com métricas, logs e traces padronizados;
- **Monitorável de ponta a ponta**, da camada de nuvem até pods e filas;
- **Auditável**, com estados, mudanças e alarmes rastreáveis;
- **Segura**, usando padrões de segurança já descritos nos templates de Terraform e K8s.

Este arquivo **não substitui** os templates existentes, mas age como:

> “Camada de integração entre Terraform + K8s + Observability”

---

## 2. Relação com os Templates Existentes

### 2.1 Golden Template Terraform

Arquivo: `golden-template-terraform.md`

Responsável por:

- Estrutura de diretórios de IaC (`Bifrost/infra/terraform/global`, `platform`, `modules` e `{Component}/infra/terraform`);
- Remote state, versionamento de providers, tagging, segurança;
- Módulos padrão:
  - `network/`, `k8s-cluster/`, `rabbitmq/`, `yugabyte/`, `cache-dragonfly/`,
  - `auth-keycloak/`, `pki-svalinn/`, `object-storage/`, `bifrost-service/`,
  - **`observability/` (stack de métricas/monitoramento)**.

### 2.2 Golden Template Kubernetes

Arquivo: `golden-template-k8s.md`

Responsável por:

- Estrutura de charts Helm (`{Component}/infra/helm/bifrost-<service>/...`);
- Padrões de segurança (Pod Security Standards restricted);
- NetworkPolicy default-deny;
- HPA, PDB, Resources/QoS;
- **ServiceMonitor, métricas, tracing e logs estruturados**.

### 2.3 Este documento (IaC & Observability)

Responsável por:

- Explicitar **como Terraform e K8s trabalham juntos** para provisionar observabilidade;
- Definir **arquitetura de observabilidade** padrão do Bifrost;
- Definir **regras de instrumentação mínima** para:
  - infraestrutura,
  - plataformas de dados/mensageria,
  - serviços Bifrost (Huginn, Yggdrasil, etc.).

---

## 3. Arquitetura de Observabilidade do Bifrost (Visão Lógica)

### 3.1 Pilares

1. **Métricas**

   - Infraestrutura (cloud, nodes, storage, network);
   - Plataforma (K8s, RabbitMQ, Yugabyte, cache, gateways);
   - Aplicações (APIs, workers, sidecars, jobs).

2. **Logs**

   - Logs estruturados (JSON);
   - Coletados via DaemonSet/sidecar/agent centralizado;
   - Roteados para stack de log (Loki/Elastic/Outro).

3. **Traces**
   - Distribuídos, via OpenTelemetry;
   - Integrados com gateways, serviços e, quando possível, filas/mensageria.

### 3.2 Componentes mínimos

Provisionados via **Terraform + módulo `observability`**:

- **Prometheus** (scraping + regras de alerta);
- **Thanos** (ou outra solução) para retenção de longo prazo (opcional, mas recomendado);
- **Grafana** (dashboards, SLOs);
- **Alertmanager** (rota de alertas);
- Exporters de infra e plataforma (exemplos):
  - Node Exporter,
  - Kube-State-Metrics,
  - Exporter de RabbitMQ,
  - Exporter de Yugabyte,
  - Exporter de cache,
  - Blackbox-exporter (health externo).

Configurados via **K8s & Helm**, conforme `golden-template-k8s.md`:

- `ServiceMonitor` / `PodMonitor` para serviços;
- Labels e annotations para scraping e tracing;
- `NetworkPolicy` permitindo tráfego de observability para targets.

---

## 4. Boas Práticas de Observabilidade na Camada Terraform

### 4.1 Módulo `observability`

No `golden-template-terraform.md`, o módulo `modules/observability` deve ser responsável por:

- Provisionar:
  - Namespace(s) de observabilidade;
  - Releases Helm de Prometheus/Thanos/Grafana/Alertmanager;
  - Storage (PVCs, buckets S3, etc.) para séries temporais;
- Expor via `outputs`:
  - Endpoints de acesso (internal/cluster);
  - Credenciais (que serão armazenadas em Vault/Secrets Manager);
  - URLs de Grafana, query endpoints do Prometheus/Thanos.

**Regras:**

- O módulo `observability` **não** deve hardcodar configs de serviços:  
  ele oferece a stack; os serviços se expõem via ServiceMonitor/annotations.
- O módulo deve:
  - Usar os mesmos padrões de tags definidos no template Terraform;
  - Ser referenciado pela camada `platform/` (não por cada serviço diretamente).

### 4.2 Exporters criados por Terraform

Para recursos “fora” do K8s (como bancos gerenciados, redis gerenciado, gateways externos), o Terraform pode:

- Provisionar exporters em K8s (via Helm release ou manifests);
- Provisionar Security Groups/firewalls e endpoints para permitir que Prometheus scrape os exporters;
- Adicionar labels padronizadas aos recursos monitorados (`Project=Bifrost`, `Environment`, `BoundedContext`, `Service`, `Stamp`).

### 4.3 Tagging → Observabilidade & FinOps

Tags definidas no Terraform (`golden-template-terraform.md`) devem ser:

- Reutilizadas em dashboards de custo/usage (AWS Cost Explorer, GCP Billing, etc.);
- Correlacionáveis com labels de K8s:
  - `Environment` ↔ `bifrost.io/environment` (se definido);
  - `BoundedContext` ↔ `bifrost.io/bounded-context`;
  - `Service` ↔ `bifrost.io/service`;
  - `Stamp` ↔ `bifrost.io/stamp`.

Isso permite:

- Dashboards por serviço/contexto/stamp;
- SLOs e alertas multidimensionais;
- Correlação entre custo e métricas de uso.

### 4.4 Alertas de Infra Estruturais

Terraform deve criar (via rules files ou Helm values da stack de observability) alertas mínimos para:

- Nodes de K8s sem memória/CPU;
- Disco quase cheio (volumes, PVs, discos de banco);
- Falhas de scraping (targets down);
- Latência de API do K8s / health de control plane (quando exposto).

Essas regras podem ser versionadas junto com os módulos em `modules/observability/rules/`.

---

## 5. Boas Práticas de Observabilidade na Camada Kubernetes

### 5.1 Padrão de métricas em serviços Bifrost

No `golden-template-k8s.md`:

- Todo serviço deve expor métricas HTTP em `/metrics` (port configurável via `values.yaml`);
- A chart deve incluir um `ServiceMonitor` quando Prometheus Operator estiver presente.

Exemplo (template simplificado):

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: { { include "bifrost-service.fullname" . } }
  labels: { { - include "bifrost-service.labels" . | nindent 4 } }
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: { { include "bifrost-service.name" . } }
      app.kubernetes.io/instance: { { .Release.Name } }
  namespaceSelector:
    matchNames:
      - { { .Release.Namespace } }
  endpoints:
    - port: http
      path: /metrics
      interval: 15s
```

### 5.2 Labels para correlação

Os mesmos labels do template K8s devem ser usados como dimensões de métrica:

- `bifrost_io_bounded_context`
- `bifrost_io_service`
- `bifrost_io_stamp`
- `environment` (se exposto como label)

Se a aplicação emite métricas customizadas, recomenda-se:

- Incluir labels `{bounded_context="core", service="huginn", stamp="stamp-a"}` nas séries principais (ex.: `bifrost_http_requests_total`).

### 5.3 Tracing distribuído

Padrões do template K8s:

- Annotations de OTel para injeção de sidecar/agent;
- Configurar via `values.yaml`:
  - endpoint de collector (`otel-collector`),
  - sampling rate,
  - service.name (igual ao `bifrost.serviceName`).

Regras:

- Serviço deve propagar contextos de trace (W3C Trace Context: `traceparent`, `tracestate`);
- Gateways/API Gateway (Heimdall/Kong/etc.) devem iniciar/continuar spans;
- O tracing deve cobrir:
  - chamadas HTTP internas,
  - chamadas a RabbitMQ (quando possível via instrumentation),
  - chamadas a Yugabyte/DB (via client libs com tracing).

### 5.4 Logs estruturados

- Todos os serviços devem logar em JSON;
- Campos mínimos:
  - `timestamp`,
  - `level`,
  - `message`,
  - `service`,
  - `bounded_context`,
  - `stamp`,
  - `trace_id` (quando houver),
  - `span_id` (quando houver),
  - `environment`.

A stack de logs é orquestrada pela stack de observability (Terraform + Helm), mas o **padrão de log** nasce no código dos serviços – este documento define os campos mínimos.

---

## 6. Fluxo IaC → K8s → Observabilidade (Passo a Passo)

### 6.1 Camada Terraform (Infra/Platform)

1. Terraform (`Bifrost/infra/terraform/platform/`) usa:
   - `modules/network` → cria rede;
   - `modules/k8s-cluster` → cria cluster;
   - `modules/observability` → instala stack de observability (Prometheus, Grafana, etc.).
2. Terraform expõe via `outputs`:
   - Nome/endpoint do cluster;
   - Namespaces de observability;
   - Endpoints de Prometheus/Grafana;
   - Credenciais (armazenadas em Vault/Secrets Manager).

### 6.2 Camada Terraform (Services)

Para cada serviço (`{Component}/infra/terraform/`):

1. Cria namespaces, quotas, secrets base via módulo `bifrost-service`;
2. Pode instalar o chart Helm do serviço via provider `helm` (ou isso é feito por pipeline separado, mas a configuração vem do IaC);
3. Garante que o namespace do serviço tenha labels adequados (ex.: `bifrost.io/role=core-services`).

### 6.3 Camada K8s / Helm

O chart `deploy/helm/bifrost-<service>/`:

1. Define `Deployment` com padrões de segurança e probes;
2. Define `Service` + `ServiceMonitor`;
3. Define `NetworkPolicy` permitindo tráfego de observability para scrape;
4. Define `ConfigMap` com configurações de observabilidade (endpoints, level de log, etc.).

### 6.4 Stack de Observability

- Prometheus descobre alvos via:
  - `ServiceMonitor`/`PodMonitor` em namespaces relevantes;
  - Configs adicionais para exporters (via Helm values do módulo `observability`).
- Grafana carrega dashboards por:
  - provisioning via ConfigMap ou storage (versão controlada por Terraform);
  - dashboards com filtros por `bifrost.io/service`, `bifrost.io/bounded-context`, etc.
- Alertmanager recebe alertas baseados em:
  - regras definidas e versionadas junto à stack de observability (Terraform + files).

---

## 7. Melhores Práticas de Observabilidade Específicas do Bifrost

1. **Infra sempre com exporter**
   - Todo recurso crítico provisionado por Terraform deve ter caminho para métricas (direto ou via exporter).
2. **Nada em produção sem pelo menos:**
   - Probes (`liveness`, `readiness`);
   - Métricas básicas (HTTP/gRPC, worker jobs, filas);
   - Logs estruturados;
   - Alguma forma de tracing (nem que seja apenas inbound via gateway).
3. **Dashboards de “primeira classe” para:**
   - Huginn (orquestração/ingressos de transações);
   - Yggdrasil (roteamento, data mesh);
   - RabbitMQ (filas, DLQs, retries);
   - Yugabyte (latência, throughput, conflitos);
   - Cache (hit ratio, latência, saturação).
4. **Alertas orientados a SLO**
   - “Erro 5xx > X% por Y minutos”;
   - “Latência P95 acima de Zms por Y minutos”;
   - “Dead letter rate não-zero por Y minutos”;
   - “Fila crítica acima de N mensagens por Z minutos”.

---

## 8. Checklist para IA — IaC & Observabilidade Unificados

Quando a IA for gerar qualquer coisa relacionada a **infraestrutura + observabilidade**, deve verificar:

1. **Template correto**:

   - Terraform alinhado com `golden-template-terraform.md`;
   - K8s/Helm alinhado com `golden-template-k8s.md`.

2. **Stack de observabilidade**:

   - Sempre considerar o uso do módulo `modules/observability` em Terraform;
   - Nunca criar Prometheus/Grafana “soltos” em serviço individual sem motivo forte.

3. **ServiceMonitor/PodMonitor**:

   - Para qualquer serviço Bifrost que exponha `/metrics`, incluir ServiceMonitor;
   - Garantir labels consistentes nos `Service`/`Deployment`.

4. **Labels & Tags**:

   - Reutilizar tags de Terraform como labels de K8s (`BoundedContext`, `Service`, `Stamp`, `Environment`).

5. **Segurança + Observabilidade**:

   - `NetworkPolicy` deve permitir scraping de Prometheus e tráfego de tracing/logs;
   - Sem abrir o serviço para o cluster inteiro quando só observability precisa acessar.

6. **Alertas**:

   - Serviços core devem vir com um mínimo de regras de alerta (em arquivos versionados na stack de observability).

7. **Documentação**:
   - Incluir em README (ou comentário) o(s) dashboard(s) e alertas principais relacionados ao serviço ou módulo provisionado.

---

> Este documento deve ser versionado como `golden-template-iac-observability.md` e mantido lado a lado com `golden-template-terraform.md` e `golden-template-k8s.md` como o trio oficial de IaC + K8s + Observability do Bifrost.
