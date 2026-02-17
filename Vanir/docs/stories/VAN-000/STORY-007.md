# VAN-000 / STORY-007: Observabilidade (PII Redaction, SLIs/SLOs)

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Blocked By:** All stories
**Autor:** Eder
**Estimativa:** 5 SP

## Objetivo

Implementar observabilidade de classe empresarial:
- **PII Redaction** (RULE-VAN-03): Mascarar dados sensíveis em logs, traces, metrics
- **SLIs/SLOs**: Definir e medir Service Level Indicators
- **OpenTelemetry**: Traces distribuídos, métricas customizadas
- **Audit Logging**: Registro de todas as operações de compliance (KYB, revogação, etc.)

Stack: **OpenTelemetry SDK, SLF4J, gRPC OTLP**

## Especificação

### PII Redaction (RULE-VAN-03)

```java
@ApplicationScoped
public class PIIRedactionFilter {

    public String redactMerchantData(String input) {
        return input
            .replaceAll("\\d{2}\\.\\d{3}\\.\\d{3}/\\d{4}-\\d{2}", "XX.XXX.XXX/****-XX")  // CNPJ
            .replaceAll("\\d{3}\\.\\d{3}\\.\\d{3}-\\d{2}", "XXX.XXX.XXX-XX")             // CPF
            .replaceAll("[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}", "***@***.***") // email
            .replaceAll("\\+\\d{2}\\d{8,9}", "+55***-****");  // phone
    }

    public String redactDevice(String pan) {
        if (pan == null || pan.length() < 13) return "****";
        return pan.substring(0, 6) + "****" + pan.substring(pan.length() - 4);
    }
}

// Usage in log4j config
<PatternLayout>
    <Pattern>%d{ISO8601} %-5p %c{1} - %msg%n</Pattern>
    <ScriptAppender name="PIIFilter">
        // Strip PII before writing to log file
    </ScriptAppender>
</PatternLayout>
```

### OpenTelemetry Instrumentation

```java
@ApplicationScoped
public class MerchantTracing {

    @Inject Tracer tracer;
    @Inject Meter meter;

    private final LongCounter merchantCreated;
    private final LongCounter merchantSuspended;
    private final DoubleHistogram merchantProvisioningDuration;

    public MerchantTracing(Meter meter) {
        this.merchantCreated = meter.counterBuilder("vanir.merchant.created")
            .setDescription("Total merchants created")
            .build();

        this.merchantSuspended = meter.counterBuilder("vanir.merchant.suspended")
            .setDescription("Total merchants suspended")
            .build();

        this.merchantProvisioningDuration = meter.histogramBuilder("vanir.merchant.provisioning.duration")
            .setDescription("Time to provision device certificate")
            .setUnit("s")
            .build();
    }

    public <T> T traceMerchantCreation(String mid, Supplier<T> operation) {
        Span span = tracer.spanBuilder("merchant.create")
            .setAttribute("merchant.mid", mid)  // OK (MID is not PII)
            .startSpan();

        try (Scope scope = span.makeCurrent()) {
            T result = operation.get();
            merchantCreated.add(1);
            span.setStatus(StatusCode.OK);
            return result;
        } catch (Exception e) {
            span.setStatus(StatusCode.ERROR, e.getMessage());
            throw e;
        } finally {
            span.end();
        }
    }

    public void recordDeviceProvisioningTime(long durationMs) {
        merchantProvisioningDuration.record(durationMs / 1000.0);
    }
}
```

### SLIs and SLOs

```yaml
# SLI: Service Level Indicator
sli:
  merchant_creation_latency:
    description: "P99 latency for merchant creation"
    metric: "vanir.merchant.create.duration"
    percentile: 99
    target: 500ms

  device_provisioning_success_rate:
    description: "Percentage of device provisioning that succeed"
    metric: "vanir.device.provisioning.success"
    target: 99.9%

  kybEvaluationLatency:
    description: "P95 latency for KYB evaluation"
    metric: "vanir.kyb.evaluation.duration"
    percentile: 95
    target: 2000ms

  certificateRevocationLatency:
    description: "P99 latency for certificate revocation"
    metric: "vanir.certificate.revocation.duration"
    percentile: 99
    target: 1000ms

# SLO: Service Level Objective (what we promise)
slo:
  merchant_creation_availability:
    sli: merchant_creation_latency
    description: "99% of merchant creations complete in < 500ms"
    target: 99%
    window: 30days

  device_provisioning_reliability:
    sli: device_provisioning_success_rate
    description: "Device provisioning success rate ≥ 99.9%"
    target: 99.9%
    window: 30days
```

### Audit Logging

```java
@ApplicationScoped
public class ComplianceAuditLog {

    @Inject Tracer tracer;

    public void logMerchantStatusChange(
        String merchantId,
        String fromStatus,
        String toStatus,
        String reason,
        String actor
    ) {
        var span = tracer.spanBuilder("audit.merchant.status_change")
            .setAttribute("merchant.id", merchantId)
            .setAttribute("from_status", fromStatus)
            .setAttribute("to_status", toStatus)
            .setAttribute("reason", reason)
            .setAttribute("actor", actor)
            .setAttribute("timestamp", Instant.now().toString())
            .startSpan();

        try (Scope scope = span.makeCurrent()) {
            // Log to structured audit log (immutable, encrypted)
            auditLogRepository.save(new AuditLogEntry(
                UUID.randomUUID(),
                "MerchantStatusChange",
                merchantId,
                Map.of(
                    "from_status", fromStatus,
                    "to_status", toStatus,
                    "reason", reason,
                    "actor", actor
                ),
                Instant.now()
            ));

            // Also send to Splunk / ELK for real-time alerting
            sendToAuditSink(fromStatus, toStatus, reason, actor);

        } finally {
            span.end();
        }
    }

    public void logKYBDecision(
        String merchantId,
        String decision,   // AUTO_APPROVE, AUTO_DENY, REVIEW
        Double riskScore,
        String reason
    ) {
        auditLogRepository.save(new AuditLogEntry(
            UUID.randomUUID(),
            "KYBDecision",
            merchantId,
            Map.of(
                "decision", decision,
                "risk_score", String.valueOf(riskScore),
                "reason", reason
            ),
            Instant.now()
        ));
    }

    public void logCertificateRevocation(
        String deviceId,
        String certificateSerialNumber,
        String reason,
        String revokedBy
    ) {
        auditLogRepository.save(new AuditLogEntry(
            UUID.randomUUID(),
            "CertificateRevocation",
            deviceId,
            Map.of(
                "certificate_serial", certificateSerialNumber,
                "reason", reason,
                "revoked_by", revokedBy
            ),
            Instant.now()
        ));
    }
}
```

### Health Checks

```java
@Readiness
@ApplicationScoped
public class DatabaseHealthCheck implements HealthCheck {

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

@Readiness
@ApplicationScoped
public class YugabyteDBHealthCheck implements HealthCheck {

    @Inject DataSource dataSource;

    @Override
    public HealthCheckResponse call() {
        try (Connection conn = dataSource.getConnection();
             Statement stmt = conn.createStatement()) {
            stmt.executeQuery("SELECT 1");
            return HealthCheckResponse.up("yugabyte");
        } catch (SQLException e) {
            return HealthCheckResponse.down("yugabyte").withData("reason", e.getMessage());
        }
    }
}

@Readiness
@ApplicationScoped
public class RabbitMQHealthCheck implements HealthCheck {

    @Inject RabbitTemplate rabbitTemplate;

    @Override
    public HealthCheckResponse call() {
        try {
            rabbitTemplate.convertAndSend("health-check-exchange", "health-check", "ping");
            return HealthCheckResponse.up("rabbitmq");
        } catch (Exception e) {
            return HealthCheckResponse.down("rabbitmq");
        }
    }
}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Observabilidade Vanir

  Scenario: PII is redacted in logs
    Given a Merchant with CNPJ "12.345.678/0001-99" and email "test@example.com"
    When I query logs for this merchant
    Then CNPJ appears as "XX.XXX.XXX/****-99"
    And email appears as "***@***.***"
    And PAN never appears (omitted entirely)

  Scenario: Trace includes merchant creation flow
    Given I POST /api/v1/merchants with valid request
    When trace is collected in Jaeger
    Then root span is "merchant.create"
    And child spans include:
      | span.name |
      | merchant.validate |
      | database.insert |
      | event.publish |
      | kyb.initiate |

  Scenario: Metrics are recorded for merchant operations
    Given 100 merchant creations completed
    When I query Prometheus for "vanir.merchant.created"
    Then metric shows value = 100
    And latency histogram shows p99 < 500ms

  Scenario: Audit log records all compliance decisions
    Given a Merchant suspended for "Fraudulent activity"
    When I query audit log
    Then entry shows:
      | field | value |
      | event_type | MerchantStatusChange |
      | to_status | SUSPENDED |
      | reason | Fraudulent activity |
      | actor | compliance-officer-123 |
      | timestamp | ISO8601 |

  Scenario: Health checks pass when all systems healthy
    Given all databases and services are running
    When I GET /q/health/ready
    Then response status is 200 OK
    And response.checks includes:
      | check |
      | database |
      | yugabyte |
      | rabbitmq |
```

## Sub-tarefas

1. **[VAN-007-A]** Implement PIIRedactionFilter
2. **[VAN-007-B]** Instrument domain model with OpenTelemetry
3. **[VAN-007-C]** Configure OpenTelemetry exporters (gRPC → Jaeger)
4. **[VAN-007-D]** Define and validate SLIs/SLOs
5. **[VAN-007-E]** Implement ComplianceAuditLog service
6. **[VAN-007-F]** Implement health checks (database, message queue, etc.)
7. **[VAN-007-G]** Create Prometheus dashboards
8. **[VAN-007-H]** Document PII redaction rules

---

**Autor:** Eder
**Status:** Draft
