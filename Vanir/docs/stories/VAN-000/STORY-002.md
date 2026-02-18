# VAN-000 / STORY-002: API REST (CRUD + Read)

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Blocked By:** STORY-001
**Autor:** Eder
**Estimativa:** 8 SP

## Objetivo

Especificar e implementar a **REST API** do Vanir (Vanir API) para operações CRUD de Merchants e Devices:
- Endpoints RESTful com versionamento (`/api/v1/`)
- OpenAPI 3.0 documentation (auto-generated)
- Request/Response DTOs (Records) com validação
- Exception Mapping via @Provider (pattern matching)
- Pagination, filtering, sorting
- Idempotency via X-Idempotency-Key header

Stack: **Quarkus RESTEasy Reactive + Jackson + SmallRye OpenAPI**

## Contexto

Vanir API é o **gateway de entrada** para operações de Master Data:
- **BFF (Frontend for Merchants)** — portal de lojista
- **Compliance Backoffice** — aprovação de KYB, suspensões
- **Integrations** — CI/CD provisioning, partner APIs
- **Heimdall Publisher** — lê Merchants para gerar topologia maps
- **Catalog Services** — consomem eventos via CDC

NUNCA expor dados sensíveis (PAN, PIN, documento completo) nas responses.

## Especificação

### Endpoints Merchants

#### 1. POST /api/v1/merchants (Create)

**Request:**
```json
{
  "mid": "123456789012345",
  "legalName": "Loja XYZ Ltda",
  "document": "12345678000190",
  "email": "contact@lojaxy.com",
  "phone": "+5511999999999",
  "businessAddress": {
    "street": "Av. Paulista",
    "number": "1000",
    "complement": "Suite 100",
    "city": "São Paulo",
    "state": "SP",
    "zipCode": "01310-100"
  },
  "paymentMethods": {
    "creditEnabled": true,
    "debitEnabled": true,
    "pixEnabled": true,
    "voucherEnabled": false
  },
  "configuration": {
    "timeoutSimulationEnabled": false,
    "timeoutSimulationDelaySeconds": 0,
    "dailyTransactionLimit": 10000000,
    "monthlyTransactionLimit": 100000000,
    "supportedMCC": ["5411", "5412", "5311"],
    "customAttributes": {}
  }
}
```

**Response (201 Created):**
```json
{
  "id": "mid-uuid-v4",
  "mid": "123456789012345",
  "legalName": "Loja XYZ Ltda",
  "documentMasked": "12.345.678/****-90",
  "email": "contact@lojaxy.com",
  "status": "PENDING",
  "createdAt": "2026-02-17T14:30:00Z",
  "createdBy": "user-123"
}
```

**Error (409 Conflict):**
```json
{
  "type": "/errors/merchant-already-exists",
  "title": "Merchant Already Exists",
  "status": 409,
  "detail": "MID '123456789012345' is already registered",
  "instance": "/api/v1/merchants",
  "extensions": {
    "existingMid": "123456789012345"
  }
}
```

#### 2. GET /api/v1/merchants (List with pagination)

**Query Params:**
- `page=0` (0-based)
- `limit=20`
- `status=ACTIVE` (optional filter)
- `sort=createdAt,desc` (optional)

**Response (200 OK):**
```json
{
  "data": [
    {
      "id": "mid-uuid-1",
      "mid": "111111111111111",
      "legalName": "Merchant 1",
      "status": "ACTIVE",
      "createdAt": "2026-02-01T10:00:00Z"
    },
    {
      "id": "mid-uuid-2",
      "mid": "222222222222222",
      "legalName": "Merchant 2",
      "status": "SUSPENDED",
      "createdAt": "2026-02-05T14:30:00Z"
    }
  ],
  "pagination": {
    "page": 0,
    "limit": 20,
    "total": 1234,
    "totalPages": 62
  }
}
```

#### 3. GET /api/v1/merchants/{id} (Read by ID)

**Response (200 OK):**
```json
{
  "id": "mid-uuid-v4",
  "mid": "123456789012345",
  "legalName": "Loja XYZ Ltda",
  "documentMasked": "12.345.678/****-90",
  "email": "contact@lojaxy.com",
  "businessAddress": {
    "street": "Av. Paulista",
    "number": "1000",
    "city": "São Paulo",
    "state": "SP"
  },
  "paymentMethods": {
    "creditEnabled": true,
    "debitEnabled": true,
    "pixEnabled": true,
    "voucherEnabled": false
  },
  "status": "ACTIVE",
  "activatedAt": "2026-02-01T10:00:00Z",
  "createdAt": "2026-01-15T14:30:00Z"
}
```

**Error (404 Not Found):**
```json
{
  "type": "/errors/merchant-not-found",
  "title": "Merchant Not Found",
  "status": 404,
  "detail": "Merchant with ID 'invalid-id' does not exist",
  "instance": "/api/v1/merchants/invalid-id"
}
```

#### 4. PUT /api/v1/merchants/{id} (Update)

**Request:**
```json
{
  "legalName": "Loja XYZ Ltda (Updated)",
  "email": "newemail@lojaxy.com",
  "paymentMethods": {
    "voucherEnabled": true
  }
}
```

**Response (200 OK):**
```json
{
  "id": "mid-uuid-v4",
  "mid": "123456789012345",
  "legalName": "Loja XYZ Ltda (Updated)",
  "email": "newemail@lojaxy.com",
  "status": "ACTIVE",
  "updatedAt": "2026-02-17T16:00:00Z"
}
```

#### 5. POST /api/v1/merchants/{id}/suspend (State Change)

**Request:**
```json
{
  "reason": "Fraudulent activity detected: multiple chargebacks"
}
```

**Response (200 OK):**
```json
{
  "id": "mid-uuid-v4",
  "mid": "123456789012345",
  "status": "SUSPENDED",
  "suspendedAt": "2026-02-17T16:30:00Z",
  "suspensionReason": "Fraudulent activity detected: multiple chargebacks"
}
```

#### 6. POST /api/v1/merchants/{id}/reactivate (State Change)

**Request:**
```json
{
  "reason": "Investigation completed, merchant cleared"
}
```

**Response (200 OK):**
```json
{
  "id": "mid-uuid-v4",
  "status": "ACTIVE",
  "reactivatedAt": "2026-02-17T17:00:00Z"
}
```

### Endpoints Devices

#### 1. POST /api/v1/merchants/{id}/devices (Create/Provision)

**Request:**
```json
{
  "tid": "TERM0001",
  "model": "PAX A920",
  "serialNumber": "SN123456789",
  "imei": "351234567890123",
  "csr": "-----BEGIN CERTIFICATE REQUEST-----\nMIIC...\n-----END CERTIFICATE REQUEST-----",
  "requestId": "req-uuid-from-client"
}
```

**Response (201 Created or 200 OK if idempotent match):**
```json
{
  "id": "dev-uuid-v4",
  "tid": "TERM0001",
  "merchantId": "mid-uuid-v4",
  "model": "PAX A920",
  "serialNumber": "SN123456789",
  "provisioningStatus": "PROVISIONED",
  "activeCertificate": {
    "subjectDN": "CN=TERM0001,O=Merchant XYZ,C=BR",
    "serialNumber": "1234567890ABCDEF",
    "thumbprint": "a1b2c3d4e5f6...",
    "notAfter": "2028-02-17T00:00:00Z"
  },
  "provisionedAt": "2026-02-17T14:40:00Z"
}
```

**Error (409 Conflict - CSR mismatch):**
```json
{
  "type": "/errors/device-csr-mismatch",
  "title": "Device CSR Mismatch",
  "status": 409,
  "detail": "TID 'TERM0001' already provisioned with different CSR",
  "instance": "/api/v1/merchants/mid-uuid/devices"
}
```

#### 2. GET /api/v1/merchants/{id}/devices (List)

**Response (200 OK):**
```json
{
  "data": [
    {
      "id": "dev-uuid-1",
      "tid": "TERM0001",
      "model": "PAX A920",
      "provisioningStatus": "PROVISIONED",
      "certificateExpiresAt": "2028-02-17T00:00:00Z",
      "provisionedAt": "2026-02-01T10:00:00Z"
    }
  ],
  "pagination": {
    "page": 0,
    "limit": 20,
    "total": 5,
    "totalPages": 1
  }
}
```

#### 3. GET /api/v1/devices/{tid} (Read by TID)

**Response (200 OK):**
```json
{
  "id": "dev-uuid-v4",
  "tid": "TERM0001",
  "merchantId": "mid-uuid-v4",
  "model": "PAX A920",
  "serialNumber": "SN123456789",
  "provisioningStatus": "PROVISIONED",
  "activeCertificate": {
    "subjectDN": "CN=TERM0001,...",
    "serialNumber": "1234567890ABCDEF",
    "thumbprint": "a1b2c3d4...",
    "notAfter": "2028-02-17T00:00:00Z"
  },
  "provisionedAt": "2026-02-17T14:40:00Z"
}
```

### Request/Response DTOs

```java
// Requests
@RegisterForReflection
public record CreateMerchantRequest(
    @NotBlank @Size(max = 15)
    @Schema(description = "Merchant ID (MID)", example = "123456789012345")
    String mid,

    @NotBlank @Size(max = 100)
    String legalName,

    @NotBlank @Pattern(regexp = "\\d{11}|\\d{14}")
    String document,  // CPF or CNPJ

    @Email
    String email,

    @Pattern(regexp = "\\+\\d{10,15}")
    String phone,

    AddressRequest businessAddress,
    PaymentMethodsRequest paymentMethods,
    MerchantConfigurationRequest configuration
) {}

@RegisterForReflection
public record CreateDeviceRequest(
    @NotBlank @Size(min = 8, max = 8)
    String tid,

    @NotBlank
    String model,

    @NotBlank
    String serialNumber,

    String imei,

    @NotBlank
    String csr,  // base64-encoded CSR

    @NotBlank
    String requestId  // idempotency key
) {}

// Responses
@RegisterForReflection
public record MerchantResponse(
    String id,
    String mid,
    String legalName,
    String documentMasked,
    String email,
    String status,
    OffsetDateTime createdAt,
    OffsetDateTime updatedAt
) {}

@RegisterForReflection
public record DeviceResponse(
    String id,
    String tid,
    String merchantId,
    String model,
    String serialNumber,
    String provisioningStatus,
    CertificateResponse activeCertificate,
    OffsetDateTime provisionedAt,
    OffsetDateTime createdAt
) {}

@RegisterForReflection
public record PaginatedResponse<T>(
    List<T> data,
    PaginationInfo pagination
) {
    @RegisterForReflection
    public record PaginationInfo(
        int page,
        int limit,
        long total,
        int totalPages
    ) {}
}

// Error Response (RFC 7807)
@RegisterForReflection
public record ProblemDetail(
    String type,
    String title,
    int status,
    String detail,
    String instance,
    Map<String, Object> extensions
) {}
```

### Exception Mapping

```java
@Provider
public class VanirExceptionMapper implements ExceptionMapper<RuntimeException> {

    @Context
    UriInfo uriInfo;

    @Override
    public Response toResponse(RuntimeException exception) {
        var problemDetail = switch (exception) {
            case MerchantAlreadyExistsException e ->
                ProblemDetail.conflict(
                    "Merchant with MID '%s' already exists".formatted(e.getMid()),
                    uriInfo.getPath(),
                    Map.of("existingMid", e.getMid())
                );

            case MerchantNotFoundException e ->
                ProblemDetail.notFound(
                    "Merchant not found: " + e.getIdentifier(),
                    uriInfo.getPath()
                );

            case InvalidDocumentException e ->
                ProblemDetail.badRequest(e.getMessage(), uriInfo.getPath());

            case CSRMismatchException e ->
                ProblemDetail.conflict(
                    "TID '%s' already provisioned with different CSR".formatted(e.getTid()),
                    uriInfo.getPath()
                );

            default -> {
                LOG.error("Unexpected error at {}: {}", uriInfo.getPath(), exception.getMessage(), exception);
                yield ProblemDetail.internalError("Internal processing error", uriInfo.getPath());
            }
        };

        return Response.status(problemDetail.status())
            .entity(problemDetail)
            .build();
    }
}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Vanir REST API

  Scenario: Create merchant successfully
    Given I have a valid CreateMerchantRequest
    When I POST to /api/v1/merchants
    Then response status is 201 Created
    And Location header contains new merchant ID
    And response body contains merchant with status PENDING
    And MerchantCreatedEvent is published

  Scenario: Reject duplicate MID
    Given a Merchant with MID "123456789012345" already exists
    When I POST /api/v1/merchants with same MID
    Then response status is 409 Conflict
    And error.type is "/errors/merchant-already-exists"

  Scenario: Reject invalid CNPJ
    Given I have a CreateMerchantRequest with CNPJ "99.999.999/9999-99"
    When I POST to /api/v1/merchants
    Then response status is 400 Bad Request
    And error detail mentions invalid document

  Scenario: List merchants with pagination
    Given 150 merchants exist in the system
    When I GET /api/v1/merchants?page=0&limit=20
    Then response status is 200 OK
    And response.pagination.total is 150
    And response.pagination.totalPages is 8
    And response.data.length is 20

  Scenario: Read merchant by ID
    Given a Merchant with ID "mid-uuid-v4"
    When I GET /api/v1/merchants/mid-uuid-v4
    Then response status is 200 OK
    And response contains full merchant details
    And document is masked

  Scenario: Update merchant email
    Given a Merchant exists
    When I PUT /api/v1/merchants/{id} with new email
    Then response status is 200 OK
    And merchant.email is updated
    And updatedAt timestamp is current time

  Scenario: Suspend merchant
    Given a Merchant with status ACTIVE
    When I POST to /api/v1/merchants/{id}/suspend with reason
    Then response status is 200 OK
    And merchant.status is SUSPENDED
    And MerchantSuspendedEvent is published

  Scenario: Reactivate suspended merchant
    Given a Merchant with status SUSPENDED
    When I POST to /api/v1/merchants/{id}/reactivate
    Then response status is 200 OK
    And merchant.status is ACTIVE
    And MerchantActivatedEvent is published

  Scenario: Device provisioning is idempotent
    Given I have a CreateDeviceRequest with TID "TERM0001" and CSR "..."
    When I POST /api/v1/merchants/{id}/devices twice with same requestId
    Then both responses return 200 OK (idempotent)
    And same Device object is returned
    And only one certificate is created in HSM

  Scenario: Reject mismatched CSR
    Given a Device with TID "TERM0001" already has CSR "original-csr"
    When I POST /api/v1/merchants/{id}/devices with same TID but different CSR
    Then response status is 409 Conflict
    And error.type is "/errors/device-csr-mismatch"

  Scenario: OpenAPI documentation
    Given Vanir API is running
    When I GET /q/openapi.json
    Then response contains OpenAPI 3.0 schema
    And all endpoints are documented
    And all DTOs have @Schema annotations
```

## Sub-tarefas

1. **[VAN-002-A]** Design DTOs and validation rules
2. **[VAN-002-B]** Implement MerchantResource endpoints
3. **[VAN-002-C]** Implement DeviceResource endpoints
4. **[VAN-002-D]** Exception mapping with pattern matching
5. **[VAN-002-E]** OpenAPI/Swagger auto-generation
6. **[VAN-002-F]** Idempotency key handling (X-Idempotency-Key)
7. **[VAN-002-G]** REST Assured tests (test the API contract)
8. **[VAN-002-H]** Document PII masking rules in OpenAPI

## Referências

- [Quarkus RESTEasy Reactive](https://quarkus.io/guides/resteasy-reactive)
- [SmallRye OpenAPI](https://quarkus.io/guides/openapi-swaggerui)
- [RFC 7807 - Problem Details](https://tools.ietf.org/html/rfc7807)
- Idempotency: [Stripe API Idempotent Requests](https://stripe.com/docs/api/idempotent_requests)

---

**Autor:** Eder
**Status:** Draft
**Data:** 2026-02-17
