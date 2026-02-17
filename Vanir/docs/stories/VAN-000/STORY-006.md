# VAN-000 / STORY-006: Certificate Revocation (Complete Flow)

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Blocked By:** STORY-003, STORY-005
**Autor:** Eder
**Estimativa:** 13 SP

## Objetivo

Especificar o **fluxo completo de revogação de certificados**:
- Quando um Merchant é SUSPENDED ou DEACTIVATED → revogar seus Devices
- Synchronize revocation status across all Stamps (via CDC)
- Publish CRL (Certificate Revocation List) para Heimdall
- Implement ADR-VAN-001: Revocation state machine
- Handle cascading revocation (Merchant → Devices)

## Contexto

Revocation é crítica para segurança. Quando um Merchant é suspenso por fraude, seus Devices DEVEM ser revogados imediatamente em TODAS as Cells.

**State Machine:**
```
PROVISIONED
    ↓
REVOCATION_IN_PROGRESS (durante revogação, bloqueado de transacionar)
    ↓
REVOKED (final)
```

## Especificação

### Revocation State Machine

```java
public sealed interface DeviceProvisioningStatus permits
    PENDING,
    PROVISIONED,
    REVOCATION_IN_PROGRESS,
    REVOKED {

    DeviceProvisioningStatus nextState(String action);
}

// State transitions
public enum DeviceState implements DeviceProvisioningStatus {
    PENDING {
        @Override
        public DeviceProvisioningStatus nextState(String action) {
            return switch (action) {
                case "provision" -> PROVISIONED;
                case "revoke" -> REVOKED;
                default -> throw new IllegalStateException();
            };
        }
    },
    PROVISIONED {
        @Override
        public DeviceProvisioningStatus nextState(String action) {
            return switch (action) {
                case "revoke" -> REVOCATION_IN_PROGRESS;
                default -> throw new IllegalStateException();
            };
        }
    },
    REVOCATION_IN_PROGRESS {
        @Override
        public DeviceProvisioningStatus nextState(String action) {
            return switch (action) {
                case "revoke_complete" -> REVOKED;
                case "revoke_failed" -> PROVISIONED;  // rollback
                default -> throw new IllegalStateException();
            };
        }
    },
    REVOKED {
        @Override
        public DeviceProvisioningStatus nextState(String action) {
            throw new IllegalStateException("Cannot transition from REVOKED");
        }
    }
}
```

### Cascading Revocation (Merchant → Devices)

```java
@ApplicationScoped
public class MerchantRevocationOrchestrator {

    @Inject MerchantRepository merchantRepository;
    @Inject DeviceRepository deviceRepository;
    @Inject DeviceCertificateRevocationService revocationService;
    @Inject Tracer tracer;

    /**
     * Triggered when Merchant.suspend() or Merchant.deactivate()
     * Revokes all associated Devices
     */
    @Transactional
    public void revokeMerchantDevices(String merchantId, String reason) {
        var span = tracer.spanBuilder("merchant.revocation")
            .setAttribute("merchant.id", merchantId)
            .startSpan();

        try (Scope scope = span.makeCurrent()) {
            var merchant = merchantRepository.findById(merchantId)
                .orElseThrow();

            // 1. Find all PROVISIONED devices
            var devices = deviceRepository.findByMerchantAndStatus(
                new MerchantId(merchantId),
                DeviceProvisioningStatus.PROVISIONED
            );

            LOG.info("Revoking {} devices for merchant {}", devices.size(), merchantId);

            // 2. Revoke each device (transactional per device)
            for (var device : devices) {
                revokeDeviceWithRetry(device, reason);
            }

            span.setStatus(StatusCode.OK);
            span.addEvent("all_devices_revoked", Attributes.builder()
                .put("device_count", devices.size())
                .build());

        } catch (Exception e) {
            span.recordException(e);
            span.setStatus(StatusCode.ERROR, e.getMessage());
            throw e;
        } finally {
            span.end();
        }
    }

    private void revokeDeviceWithRetry(Device device, String reason) {
        int maxRetries = 3;
        int attempt = 0;

        while (attempt < maxRetries) {
            try {
                revocationService.revokeCertificate(
                    device.id(),
                    reason,
                    "system:merchant_revocation"
                );
                return;  // Success
            } catch (Exception e) {
                attempt++;
                if (attempt >= maxRetries) {
                    LOG.error("Failed to revoke device {} after {} attempts",
                        device.id(), maxRetries, e);

                    // Create escalation task for manual intervention
                    createRevocationFailureTask(device, reason, e);
                    throw new RevocationFailedException(device.id(), e);
                }

                // Exponential backoff: 1s, 2s, 4s
                try {
                    Thread.sleep((long) Math.pow(2, attempt - 1) * 1000);
                } catch (InterruptedException ie) {
                    Thread.currentThread().interrupt();
                    throw new RuntimeException(ie);
                }
            }
        }
    }
}
```

### CRL (Certificate Revocation List) Publishing

```java
@ApplicationScoped
public class CRLPublisher {

    @Inject DeviceRepository deviceRepository;
    @Inject MinIOClient minioClient;
    @Inject Tracer tracer;

    /**
     * Generate CRL and publish to MinIO (for Heimdall)
     * Scheduled periodically
     */
    @Scheduled(every = "1h")
    public void generateAndPublishCRL() {
        var span = tracer.spanBuilder("crl.publish")
            .startSpan();

        try (Scope scope = span.makeCurrent()) {

            // 1. Fetch all revoked certificates
            var revokedDevices = deviceRepository.findAllRevoked();

            // 2. Build CRL
            var crlBuilder = new X509CRLBuilder();
            revokedDevices.forEach(device -> {
                crlBuilder.addRevockedCertificate(
                    new BigInteger(device.activeCertificate().serialNumber(), 16),
                    OffsetDateTime.now()
                );
            });
            var crl = crlBuilder.build();

            // 3. Upload to MinIO
            String crlPath = "crls/revoked-certificates-" + Instant.now().getEpochSecond() + ".pem";
            minioClient.putObject(
                "heimdall-origin",
                crlPath,
                crl.getEncoded()
            );

            LOG.info("Published CRL with {} revoked certificates to {}", revokedDevices.size(), crlPath);

            span.setStatus(StatusCode.OK);
            span.addEvent("crl_published", Attributes.builder()
                .put("revoked_count", revokedDevices.size())
                .build());

        } catch (Exception e) {
            span.recordException(e);
            span.setStatus(StatusCode.ERROR, e.getMessage());
            LOG.error("Failed to publish CRL", e);
        } finally {
            span.end();
        }
    }
}
```

### CDC Event: MerchantRevocationEvent

```java
public record MerchantRevocationEvent(
    String eventId,
    String aggregateId,        // merchant.id()
    String merchantId,
    String reason,             // "Fraudulent activity", "Customer request", etc.
    List<String> revokedDeviceIds,
    int revokedDeviceCount,
    OffsetDateTime occurredAt,
    int eventVersion
) implements DomainEvent {
    @Override
    public String aggregateType() { return "Merchant"; }
}
```

### Integration: Svalinn Feedback Loop

```java
@ApplicationScoped
public class SvalinnRevocationCallback {

    @Inject DeviceRepository deviceRepository;

    /**
     * Webhook from Svalinn when revocation is complete in HSM
     * Called by Svalinn after successful CRL update
     */
    @POST
    @Path("/webhooks/svalinn/revocation-complete")
    @Transactional
    public Response onRevocationComplete(RevocationCallbackPayload payload) {
        var device = deviceRepository.findById(payload.deviceId())
            .orElseThrow();

        // Transition from REVOCATION_IN_PROGRESS → REVOKED
        device.completeRevocation();
        deviceRepository.update(device);

        // Publish event (device fully revoked in HSM)
        deviceRepository.publishEvent(new DeviceRevocationCompleteEvent(
            UUID.randomUUID().toString(),
            device.id(),
            payload.svalinnCertSerialNumber(),
            OffsetDateTime.now(),
            1
        ));

        return Response.ok().build();
    }
}

public record RevocationCallbackPayload(
    String deviceId,
    String svalinnCertSerialNumber,
    OffsetDateTime completedAt
) {}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Certificate Revocation Complete Flow

  Scenario: Revoke all merchant devices when merchant suspended
    Given a Merchant with status ACTIVE
    And 5 PROVISIONED Devices
    When I POST /api/v1/merchants/{id}/suspend with reason
    Then Merchant transitions to SUSPENDED
    And all 5 Devices transition to REVOCATION_IN_PROGRESS
    And Svalinn is called to revoke 5 certificates
    And after Svalinn callback, Devices transition to REVOKED
    And MerchantRevocationEvent includes revokedDeviceCount=5

  Scenario: Revocation handles transient failure
    Given Device revocation fails due to Svalinn timeout
    When retry logic kicks in after 1s
    And second attempt succeeds
    Then Device transitions to REVOKED
    And only one log entry shows "revoke_retry"

  Scenario: CRL is published after revocation
    Given 10 Devices have been revoked
    When CRLPublisher.generateAndPublishCRL() runs
    Then CRL is generated with 10 revoked certificate entries
    And CRL is uploaded to MinIO at "crls/revoked-certificates-*.pem"
    And Heimdall seeds can download CRL for validation

  Scenario: Reactivate merchant reverses revocation
    Given a SUSPENDED Merchant with REVOKED Devices
    When Compliance officer reactivates Merchant
    Then Merchant transitions to ACTIVE
    And new Devices must be provisioned (old ones stay REVOKED)
    And MerchantReactivatedEvent is published

  Scenario: Manual revocation endpoint
    Given a Device with status PROVISIONED
    When I POST /api/v1/devices/{tid}/revoke with manual request
    Then Device transitions through REVOCATION_IN_PROGRESS → REVOKED
    And audit log shows who initiated revocation
```

## Sub-tarefas

1. **[VAN-006-A]** Implement DeviceProvisioningStatus state machine
2. **[VAN-006-B]** Implement MerchantRevocationOrchestrator
3. **[VAN-006-C]** Implement cascading revocation logic
4. **[VAN-006-D]** Implement CRLPublisher
5. **[VAN-006-E]** Implement Svalinn callback webhook
6. **[VAN-006-F]** REST endpoint for manual device revocation
7. **[VAN-006-G]** Integration tests (revocation flow)
8. **[VAN-006-H]** Document revocation state machine in ADR-VAN-001

## Referências

- X.509 CRL: RFC 5280
- [Svalinn PKI Guide](#)
- ADR-VAN-001: Revocation State Machine

---

**Autor:** Eder
**Status:** Draft
