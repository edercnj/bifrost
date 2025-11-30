# Setup Monitoring - Configurar Monitoramento e Observabilidade

Configure logging, métricas, tracing e alertas para sua feature com observabilidade completa.

## Objetivo

Estabelecer observabilidade completa para uma feature com logs estruturados, métricas, tracing distribuído e alertas.

## Quando Usar

- Antes de fazer deploy em produção
- Para features críticas de negócio
- Quando há múltiplos serviços envolvidos
- Para debugging em produção
- Quando performance é crítica

## Processo de Setup

### Phase 1: Planejamento (Sequential)

- **Observability Engineer**:
  - Definir SLOs/SLIs
  - Identificar métricas críticas
  - Planejar strategy de logging
  - Planejar strategy de tracing
  - Alerting strategy

### Phase 2: Implementação (Sequential)

- **Observability Engineer**:
  - Configurar estrutura de logs
  - Setup métricas (Prometheus, etc)
  - Configurar distributed tracing
  - Criar dashboards
  - Definir alertas

### Phase 3: Validação (Sequential)

- **Observability Engineer**:
  - Testar logs
  - Validar métricas
  - Testar tracing
  - Testar alertas
  - Documentar queries

### Phase 4: Documentação (Sequential)

- **Observability Engineer**:
  - Runbooks para alerts
  - Query examples
  - Dashboard guide
  - Troubleshooting guide
  - SLO targets

## Entrada Esperada

### Opção 1: Simples
```bash
/setup-monitoring PROJ-123 "OAuth2 Service"
```

### Opção 2: Com tecnologias
```bash
/setup-monitoring PROJ-123 "OAuth2 Service"
---
Logging: ELK Stack
Metrics: Prometheus + Grafana
Tracing: Jaeger
Alerting: AlertManager + PagerDuty
---
```

### Opção 3: Completa
```bash
/setup-monitoring
---
Feature ID: PROJ-123
Service: OAuth2 Service
Expected Traffic: 1000 req/s
Critical User Journey: User login
SLO: 99.9% availability
Latency Target: p99 < 500ms
---
```

## Saída Esperada

### 1. Estrutura de Logs

```
STRUCTURED LOGGING FORMAT

Log Fields:
- timestamp: ISO 8601
- level: DEBUG, INFO, WARN, ERROR
- service: oauth2-service
- trace_id: Request correlation ID
- span_id: Operation within request
- user_id: User being authenticated
- action: operation being performed
- status: success/failure
- duration_ms: Operation time
- message: Human-readable message

Example:
{
  "timestamp": "2024-11-19T23:00:00Z",
  "level": "INFO",
  "service": "oauth2-service",
  "trace_id": "abc123def456",
  "user_id": "user-456",
  "action": "oauth.login",
  "provider": "google",
  "status": "success",
  "duration_ms": 145,
  "message": "User authenticated successfully"
}

Log Levels:
- DEBUG: Detailed troubleshooting
- INFO: Key business events
- WARN: Potential issues
- ERROR: Errors requiring attention

Retention: 7 days for errors, 1 day for info
```

### 2. Métricas

```
PROMETHEUS METRICS

Counters (cumulative):
- oauth2_requests_total{provider="google"}
- oauth2_errors_total{error_type="invalid_token"}
- oauth2_logins_total{success="true"}

Histograms (distributions):
- oauth2_request_duration_seconds (buckets: 0.01, 0.1, 0.5, 1.0)
- oauth2_token_generation_seconds
- oauth2_validation_seconds

Gauges (point-in-time):
- oauth2_active_sessions
- oauth2_active_tokens
- oauth2_refresh_token_pool_size

Scrape Interval: 30 seconds
Retention: 15 days
```

### 3. Distributed Tracing

```
JAEGER DISTRIBUTED TRACING

Traces for:
- User login flow (span per step)
- Token generation
- Token validation
- Token refresh

Sampling:
- 100% for errors
- 10% for success (adjust based on volume)
- 100% for slow requests (> 500ms)

Trace Context:
- trace_id: Generated at entry point
- span_id: Per operation
- Parent span ID: For hierarchical traces

Retention: 72 hours

Example Trace:
oauth.login (root span)
├── oauth.authorize (provider call)
├── oauth.token_exchange
│   ├── validate_request
│   └── generate_tokens
├── user.create_or_update
└── session.create
```

### 4. Dashboards

```
GRAFANA DASHBOARDS

1. Service Health Dashboard
Panels:
- Availability % (target: 99.9%)
- Error rate % (target: < 0.1%)
- Request rate (requests/sec)
- P50, P95, P99 latency

2. Business Metrics Dashboard
Panels:
- Logins by provider
- Success/failure ratio
- Token generation rate
- Active sessions

3. Resource Dashboard
Panels:
- CPU usage
- Memory usage
- Network I/O
- Disk usage

4. Debug Dashboard
Panels:
- Recent errors
- Slow requests
- Failed authentications
- Exception types

Refresh: Auto (30 seconds)
```

### 5. Alertas

```
ALERTMANAGER ALERTS

Critical Alerts (PagerDuty):
- Service down (no response for 2 minutes)
- Error rate > 5% for 5 minutes
- P99 latency > 2 seconds for 10 minutes

Major Alerts (Slack):
- Error rate > 1% for 10 minutes
- P99 latency > 1 second for 5 minutes
- High memory usage (> 80%)

Warning Alerts (Slack):
- High CPU usage (> 70%)
- Disk usage > 70%

Alert Rules:
- Sla.ErrorRate (5 minute rate)
- Sla.Latency (p99 calculated)
- Resource.Memory (instantaneous)

Runbooks: Links for each alert
Response Time: SLA defined per alert
```

### 6. SLOs/SLIs

```
SERVICE LEVEL OBJECTIVES (SLOs)

SLO: Availability
- Target: 99.9% uptime
- SLI: Successful requests / Total requests
- Alert: < 99.9% for 30 minutes

SLO: Latency
- Target: P99 < 500ms
- SLI: Requests with latency < 500ms
- Alert: > 50% of requests slow

SLO: Error Rate
- Target: < 0.1% error rate
- SLI: Failed requests / Total requests
- Alert: > 0.1% for 5 minutes

Window: 30 days rolling
```

## Boas Práticas

✅ **FAÇA:**
- Structured logging (JSON)
- Correlation IDs para tracing
- Semantic metric names
- Clear alert messages
- Runbooks para cada alert
- Test alerts regularly
- Document dashboards

❌ **NÃO FAÇA:**
- Logs não estruturados
- Muito cardinality em labels
- Alertas sem runbooks
- Alert fatigue (muitos alerts)
- Sem retention policy
- Sem backup de configs
- Sem SLO targets

## Quality Gates

```
✓ Logs estruturados e queryáveis
✓ Métricas coletadas
✓ Tracing distribuído funcional
✓ Dashboards criados
✓ Alerts configurados
✓ SLOs definidos
✓ Runbooks documentados
✓ Team treinado
```

## Instruções para Subagentes

```
Use this subagent sequentially:
- `use subagent observability-engineer for all phases`

The observability engineer will:
1. Plan SLOs and metrics
2. Configure logging and tracing
3. Create dashboards
4. Set up alerts
5. Document everything
```

## Dicas

1. **SLOs first**: Defina SLOs, depois métricas
2. **Logs estruturados**: JSON com contexto sempre
3. **Alertas úteis**: Apenas para problemas reais
4. **Dashboards**: Organize por use case
5. **Runbooks**: Um para cada alert
6. **Teste alerts**: Dispare manualmente
7. **Review regular**: Ajuste baseado em incidents

## Integração com /implement-feature

Use `/setup-monitoring` em Phase 5 do `/implement-feature`:
- Após código completo
- Antes de fazer deploy
- Garante observabilidade desde início
- Facilita debugging em produção

## Exemplo Completo

### Input
```bash
/setup-monitoring PROJ-123 "OAuth2 Service"
```

### Output (Summarized)
```
MONITORING SETUP COMPLETE

Feature: OAuth2 Service (PROJ-123)

Logging:
✅ ELK Stack configured
✅ Structured JSON logs
✅ 7-day retention
✅ Log dashboard created

Metrics:
✅ Prometheus scraper configured
✅ 15 key metrics defined
✅ Grafana dashboards created
✅ 15-day retention

Tracing:
✅ Jaeger configured
✅ Distributed tracing enabled
✅ 72-hour retention
✅ Trace dashboard created

Alerting:
✅ 5 alerts configured
✅ PagerDuty integration
✅ Slack integration
✅ Runbooks created

SLOs:
✅ Availability: 99.9%
✅ Latency P99: < 500ms
✅ Error Rate: < 0.1%

Team can now monitor and troubleshoot in production safely.

Dashboard: https://grafana.company.com/d/oauth2-service
Alerts: https://alertmanager.company.com
Logs: https://kibana.company.com/oauth2-service
```

---

Monitoring Setup Request:

$ARGUMENTS

(Forneça Feature ID e requisitos de observabilidade)
