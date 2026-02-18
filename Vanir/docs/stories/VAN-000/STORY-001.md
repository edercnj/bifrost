# VAN-000 / STORY-001: Domain Model (Merchants, Devices, Placement)

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Autor:** Eder
**Estimativa:** 13 SP

## Objetivo

Especificar e implementar o **Domain Model** do Vanir:
- **Aggregate: Merchant** (Root Entity) — com state machine (PENDING → ACTIVE → SUSPENDED → DEACTIVATED)
- **Aggregate: Device** — Terminal com provisioning status e certificados digitais
- **Value Objects:** Address, MerchantConfiguration, DeviceConfiguration, PaymentMethods
- **Placement Rules** — lógica de decisão para alocar Merchant em Home Stamp
- **Domain Events** — MerchantCreated, MerchantSuspended, DeviceProvisioned, etc.

Sem dependências externas (Domain-Driven Design puro). Apenas JDK 21 + Records + Sealed Interfaces.

## Contexto

Conforme ARCHITECTURE-OVERVIEW.md:
- Vanir é o "Vidente" — detentor da verdade sobre Merchants
- Master Data tem ciclo de vida longo e baixa volatilidade
- Placement Rules decidem onde (qual Cell) um Merchant é alocado
- Domain model NUNCA dependente de Quarkus, JPA ou infraestrutura

## Especificação

### Componentes Envolvidos

#### 1. Aggregate: Merchant

**Root Entity:**
```java
// com.bifrost.vanir.domain.merchant.Merchant
sealed interface Merchant permits MerchantImpl {

    // Identidade
    MerchantId merchantId();
    MerchantIdentifier mid();           // 15 chars max, unique global
    String legalName();                 // CNPJ/CPF name
    String document();                  // CNPJ (14 digits) or CPF (11 digits)

    // Contato & Localização
    String email();
    String phone();
    Address businessAddress();

    // Configuração
    PaymentMethods paymentMethods();    // Credit, Debit, PIX, Voucher enablement
    MerchantConfiguration configuration();

    // Estado
    MerchantStatus status();            // PENDING, ACTIVE, SUSPENDED, DEACTIVATED
    OffsetDateTime activatedAt();       // quando transicionou para ACTIVE
    OffsetDateTime suspendedAt();       // quando transicionou para SUSPENDED
    OffsetDateTime deactivatedAt();     // irreversível

    // Auditoria
    OffsetDateTime createdAt();
    OffsetDateTime updatedAt();
    String createdBy();                 // User ID ou "system"
}
```

**State Machine (RULE-VAN-01):**
```
  PENDING (initial)
    ↓
  (KYB approval) → ACTIVE
    ↓
  (compliance decision) → SUSPENDED
    ↓
  (reversal) → ACTIVE
    ↓
  (customer request) → DEACTIVATED (final, no reversal)
```

**Repository Contract:**
```java
public interface MerchantRepository {

    // Write operations
    Merchant create(CreateMerchantCommand cmd) throws MerchantAlreadyExistsException;
    void suspend(MerchantId id, String reason) throws MerchantNotFoundException;
    void reactivate(MerchantId id) throws MerchantNotFoundException, InvalidStateException;
    void deactivate(MerchantId id) throws MerchantNotFoundException;

    // Read operations
    Optional<Merchant> findById(MerchantId id);
    Optional<Merchant> findByMid(MerchantIdentifier mid);
    List<Merchant> findByStatus(MerchantStatus status, int limit, int offset);
    long countByStatus(MerchantStatus status);
}
```

#### 2. Aggregate: Device (Terminal)

```java
// com.bifrost.vanir.domain.device.Device
sealed interface Device permits DeviceImpl {

    // Identidade
    DeviceId deviceId();
    TerminalId tid();                   // 8 chars max, unique per merchant
    MerchantId merchantId();

    // Hardware
    String model();                     // e.g., "PAX A920"
    String serialNumber();
    String imei();                      // para dispositivos móveis

    // Certificados digitais (X.509)
    Certificate activeCertificate();    // assinado pelo HSM
    List<Certificate> certificateChain(); // intermediárias + root
    OffsetDateTime certificateExpiresAt();

    // Provisioning
    DeviceProvisioningStatus provisioningStatus();  // PENDING, PROVISIONED, REVOKED
    String csr();                       // Certificate Signing Request (base64)
    String csrHash();                   // SHA-256(csr) para idempotência (RULE-VAN-02)
    String requestId();                 // idempotencyKey do client

    // Auditoria
    OffsetDateTime provisionedAt();
    OffsetDateTime revokedAt();
    OffsetDateTime createdAt();
    OffsetDateTime updatedAt();
}
```

**Repository Contract:**
```java
public interface DeviceRepository {

    // Write operations (idempotent per RULE-VAN-02)
    Device createOrGetExisting(CreateDeviceCommand cmd)
        throws MerchantNotFoundException, CSRMismatchException;
    void revoke(DeviceId id, String reason) throws DeviceNotFoundException;

    // Read operations
    Optional<Device> findById(DeviceId id);
    Optional<Device> findByTid(TerminalId tid);
    List<Device> findByMerchant(MerchantId mid, int limit, int offset);
    List<Device> findByCertificateExpiring(OffsetDateTime before);
}
```

#### 3. Value Objects

```java
// Merchant Identifier
public record MerchantIdentifier(String value) {
    public MerchantIdentifier {
        if (value == null || value.length() != 15) {
            throw new IllegalArgumentException("MID must be 15 chars");
        }
    }
}

// Terminal Identifier
public record TerminalId(String value) {
    public TerminalId {
        if (value == null || value.length() != 8) {
            throw new IllegalArgumentException("TID must be 8 chars");
        }
    }
}

// Address (shared by Merchant and others)
public record Address(
    String street,
    String number,
    String complement,  // apt, suite, etc.
    String city,
    String state,       // UF (e.g., "SP")
    String zipCode      // CEP format: 12345-678
) {}

// Document ID (CNPJ ou CPF)
public record DocumentId(String value) {
    public DocumentId {
        if (value == null || (!isValidCNPJ(value) && !isValidCPF(value))) {
            throw new IllegalArgumentException("Invalid document");
        }
    }
}

// Payment Methods (flags)
public record PaymentMethods(
    boolean creditEnabled,
    boolean debitEnabled,
    boolean pixEnabled,
    boolean voucherEnabled
) {}

// Merchant Configuration
public record MerchantConfiguration(
    boolean timeoutSimulationEnabled,
    int timeoutSimulationDelaySeconds,  // RULE-002 analog
    int dailyTransactionLimit,          // em centavos
    int monthlyTransactionLimit,
    List<String> supportedMCC,          // Merchant Category Codes
    Map<String, String> customAttributes
) {}

// Device Configuration
public record DeviceConfiguration(
    boolean offlineMode,
    int offlineTransactionLimit,        // máximo offline antes de sincronizar
    boolean fallbackAllowed,
    List<String> supportedEMVAID        // Application Identifiers
) {}

// Certificate (X.509 wrapper)
public record Certificate(
    String subjectDN,          // e.g., "CN=TERM0001, O=Merchant Corp, C=BR"
    String issuerDN,
    String serialNumber,
    PublicKey publicKey,       // ECDSA P-256
    OffsetDateTime notBefore,
    OffsetDateTime notAfter,
    String thumbprint          // SHA-256
) {}
```

#### 4. Placement Rules

```java
// com.bifrost.vanir.domain.placement.PlacementRule
sealed interface PlacementRule permits
    GeographicPlacementRule,
    CAPPlacementRule,
    CapacityPlacementRule,
    VolumeSegmentPlacementRule {

    Cell evaluateAndDecide(Merchant merchant, Set<Cell> availableCells);
    int priority();  // 0 = highest
}

// Exemplo: Geographic placement (Cliente no RJ → Cell em RJ)
public record GeographicPlacementRule() implements PlacementRule {
    @Override
    public Cell evaluateAndDecide(Merchant merchant, Set<Cell> availableCells) {
        String homeState = merchant.businessAddress().state();
        return availableCells.stream()
            .filter(c -> c.region().state().equals(homeState))
            .findFirst()
            .orElseThrow(() -> new NoAvailableCellException(homeState));
    }
}

// Exemplo: CAP (Certification Authority Program) placement
// Clientes com certificação Visa Gold → Cell dedicada com feature set premium
public record CAPPlacementRule() implements PlacementRule {
    @Override
    public Cell evaluateAndDecide(Merchant merchant, Set<Cell> availableCells) {
        if (merchant.configuration().supportedMCC().contains("5399")) {
            // CAP merchant
            return availableCells.stream()
                .filter(Cell::isPremium)
                .findFirst()
                .orElseThrow(() -> new NoAvailableCellException("CAP"));
        }
        return availableCells.iterator().next();
    }
}
```

#### 5. Domain Events

```java
// com.bifrost.vanir.domain.event.DomainEvent
sealed interface DomainEvent permits
    MerchantCreatedEvent,
    MerchantActivatedEvent,
    MerchantSuspendedEvent,
    MerchantDeactivatedEvent,
    DeviceProvisionedEvent,
    DeviceRevokedEvent,
    DeviceCertificateRotatedEvent {

    String eventId();          // UUID
    String aggregateId();      // Merchant ID ou Device ID
    String aggregateType();    // "Merchant" ou "Device"
    OffsetDateTime occurredAt();
    int eventVersion();        // para evolução do schema
}

public record MerchantCreatedEvent(
    String eventId,
    String aggregateId,        // merchant.id()
    String mid,
    String legalName,
    String email,
    String createdBy,
    OffsetDateTime occurredAt,
    int eventVersion
) implements DomainEvent {
    @Override
    public String aggregateType() { return "Merchant"; }
}

public record MerchantSuspendedEvent(
    String eventId,
    String aggregateId,
    String reason,             // compliance reason
    String suspendedBy,
    OffsetDateTime occurredAt,
    int eventVersion
) implements DomainEvent {
    @Override
    public String aggregateType() { return "Merchant"; }
}

public record DeviceProvisionedEvent(
    String eventId,
    String aggregateId,        // device.id()
    String tid,
    String merchantId,
    String certificateSerialNumber,
    String certificateThumbprint,
    OffsetDateTime expiresAt,
    OffsetDateTime occurredAt,
    int eventVersion
) implements DomainEvent {
    @Override
    public String aggregateType() { return "Device"; }
}
```

### Data Contracts (Serialization)

**Merchant JSON (Outbound):**
```json
{
  "merchantId": "mid-uuid-v4",
  "mid": "123456789012345",
  "legalName": "Loja de Departamentos XYZ Ltda",
  "documentMasked": "12.345.678/****-99",
  "businessAddress": {
    "street": "Av. Paulista",
    "number": "1000",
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
  "status": "ACTIVE",
  "activatedAt": "2026-02-01T10:00:00Z",
  "createdAt": "2026-01-15T14:30:00Z"
}
```

**Device JSON (Outbound):**
```json
{
  "deviceId": "dev-uuid-v4",
  "tid": "TERM0001",
  "merchantId": "mid-uuid-v4",
  "model": "PAX A920",
  "serialNumber": "SN123456789",
  "provisioningStatus": "PROVISIONED",
  "activeCertificate": {
    "subjectDN": "CN=TERM0001,O=Merchant XYZ,C=BR",
    "serialNumber": "1234567890",
    "thumbprint": "a1b2c3d4...",
    "notAfter": "2028-02-17T00:00:00Z"
  },
  "provisionedAt": "2026-02-01T11:00:00Z",
  "createdAt": "2026-01-20T09:00:00Z"
}
```

### Diagrama de Sequência (Domain Operations)

```mermaid
sequenceDiagram
    participant Client as Client / BFF
    participant Service as MerchantService
    participant Repo as MerchantRepository
    participant Domain as Domain Model
    participant EventBus as EventBus (CDC)

    Client->>Service: CreateMerchantCommand
    Service->>Domain: Merchant.create(cmd)
    Domain->>Domain: validateDocument()
    Domain->>Domain: generateMerchantId()
    Domain->>Domain: emit(MerchantCreatedEvent)
    Service->>Repo: save(merchant)
    Repo->>Repo: publishEvent(MerchantCreatedEvent)
    Repo-->>Service: ✓ saved
    Service-->>Client: MerchantResponse(PENDING)

    Note over EventBus: Async: MerchantCreatedEvent<br/>published to RabbitMQ
    EventBus->>EventBus: Outbox table<br/>persisted (SAGA)
```

### State Machine Diagram

```mermaid
stateDiagram-v2
    [*] --> PENDING: create()

    PENDING --> ACTIVE: approveKYB()
    PENDING --> DEACTIVATED: deactivate() [customer request]

    ACTIVE --> SUSPENDED: suspend() [compliance decision]
    ACTIVE --> DEACTIVATED: deactivate() [customer request]

    SUSPENDED --> ACTIVE: reactivate() [reversal]
    SUSPENDED --> DEACTIVATED: deactivate() [escalation]

    DEACTIVATED --> [*]

    note right of PENDING
        Merchant criado, aguardando
        aprovação de KYB (Risk Engine)
    end note

    note right of ACTIVE
        Aprovado, pode transacionar
        em qualquer Cell do Scope
    end note

    note right of SUSPENDED
        Suspenso por comportamento
        fraudulento ou compliance issue
        Pode ser reativado
    end note

    note right of DEACTIVATED
        Desativado permanentemente
        Sem reversal possível
    end note
```

### Placementdeckung (Placement Decision Flow)

```mermaid
sequenceDiagram
    participant BrokkrAPI as Brokkr API<br/>(Infrastructure)
    participant PlacementEngine as PlacementEngine
    participant Rule1 as GeographicRule
    participant Rule2 as CAPRule
    participant Rule3 as CapacityRule
    participant Decision as PlacementDecision

    BrokkrAPI->>PlacementEngine: queryAvailableCells()
    PlacementEngine->>Rule1: evaluate(merchant)
    Rule1-->>PlacementEngine: candidates (state=home_state)

    PlacementEngine->>Rule2: evaluate(candidates)
    Rule2-->>PlacementEngine: candidates (filtered by CAP flag)

    PlacementEngine->>Rule3: evaluate(candidates)
    Rule3->>Rule3: checkCapacity() per cell
    Rule3-->>PlacementEngine: best_cell (min load)

    PlacementEngine->>Decision: assignHomeStamp(merchant, cell)
    Decision-->>PlacementEngine: ✓ placement recorded
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Merchant Domain Model

  Scenario: Create merchant with valid CNPJ
    Given I have a valid CreateMerchantCommand with CNPJ "12.345.678/0001-99"
    When I call Merchant.create(cmd)
    Then a new Merchant is returned with status PENDING
    And MerchantCreatedEvent is emitted with eventId and occurredAt
    And merchant.mid is globally unique

  Scenario: Reject merchant with invalid document
    Given I have a CreateMerchantCommand with invalid CNPJ "99.999.999/9999-99"
    When I call Merchant.create(cmd)
    Then InvalidDocumentException is thrown
    And no event is emitted

  Scenario: Transition merchant from PENDING to ACTIVE
    Given a Merchant with status PENDING
    When I call merchant.activate()
    Then merchant.status() == ACTIVE
    And merchant.activatedAt() is set to now
    And MerchantActivatedEvent is emitted

  Scenario: Transition merchant from ACTIVE to SUSPENDED
    Given a Merchant with status ACTIVE
    When I call merchant.suspend("Fraudulent behavior detected")
    Then merchant.status() == SUSPENDED
    And merchant.suspendedAt() is set
    And MerchantSuspendedEvent is emitted with reason

  Scenario: Reactivate merchant from SUSPENDED to ACTIVE
    Given a Merchant with status SUSPENDED
    When I call merchant.reactivate()
    Then merchant.status() == ACTIVE
    And MerchantActivatedEvent is emitted

  Scenario: Deactivate merchant (irreversible)
    Given a Merchant with status ACTIVE
    When I call merchant.deactivate("Customer requested closure")
    Then merchant.status() == DEACTIVATED
    And merchant.deactivatedAt() is set
    And future reactivate() calls throw InvalidStateException

  Scenario: Device provisioning is idempotent
    Given I have a CreateDeviceCommand with TID "TERM0001" and CSR "base64-csr"
    When I call createOrGetExisting(cmd) twice with same TID + CSR
    Then both calls return the same Device object
    And only ONE certificate is generated in HSM
    And csr_hash constraint prevents conflicts

  Scenario: Device provisioning rejects mismatched CSR
    Given a Device with TID "TERM0001" and CSR "original-csr"
    When I call createOrGetExisting with same TID but different CSR
    Then CSRMismatchException is thrown
    And the original Device is unchanged

  Scenario: Placement rule evaluates geographic + CAP
    Given a Merchant from São Paulo (SP) with CAP certification
    And available Cells in {SP-premium, SP-standard, RJ-standard}
    When I call PlacementEngine.evaluate(merchant)
    Then SP-premium Cell is selected
    And geographic rule matches SP, CAP rule filters premium

  Scenario: Domain event serialization
    Given a MerchantCreatedEvent with eventId, aggregateId, occurred At
    When I serialize to JSON
    Then JSON contains all fields in correct format
    And timestamps are ISO 8601
    And eventVersion is 1
```

## Sub-tarefas

1. **[VAN-001-A]** Implement Value Objects (MerchantIdentifier, DocumentId, Address, etc.)
   - Unit tests para validação
   - Imutabilidade garantida por Records

2. **[VAN-001-B]** Implement Merchant Aggregate Root
   - State machine logic
   - Domain event emission
   - Business rule validation

3. **[VAN-001-C]** Implement Device Aggregate Root
   - Certificate handling (X.509 structure)
   - CSR hashing for idempotency
   - Provisioning status tracking

4. **[VAN-001-D]** Implement Placement Rules
   - GeographicPlacementRule
   - CAPPlacementRule
   - CapacityPlacementRule
   - VolumeSegmentPlacementRule

5. **[VAN-001-E]** Implement Domain Events
   - Sealed interface hierarchy
   - Serialization contracts
   - Event versioning support

6. **[VAN-001-F]** Unit Tests
   - 100% coverage of domain model
   - State machine transitions
   - Edge cases (invalid documents, duplicate TIDs, etc.)

7. **[VAN-001-G]** Documentation
   - Domain Driven Design ubiquitous language
   - Event sourcing patterns
   - Placement algorithm explanation

## Referências

- **DDD:** "Domain-Driven Design" (Eric Evans) — Aggregate design
- **CQRS:** Separate Read and Write models for complex domains
- **Event Sourcing:** Rebuild merchant state from event log
- **Java 21 Records:** Immutability, serialization, pattern matching
- **YugabyteDB:** Distributed SQL for global consistency

---

**Autor:** Eder
**Status:** Draft
**Data:** 2026-02-17
