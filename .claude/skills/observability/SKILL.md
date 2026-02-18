---
name: observability-engineer
description: "Skill: Observability (OpenTelemetry) — Guia para instrumentação OpenTelemetry no simulador, cobrindo traces, métricas, logs e conformidade com Regra 18."
allowed-tools: Read, Write, Edit, Bash, Grep, Glob
argument-hint: "[STORY-NNN]"
context: fork
agent: general-purpose
disable-model-invocation: false
---

# Skill: Observability (OpenTelemetry)

## Descrição
Guia para instrumentação OpenTelemetry no simulador de autorizador.

## Extensão Quarkus
```xml
<dependency>
    <groupId>io.quarkus</groupId>
    <artifactId>quarkus-opentelemetry</artifactId>
</dependency>
```

## Traces — Como Instrumentar

### Automático (Quarkus auto-instruments)
- HTTP requests (JAX-RS)
- JDBC queries
- CDI bean methods (com `@WithSpan`)

### Manual (transações ISO 8583)
```java
@Inject Tracer tracer;

public TransactionResult processTransaction(IsoMessage msg) {
    Span span = tracer.spanBuilder("transaction.process")
        .setAttribute("iso.mti", msg.getMti())
        .setAttribute("iso.stan", msg.getStan())
        .startSpan();
    try (Scope scope = span.makeCurrent()) {
        // ... processing ...
        span.setAttribute("iso.response_code", result.responseCode());
        span.setStatus(StatusCode.OK);
        return result;
    } catch (Exception e) {
        span.setStatus(StatusCode.ERROR);
        span.recordException(e);
        throw e;
    } finally {
        span.end();
    }
}
```

### Sub-spans
```java
Span parseSpan = tracer.spanBuilder("message.parse")
    .setParent(Context.current())  // herda do span pai
    .startSpan();
```

## Metrics — Como Instrumentar
```java
@Inject Meter meter;

// Counter
LongCounter txCounter = meter.counterBuilder("simulator.transactions").build();
txCounter.add(1, Attributes.of(
    AttributeKey.stringKey("mti"), "1200",
    AttributeKey.stringKey("response_code"), "00"
));

// Histogram
DoubleHistogram duration = meter.histogramBuilder("simulator.transaction.duration")
    .setUnit("s").build();
duration.record(0.045, Attributes.of(...));

// UpDownCounter (gauge-like)
LongUpDownCounter connections = meter.upDownCounterBuilder("simulator.connections.active").build();
connections.add(1);   // connection opened
connections.add(-1);  // connection closed
```

## Logging — Correlação com Traces
```java
// Quarkus automaticamente injeta trace_id/span_id nos logs
// Basta usar SLF4J normalmente
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

log.info("Transaction processed: mti={}, rc={}", mti, rc);
// Output JSON incluirá trace_id e span_id automaticamente
```

## Health Checks
```java
@Liveness
@ApplicationScoped
public class AppLiveness implements HealthCheck {
    public HealthCheckResponse call() {
        return HealthCheckResponse.up("alive");
    }
}

@Readiness
@ApplicationScoped
public class DbReadiness implements HealthCheck {
    @Inject DataSource ds;
    public HealthCheckResponse call() {
        try (var conn = ds.getConnection()) {
            return HealthCheckResponse.up("db");
        } catch (Exception e) {
            return HealthCheckResponse.down("db");
        }
    }
}
```

## Configuração por Ambiente
```properties
# Dev (desabilitado)
%dev.quarkus.otel.enabled=false

# Test (desabilitado)
%test.quarkus.otel.enabled=false

# Prod (habilitado)
quarkus.otel.enabled=true
quarkus.otel.exporter.otlp.endpoint=${OTEL_ENDPOINT:http://otel-collector:4317}
quarkus.otel.service.name=authorizer-simulator
quarkus.otel.resource.attributes=service.version=0.1.0,deployment.environment=${ENV:prod}
quarkus.otel.traces.enabled=true
quarkus.otel.traces.sampler=parentbased_always_on
quarkus.otel.metrics.enabled=true
quarkus.otel.logs.enabled=true
```

## Spans Obrigatórios (Arquitetura)

Cada transação ISO 8583 DEVE criar esta árvore de spans:

```
[authorizer-simulator] transaction.process (ROOT)
├── [authorizer-simulator] message.parse
├── [authorizer-simulator] message.validate
│   ├── [authorizer-simulator] rule.cents-decision
│   ├── [authorizer-simulator] rule.mcc-validation
│   └── [authorizer-simulator] rule.timeout-check
├── [authorizer-simulator] transaction.persist
│   └── [postgresql] INSERT INTO simulator.transactions
├── [authorizer-simulator] message.pack
└── [authorizer-simulator] message.send
```

## Atributos Obrigatórios em Spans

| Atributo | Tipo | Exemplo | Obrigatório |
|----------|------|---------|------------|
| `iso.mti` | string | "1200" | ✅ Sempre |
| `iso.version` | string | "1993" | ✅ Sempre |
| `iso.stan` | string | "123456" | ✅ Sempre |
| `iso.response_code` | string | "00" | ✅ No span raiz |
| `merchant.id` | string | "123456789012345" | ✅ Se disponível |
| `terminal.id` | string | "12345678" | ✅ Se disponível |
| `transaction.amount_cents` | long | 10000 | ✅ Se disponível |
| `transaction.type` | string | "DEBIT_SALE" | ✅ Sempre |
| `error.type` | string | "TransactionProcessingException" | ❌ Apenas em erro |

## Atributos PROIBIDOS (dados sensíveis)

- ❌ `pan` (Primary Account Number)
- ❌ `pin_block`
- ❌ `cvv` / `cvc`
- ❌ `track_data`
- ❌ `card_expiry`

## Métricas Obrigatórias

| Nome | Tipo | Unidade | Tags |
|------|------|---------|------|
| `simulator.transactions` | Counter | 1 | mti, response_code, iso_version, type |
| `simulator.transaction.duration` | Histogram | seconds | mti, response_code |
| `simulator.connections.active` | UpDownCounter | 1 | protocol (tcp, http) |
| `simulator.timeout.simulations` | Counter | 1 | merchant_id, terminal_id |
| `simulator.messages.parsed` | Counter | 1 | mti, iso_version, status (ok, error) |
| `simulator.db.query.duration` | Histogram | seconds | query_type (insert, select, update) |
| `simulator.db.pool.active` | UpDownCounter | 1 | — |

## Logging Estruturado (JSON)

### Exemplo
```json
{
  "timestamp": "2026-02-16T14:30:00.123Z",
  "level": "INFO",
  "logger": "com.bifrost.simulator.domain.engine.CentsDecisionEngine",
  "message": "Transaction authorized",
  "trace_id": "abc123def456",
  "span_id": "789ghi012",
  "mdc": {
    "transaction_id": "1001",
    "mti": "1200",
    "merchant_id": "123456789012345",
    "terminal_id": "12345678"
  }
}
```

## Regras de Logging

- `DEBUG`: Detalhes de parsing, fields individuais
- `INFO`: Transação processada, merchant criado, conexão estabelecida
- `WARN`: Timeout simulado, campo opcional ausente, retry de conexão
- `ERROR`: Exceção, falha de parsing, erro de banco
- NUNCA logar: PAN completo, PIN, CVV, Track Data, credenciais

## Masking Sensível

```java
// Mascarar PAN antes de logar
public static String maskPan(String pan) {
    if (pan == null || pan.length() < 10) return "****";
    return pan.substring(0, 6) + "****" + pan.substring(pan.length() - 4);
}
```

## Health Checks (K8S Probes)

```yaml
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

startupProbe:
  httpGet:
    path: /q/health/started
    port: 8080
  initialDelaySeconds: 1
  periodSeconds: 2
  failureThreshold: 5
```

## Checklist de Review

- [ ] Spans criados para todas operações críticas
- [ ] Atributos obrigatórios em cada span (mti, stan, response_code, etc.)
- [ ] ZERO dados sensíveis em spans (PAN, PIN, CVV, track data)
- [ ] Métricas definidas com tags apropriadas
- [ ] Logging em JSON (produção) ou texto (dev)
- [ ] Log levels apropriados (DEBUG/INFO/WARN/ERROR)
- [ ] PAN mascarado em logs (123456****1234)
- [ ] Health checks implementados (@Liveness, @Readiness, @Startup)
- [ ] OpenTelemetry configurado via environment variables
- [ ] Sem hardcoding de OTEL_ENDPOINT
