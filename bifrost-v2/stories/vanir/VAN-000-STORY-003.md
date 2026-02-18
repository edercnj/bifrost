# VAN-000 / STORY-003: Controller CDC (Debezium + Outbox)

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Blocked By:** STORY-001, STORY-002
**Autor:** Eder
**Estimativa:** 13 SP

## Objetivo

Implementar o **Controller CDC** (Change Data Capture) que:
- Escuta mudanças no YugabyteDB via Debezium Embedded Engine
- Popula Outbox table após cada transação (Transactional Outbox Pattern)
- Publica eventos para RabbitMQ com garantia de entrega
- Implementa idempotência (RULE-VAN-04) via idempotencyKey
- Retried falihas com backoff exponencial

Stack: **Debezium 2.5.4 + Quarkus, RabbitMQ 3.13.6**

## Contexto

Write-Through Replication (RULE-VAN-02): Vanir é o ÚNICO writer de Master Data. Todos os Stamps lêem via eventos.

**Fluxo:**
```
Client Request
    ↓
MerchantService.create(cmd)
    ↓
Domain: Merchant.create() + emit(MerchantCreatedEvent)
    ↓
Repository.save(merchant) + publishEvent(event) [atomic transaction]
    ↓
MerchantEntity + OutboxEvent inserted (same TX, both succeed or both rollback)
    ↓
Debezium detects change in outbox table
    ↓
Publishes to RabbitMQ topic "vanir.events"
    ↓
Catalog Services (per Stamp) consume and materialize Master Data
```

## Especificação

### Outbox Table Schema

```sql
CREATE TABLE simulator.outbox_events (
    id BIGSERIAL PRIMARY KEY,
    aggregate_id VARCHAR(36) NOT NULL,
    aggregate_type VARCHAR(50) NOT NULL,  -- "Merchant", "Device"
    event_type VARCHAR(100) NOT NULL,     -- "MerchantCreated", etc.
    event_id VARCHAR(36) NOT NULL UNIQUE, -- UUID
    payload JSONB NOT NULL,
    idempotency_key VARCHAR(36),          -- client requestId (RULE-VAN-04)
    published BOOLEAN NOT NULL DEFAULT FALSE,
    published_at TIMESTAMP WITH TIME ZONE,
    retry_count INT NOT NULL DEFAULT 0,
    last_error TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_outbox_published ON simulator.outbox_events (published, created_at);
CREATE INDEX idx_outbox_idempotency ON simulator.outbox_events (aggregate_id, idempotency_key);
```

### Debezium Configuration

```properties
# application.properties
debezium.enabled=true
debezium.source.connector.class=io.debezium.connector.postgresql.PostgresConnector
debezium.source.database.hostname=yugabyte
debezium.source.database.port=5432
debezium.source.database.user=${DB_USER}
debezium.source.database.password=${DB_PASSWORD}
debezium.source.database.dbname=bifrost
debezium.source.database.server.name=vanir-server
debezium.source.table.include.list=simulator.outbox_events
debezium.source.plugin.name=pgoutput
debezium.source.publication.name=vanir_outbox_pub
debezium.source.slot.name=vanir_outbox_slot

# Sink to RabbitMQ
debezium.sink.type=kafka
debezium.sink.kafka.bootstrap.servers=rabbitmq:5672
debezium.sink.kafka.topic.prefix=vanir

# Transforms
debezium.transforms=route,unwrap
debezium.transforms.route.type=org.apache.kafka.connect.transforms.RegexRouter
debezium.transforms.route.regex=([^.]+)\\.([^.]+)\\.([^.]+)
debezium.transforms.route.replacement=$3
debezium.transforms.unwrap.type=io.debezium.transforms.ExtractNewRecordState
```

### Event Publishing Service

```java
@ApplicationScoped
public class EventPublisher {

    @Inject OutboxRepository outboxRepository;
    @Inject RabbitTemplate rabbitTemplate;
    @Inject Tracer tracer;

    @Transactional
    public void publishEvent(DomainEvent event, String idempotencyKey) {
        var outboxEvent = new OutboxEvent(
            event.eventId(),
            event.aggregateId(),
            event.aggregateType(),
            event.getClass().getSimpleName(),
            serializeToJson(event),
            idempotencyKey
        );

        outboxRepository.persist(outboxEvent);

        Span span = tracer.spanBuilder("event.published")
            .setAttribute("event.id", event.eventId())
            .setAttribute("aggregate.type", event.aggregateType())
            .setAttribute("idempotency.key", idempotencyKey)
            .startSpan();
    }

    // Background job: published unpublished events
    @Scheduled(every = "5s")
    public void publishPendingEvents() {
        var pending = outboxRepository.findUnpublished(100);
        for (var outboxEvent : pending) {
            publishToRabbitMQ(outboxEvent);
        }
    }

    private void publishToRabbitMQ(OutboxEvent event) {
        try {
            String routingKey = event.aggregateType().toLowerCase() + "." + event.eventType();
            rabbitTemplate.convertAndSend("vanir.events", routingKey, event.payload());

            event.markAsPublished();
            outboxRepository.update(event);
        } catch (Exception e) {
            event.incrementRetryCount();
            event.setLastError(e.getMessage());

            if (event.retryCount() >= 5) {
                LOG.error("Failed to publish event after 5 retries: {}", event.eventId());
                event.markAsDeadLettered();
            }
            outboxRepository.update(event);
        }
    }
}
```

### AsyncAPI Contract (RabbitMQ Events)

```yaml
asyncapi: 3.0.0
info:
  title: Vanir Event Stream
  version: 1.0.0
  description: Change events from Master Data Hub

channels:
  merchantTopic:
    address: vanir.events
    messages:
      merchantCreated:
        name: MerchantCreatedEvent
        contentType: application/json
        payload:
          type: object
          properties:
            eventId:
              type: string
              format: uuid
            aggregateId:
              type: string
            mid:
              type: string
            legalName:
              type: string
            email:
              type: string
            status:
              type: string
              enum: [PENDING, ACTIVE, SUSPENDED, DEACTIVATED]
            idempotencyKey:
              type: string
            occurredAt:
              type: string
              format: date-time

  deviceTopic:
    address: vanir.events
    messages:
      deviceProvisioned:
        name: DeviceProvisionedEvent
        payload:
          type: object
          properties:
            eventId:
              type: string
            tid:
              type: string
            merchantId:
              type: string
            certificateSerialNumber:
              type: string
```

### Idempotency Handling (RULE-VAN-04)

Consumer-side (Catalog Service):

```java
@ApplicationScoped
public class MerchantCatalogService {

    @Inject MerchantCatalogRepository catalogRepository;

    public void handleMerchantCreatedEvent(MerchantCreatedEvent event) {
        // Check if already processed
        if (catalogRepository.existsByAggregateIdAndIdempotencyKey(
            event.aggregateId(), event.idempotencyKey())) {
            LOG.info("Event already processed: {}", event.eventId());
            return;  // Idempotent
        }

        // Process and save with idempotency key
        var catalogEntry = MerchantCatalogMapper.toCatalog(event);
        catalogRepository.persistWithIdempotency(catalogEntry, event.idempotencyKey());
    }
}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Vanir CDC (Outbox Pattern)

  Scenario: Event published to RabbitMQ after merchant creation
    Given I POST /api/v1/merchants with valid request
    When response status is 201
    Then MerchantCreatedEvent is inserted into outbox_events table
    And event has eventId, aggregateId, payload, idempotencyKey
    And within 10 seconds, event is published to RabbitMQ topic "vanir.events"

  Scenario: Event retried on publishing failure
    Given an OutboxEvent with published=false
    When RabbitMQ connection fails during publish attempt
    Then event.retry_count is incremented
    And event is retried with exponential backoff (1s, 2s, 4s, 8s, 16s)
    And after 5 failed attempts, event is marked dead-lettered

  Scenario: Consumer processes event exactly-once via idempotency
    Given a Catalog Service receives MerchantCreatedEvent twice (duplicate delivery)
    When it processes with idempotencyKey check
    Then both deliveries result in exactly one database write
    And second invocation detects duplicate and returns early

  Scenario: Event payload contains correct data
    Given a Merchant "123456789012345" with email "test@example.com"
    When MerchantCreatedEvent is published
    Then event.payload contains:
      | key | value |
      | mid | 123456789012345 |
      | email | test@example.com |
      | status | PENDING |
    And documentMasked is used, NOT full document

  Scenario: No data loss on outage
    Given Vanir created events but RabbitMQ was down
    When RabbitMQ comes back online
    Then EventPublisher.publishPendingEvents() catches up
    And all unpublished events are delivered within 1 minute
```

## Sub-tarefas

1. **[VAN-003-A]** Create outbox_events table and indexes
2. **[VAN-003-B]** Integrate Debezium Embedded Engine
3. **[VAN-003-C]** Implement EventPublisher service
4. **[VAN-003-D]** Implement background polling job (publishPendingEvents)
5. **[VAN-003-E]** Configure RabbitMQ topology (exchanges, bindings)
6. **[VAN-003-F]** Implement retry logic with exponential backoff
7. **[VAN-003-G]** Integration tests (end-to-end CDC)
8. **[VAN-003-H]** Document AsyncAPI contract

## Referências

- [Debezium Documentation](https://debezium.io/documentation)
- [Outbox Pattern](https://microservices.io/patterns/data/transactional-outbox.html)
- [RabbitMQ AMQP](https://www.rabbitmq.com/amqp-0-9-1-quickstart.html)

---

**Autor:** Eder
**Status:** Draft
