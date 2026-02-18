# Regra 18 — Observabilidade (OpenTelemetry)

## Princípios
- **OpenTelemetry** como padrão ÚNICO (NUNCA Micrometer direto, NUNCA Jaeger SDK)
- **3 pilares:** Traces, Metrics, Logs — todos via OTLP
- **Vendor-agnostic:** Backend de coleta não é responsabilidade da aplicação
- **Dados sensíveis:** NUNCA em spans, métricas ou logs

## Stack
| Componente | Tecnologia |
|-----------|-----------|
| SDK | OpenTelemetry Java SDK (via Quarkus) |
| Exporter | OTLP gRPC (porta 4317) |
| Collector | OpenTelemetry Collector (K8S) |
| Traces Backend | Jaeger / Grafana Tempo (sugestão) |
| Metrics Backend | Prometheus / Grafana Mimir (sugestão) |
| Logs Backend | Loki / Elasticsearch (sugestão) |
| Dashboards | Grafana (sugestão) |

## Distributed Tracing

### Spans Obrigatórios
Cada transação ISO 8583 DEVE criar esta árvore de spans:
```
[authorizer-simulator] transaction.process (ROOT)
├── [authorizer-simulator] message.parse
├── [authorizer-simulator] message.validate
│   ├── [authorizer-simulator] rule.cents-decision
│   ├── [authorizer-simulator] rule.mcc-validation (se aplicável)
│   └── [authorizer-simulator] rule.timeout-check
├── [authorizer-simulator] transaction.persist
│   └── [postgresql] INSERT INTO simulator.transactions
├── [authorizer-simulator] message.pack
└── [authorizer-simulator] message.send
```

### Atributos Obrigatórios em Spans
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

### Atributos PROIBIDOS (dados sensíveis)
- ❌ `pan` (Primary Account Number)
- ❌ `pin_block`
- ❌ `cvv` / `cvc`
- ❌ `track_data`
- ❌ `card_expiry`

### Implementação
```java
@ApplicationScoped
public class TransactionTracer {
    @Inject
    Tracer tracer;

    public <T> T traceTransaction(String mti, String stan, Supplier<T> operation) {
        Span span = tracer.spanBuilder("transaction.process")
            .setAttribute("iso.mti", mti)
            .setAttribute("iso.stan", stan)
            .startSpan();
        try (Scope scope = span.makeCurrent()) {
            T result = operation.get();
            span.setStatus(StatusCode.OK);
            return result;
        } catch (Exception e) {
            span.setStatus(StatusCode.ERROR, e.getMessage());
            span.recordException(e);
            throw e;
        } finally {
            span.end();
        }
    }
}
```

## Métricas

### Métricas Obrigatórias
| Nome | Tipo | Unidade | Tags |
|------|------|---------|------|
| `simulator.transactions` | Counter | 1 | mti, response_code, iso_version, type |
| `simulator.transaction.duration` | Histogram | seconds | mti, response_code |
| `simulator.connections.active` | UpDownCounter | 1 | protocol (tcp, http) |
| `simulator.timeout.simulations` | Counter | 1 | merchant_id, terminal_id |
| `simulator.messages.parsed` | Counter | 1 | mti, iso_version, status (ok, error) |
| `simulator.db.query.duration` | Histogram | seconds | query_type (insert, select, update) |
| `simulator.db.pool.active` | UpDownCounter | 1 | — |

### Naming Convention
- Prefixo: `simulator.`
- Separador: `.` (ponto)
- snake_case para nomes compostos
- Unidades: `seconds`, `bytes`, `1` (contagem)

## Logging Estruturado

### Formato
JSON em produção, texto legível em dev.

### Campos Obrigatórios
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

### Regras de Logging
- `DEBUG`: Detalhes de parsing, fields individuais
- `INFO`: Transação processada, merchant criado, conexão estabelecida
- `WARN`: Timeout simulado, campo opcional ausente, retry de conexão
- `ERROR`: Exceção, falha de parsing, erro de banco
- NUNCA logar: PAN completo, PIN, CVV, Track Data, credenciais

### Masking
```java
// ✅ Mascarar PAN antes de logar
public static String maskPan(String pan) {
    if (pan == null || pan.length() < 10) return "****";
    return pan.substring(0, 6) + "****" + pan.substring(pan.length() - 4);
}
```

## Health Checks
```java
@Liveness
@ApplicationScoped
public class ApplicationLivenessCheck implements HealthCheck {
    @Override
    public HealthCheckResponse call() {
        return HealthCheckResponse.up("alive");
    }
}

@Readiness
@ApplicationScoped
public class DatabaseReadinessCheck implements HealthCheck {
    @Inject DataSource dataSource;

    @Override
    public HealthCheckResponse call() {
        try (Connection conn = dataSource.getConnection()) {
            return HealthCheckResponse.up("database");
        } catch (SQLException e) {
            return HealthCheckResponse.down("database");
        }
    }
}
```

## Configuração
```properties
# application.properties
quarkus.otel.enabled=true
quarkus.otel.exporter.otlp.endpoint=${OTEL_ENDPOINT:http://otel-collector:4317}
quarkus.otel.exporter.otlp.protocol=grpc
quarkus.otel.service.name=authorizer-simulator
quarkus.otel.resource.attributes=service.version=${APP_VERSION:0.1.0},deployment.environment=${ENV:dev}
quarkus.otel.traces.enabled=true
quarkus.otel.traces.sampler=parentbased_always_on
quarkus.otel.metrics.enabled=true
quarkus.otel.logs.enabled=true

# Logging JSON
quarkus.log.console.json=true
quarkus.log.console.json.additional-field."service".value=authorizer-simulator
```
