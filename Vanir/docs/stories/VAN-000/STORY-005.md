# VAN-000 / STORY-005: HSM Integration (Certificate Signing)

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Blocked By:** STORY-001, STORY-004
**Autor:** Eder
**Estimativa:** 13 SP

## Objetivo

Integrar **HSM (Hardware Security Module)** via Svalinn para assinatura digital de certificados X.509:
- Receber CSR (Certificate Signing Request) do Device
- Enviar para HSM via Svalinn gRPC
- Assinar com chave privada armazenada em HSM (ECDSA P-256)
- Retornar certificado assinado (X.509)
- Armazenar cadeia de certificados
- Revogar quando necessário

Stack: **Svalinn PKI, gRPC, ECDSA P-256**

## Contexto

Fluxo de provisioning:
```
1. Terminal envia CSR (Certificate Signing Request) via API
2. Vanir valida CSR e cria Device em PENDING status
3. Vanir envia CSR para Svalinn (HSM)
4. Svalinn assina com chave privada em HSM
5. Svalinn retorna:
   - Certificado assinado (X.509 v3)
   - Cadeia de certificados (intermediária + root)
   - Serial number, subject DN, thumbprint
6. Vanir armazena em Device.activeCertificate
7. Device transiciona para PROVISIONED
8. DeviceProvisionedEvent publicado
```

## Especificação

### Svalinn gRPC Contract

```protobuf
// svalinn/signer.proto
syntax = "proto3";

package svalinn.v1;

service SignerService {
    rpc SignCertificateRequest(SignCertificateRequestMessage) returns (SignCertificateResponseMessage);
    rpc RevokeCertificate(RevokeCertificateMessage) returns (RevokeCertificateResponseMessage);
}

message SignCertificateRequestMessage {
    string certificate_request = 1;  // base64-encoded PEM CSR
    string subject_dn = 2;           // e.g., "CN=TERM0001,O=Merchant,C=BR"
    int32 validity_days = 3;         // certificate lifetime
    map<string, string> extensions = 4;  // optional X.509 extensions
}

message SignCertificateResponseMessage {
    string certificate = 1;           // base64-encoded PEM X.509
    string certificate_chain = 2;     // CA chain
    string serial_number = 3;
    string thumbprint = 4;            // SHA-256
    int64 not_after = 5;             // timestamp
    string key_id = 6;               // HSM key identifier
}

message RevokeCertificateMessage {
    string serial_number = 1;
    string reason = 2;
    string revoked_by = 3;
}

message RevokeCertificateResponseMessage {
    bool success = 1;
    string message = 2;
}
```

### Certificate Signing Service

```java
@ApplicationScoped
public class DeviceCertificateService {

    @Inject SvalinnSignerStub signerStub;
    @Inject DeviceRepository deviceRepository;
    @Inject Tracer tracer;

    @Transactional
    public void provisionDeviceWithCertificate(
        String deviceId,
        String tid,
        String csr,
        String csrHash
    ) throws Exception {
        var span = tracer.spanBuilder("device.provision")
            .setAttribute("device.tid", tid)
            .startSpan();

        try (Scope scope = span.makeCurrent()) {

            // 1. Validate CSR
            validateCSR(csr);

            // 2. Check idempotency (RULE-VAN-02)
            var existing = deviceRepository.findByTid(new TerminalId(tid));
            if (existing.isPresent()) {
                if (existing.get().csrHash().equals(csrHash)) {
                    LOG.info("Device {} already provisioned with same CSR, returning existing", tid);
                    span.addEvent("idempotent_provisioning");
                    return;  // Idempotent
                } else {
                    throw new CSRMismatchException(tid);
                }
            }

            // 3. Request signing from Svalinn (HSM)
            var signRequest = SignCertificateRequestMessage.newBuilder()
                .setCertificateRequest(csr)
                .setSubjectDN("CN=" + tid + ",O=Bifrost Merchant,C=BR")
                .setValidityDays(730)  // 2 years
                .build();

            var signResponse = signerStub.signCertificateRequest(signRequest);

            // 4. Parse certificate
            var certificate = parseCertificate(
                signResponse.getCertificate(),
                signResponse.getCertificateChain(),
                signResponse.getSerialNumber(),
                signResponse.getThumbprint()
            );

            // 5. Update Device
            var device = deviceRepository.findById(deviceId)
                .orElseThrow();
            device.provisionWithCertificate(
                certificate,
                signResponse.getKeyId(),
                Instant.ofEpochSecond(signResponse.getNotAfter())
            );
            deviceRepository.update(device);

            // 6. Emit event
            var event = new DeviceProvisionedEvent(
                UUID.randomUUID().toString(),
                deviceId,
                tid,
                device.merchantId().toString(),
                certificate.serialNumber(),
                certificate.thumbprint(),
                OffsetDateTime.now().plus(730, ChronoUnit.DAYS),
                OffsetDateTime.now(),
                1
            );
            deviceRepository.publishEvent(event);

            span.setStatus(StatusCode.OK);

        } catch (Exception e) {
            span.recordException(e);
            span.setStatus(StatusCode.ERROR, e.getMessage());
            throw e;
        } finally {
            span.end();
        }
    }

    private Certificate parseCertificate(
        String pemCert,
        String pemChain,
        String serialNumber,
        String thumbprint
    ) throws CertificateException {
        // Use Java built-in X.509 parsing
        var factory = CertificateFactory.getInstance("X.509");
        var certInputStream = new ByteArrayInputStream(pemCert.getBytes());
        var x509Cert = (X509Certificate) factory.generateCertificate(certInputStream);

        return new Certificate(
            x509Cert.getSubjectDN().toString(),
            x509Cert.getIssuerDN().toString(),
            serialNumber,
            x509Cert.getPublicKey(),  // ECDSA P-256
            OffsetDateTime.ofInstant(x509Cert.getNotBefore().toInstant(), ZoneOffset.UTC),
            OffsetDateTime.ofInstant(x509Cert.getNotAfter().toInstant(), ZoneOffset.UTC),
            thumbprint
        );
    }

    private void validateCSR(String csr) throws CSRValidationException {
        // Validate CSR format, signature, etc.
        if (!csr.contains("BEGIN CERTIFICATE REQUEST")) {
            throw new CSRValidationException("Invalid CSR format");
        }
        // Further validation...
    }
}
```

### Certificate Revocation Flow

```java
@ApplicationScoped
public class DeviceCertificateRevocationService {

    @Inject SvalinnSignerStub signerStub;
    @Inject DeviceRepository deviceRepository;

    @Transactional
    public void revokeCertificate(String deviceId, String reason, String revokedBy) {
        var device = deviceRepository.findById(deviceId)
            .orElseThrow();

        // 1. Request revocation from Svalinn
        var revokeRequest = RevokeCertificateMessage.newBuilder()
            .setSerialNumber(device.activeCertificate().serialNumber())
            .setReason(reason)
            .setRevokedBy(revokedBy)
            .build();

        var response = signerStub.revokeCertificate(revokeRequest);
        if (!response.getSuccess()) {
            throw new CertificateRevocationException(response.getMessage());
        }

        // 2. Mark device as REVOKED
        device.revokeCertificate(reason, revokedBy);
        deviceRepository.update(device);

        // 3. Emit DeviceRevokedEvent
        deviceRepository.publishEvent(new DeviceRevokedEvent(
            UUID.randomUUID().toString(),
            deviceId,
            reason,
            revokedBy,
            OffsetDateTime.now(),
            1
        ));
    }
}
```

### REST Endpoint for Device Provisioning

```java
@Path("/api/v1/merchants/{id}/devices")
@ApplicationScoped
public class DeviceResource {

    @Inject DeviceCertificateService certificateService;
    @Inject DeviceRepository deviceRepository;

    @POST
    @Transactional
    public Response provisionDevice(
        @PathParam("id") String merchantId,
        @Valid CreateDeviceRequest request
    ) throws Exception {
        // 1. Validate merchant exists
        var merchant = merchantRepository.findById(merchantId)
            .orElseThrow(() -> new MerchantNotFoundException(merchantId));

        // 2. Create Device in PENDING status
        var device = new Device(
            UUID.randomUUID().toString(),
            new TerminalId(request.tid()),
            new MerchantId(merchantId),
            request.model(),
            request.serialNumber(),
            request.imei(),
            request.csr(),
            SHA256(request.csr()),  // csrHash
            request.requestId(),     // idempotencyKey
            DeviceProvisioningStatus.PENDING
        );
        deviceRepository.persist(device);

        // 3. Trigger HSM signing (async)
        certificateService.provisionDeviceWithCertificate(
            device.id(),
            request.tid(),
            request.csr(),
            device.csrHash()
        );

        // 4. Return response
        return Response.status(Response.Status.CREATED)
            .entity(DeviceMapper.toResponse(device))
            .build();
    }
}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: HSM Certificate Signing

  Scenario: Device provisioning with valid CSR
    Given I POST /api/v1/merchants/{id}/devices with valid CSR
    When Svalinn signs the CSR in HSM
    Then response status is 201 Created
    And Device.provisioningStatus becomes PROVISIONED
    And Device.activeCertificate contains X.509 certificate
    And certificate.notAfter is 2 years from now
    And certificate.subjectDN is "CN=TERM0001,O=Bifrost Merchant,C=BR"

  Scenario: Idempotent provisioning (same CSR)
    Given a Device with TID "TERM0001" and CSR "abc123"
    When I POST /api/v1/merchants/{id}/devices with same TID and CSR
    Then response status is 200 OK (idempotent)
    And same Device object is returned
    And only ONE call to Svalinn HSM is made

  Scenario: Reject different CSR for same TID
    Given a Device provisioned with CSR "original"
    When I POST with same TID but different CSR "different"
    Then response status is 409 Conflict
    And error is CSRMismatchException

  Scenario: Certificate revocation flow
    Given a Device with active certificate
    When I POST /api/v1/devices/{tid}/revoke with reason
    Then Device.provisioningStatus becomes REVOKED
    And Svalinn removes certificate from issuance chain
    And DeviceRevokedEvent is published

  Scenario: Handle HSM timeout gracefully
    Given Svalinn HSM is slow (response time > 30s)
    When provisioning request timeout after 30s
    Then Device remains in PENDING status
    And request is retried with exponential backoff
    And after 3 retries, escalated to manual review
```

## Sub-tarefas

1. **[VAN-005-A]** Implement Svalinn gRPC client
2. **[VAN-005-B]** Implement DeviceCertificateService
3. **[VAN-005-C]** Implement X.509 certificate parsing
4. **[VAN-005-D]** Implement DeviceProvisioningStatus state machine
5. **[VAN-005-E]** Implement certificate revocation service
6. **[VAN-005-F]** REST endpoint for device provisioning
7. **[VAN-005-G]** Integration tests (Svalinn mock)
8. **[VAN-005-H]** Error handling and retry logic

---

**Autor:** Eder
**Status:** Draft
