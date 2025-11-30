# 🟦 Bifrost — Golden Template Observability & OpenTelemetry

Padrão oficial para telemetria (logs, métricas e traces) no Bifrost usando OpenTelemetry.

---

## 1. Objetivo

- Padronizar uso de OTel em **código Go** (serviços).
- Padronizar **OTel Collector** (pipelines de ingestão).
- Garantir que todos os serviços Bifrost emitam telemetria consistente.

---

## 2. Componentes

1. **SDK OTel no serviço Go**:
   - Logging (quando usado).
   - Metrics.
   - Tracing.
2. **OTel Collector** (agent/daemon + gateway):
   - Recebe OTLP.
   - Faz processamento/batch.
   - Exporta para:
     - Prometheus (metrics),
     - Tempo/Jaeger/OTel backend (traces),
     - Loki/Elastic/etc (logs).
3. **Stack de visualização**:
   - Grafana, Jaeger/Tempo, etc. (detalhes ficam fora deste template).

---

## 3. Inicialização no Serviço Go (Padrão)

Local: `internal/platform/tracing`, `internal/platform/metrics`, `internal/platform/logging`.

Padrão de inicialização:

```go
func InitTelemetry(ctx context.Context, cfg TelemetryConfig) (func(context.Context) error, error) {
    // cria exporters OTLP para traces e metrics
    // registra tracer provider e meter provider
    // retorna função de shutdown
}
```

Chamado em `cmd/api/main.go`:

```go
shutdown, err := telemetry.InitTelemetry(ctx, cfg)
if err != nil {
    log.Fatalf("failed to init telemetry: %v", err)
}
defer shutdown(context.Background())
```

---

## 4. Conveções de Naming

### 4.1. Service

- `service.name` = `bifrost-<bounded-context>-<service>`

### 4.2. Métricas

Prefixo recomendado:

```text
bifrost_<bounded_context>_<service>_<metric_name>
```

Exemplos:

- `bifrost_payments_authservice_payments_authorized_total`
- `bifrost_ledger_writer_pending_events_gauge`

---

## 5. Atributos Obrigatórios em Traces e Logs

Cada span/log deve carregar, quando aplicável:

- `service.name`
- `service.version`
- `deployment.environment` (dev, staging, prod)
- `bifrost.bounded_context`
- `bifrost.service`
- `bifrost.stamp`
- `bifrost.tenant_mode`
- `bifrost.tenant_id` (quando houver)
- `http.method`, `http.route`, `http.status_code` (para spans HTTP)
- `rpc.system`, `rpc.service`, `rpc.method` (para gRPC)
- `db.system`, `db.name`, `db.statement` (sanitizado) (para spans de DB)

---

## 6. OTel Collector (K8s)

### 6.1. Implantação

- Geralmente como:
  - **DaemonSet** (para logs de node/pod),
  - **Deployment** (gateway de OTLP).

### 6.2. Configuração Básica (Exemplo Simplificado)

```yaml
receivers:
  otlp:
    protocols:
      http:
      grpc:

processors:
  batch:

exporters:
  prometheus:
    endpoint: "0.0.0.0:8889"
  otlp:
    endpoint: "tempo:4317"
    tls:
      insecure: true
  loki:
    endpoint: "http://loki:3100/loki/api/v1/push"

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [batch]
      exporters: [otlp]
    metrics:
      receivers: [otlp]
      processors: [batch]
      exporters: [prometheus]
    logs:
      receivers: [otlp]
      processors: [batch]
      exporters: [loki]
```

A IA não precisa gerar config completa, mas deve seguir esse modelo.

---

## 7. Logs via OTel

### 7.1. Padrão

- Logs estruturados, em JSON, enviados via OTLP para o Collector.
- Campos mínimos:
  - `severity`
  - `timestamp`
  - `body` (mensagem)
  - `attributes` com:
    - `service.name`
    - `bifrost.bounded_context`
    - `bifrost.service`
    - `correlation_id`
    - `trace_id`/`span_id` se existir.

### 7.2. Política

- Sem dados sensíveis (PAN, CVV, chaves, tokens).
- Erros devem ser logados com contexto suficiente, mas sem vazar segredos.

---

## 8. Integração com HTTP/gRPC

- Middleware/Interceptors devem criar spans automaticamente.
- Trace context (W3C) deve ser propagado via:
  - header `traceparent` (HTTP),
  - metadata gRPC.

---

## 9. Checklist para IA (Observability)

Ao gerar código ou manifests de observabilidade, a IA deve:

1. Configurar inicialização OTel (traces + metrics + logs, se aplicável).
2. Usar `service.name` consistente com naming Bifrost.
3. Incluir atributos obrigatórios nos spans/logs.
4. Garantir export via OTLP para Collector.
5. Nunca logar dados sensíveis.
