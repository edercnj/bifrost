# VAN-000 / STORY-004: Risk Engine + KYB Broker

**Epic:** VAN-000 — Fundação Vanir
**Status:** Draft
**Blocked By:** STORY-002
**Autor:** Eder
**Estimativa:** 8 SP

## Objetivo

Integrar **Risk Engine** (KYB - Know Your Business) para validação automatizada de Merchants durante onboarding:
- Validação de documento (CNPJ/CPF) contra bases públicas
- Sanções (OFAC, ListaNegra)
- Comportamento de fraude (histórico, velocity)
- Workflow de aprovação manual (Compliance team)
- Decisão automática (APPROVE, DENY, REVIEW)

Stack: **Vanir API → Risk Engine (gRPC)**

## Contexto

Fluxo de onboarding:
```
1. POST /api/v1/merchants (status: PENDING)
2. Vanir persiste Merchant em PENDING state
3. KYB Broker inicia validação assíncrona
4. Risk Engine analisa documento, sanções, histórico
5. Decisão:
   - AUTO_APPROVE → Merchant.activate() → status: ACTIVE
   - AUTO_DENY → Merchant.deactivate() → status: DEACTIVATED
   - REVIEW → aguarda aprovação manual (Compliance backoffice)
6. MerchantActivatedEvent ou MerchantDeactivatedEvent publicado
```

## Especificação

### KYB Service Interface

```java
public interface KYBBroker {

    /**
     * Inicia análise KYB de um Merchant
     */
    CompletableFuture<KYBDecision> evaluateMerchant(
        String merchantId,
        DocumentId document,
        String legalName,
        String email
    );

    /**
     * Verifica documento contra OFAC e sanções
     */
    CompletableFuture<SanctionCheckResult> checkSanctions(DocumentId document);

    /**
     * Calcula risco de fraude baseado em histórico
     */
    CompletableFuture<FraudRiskScore> evaluateFraudRisk(String merchantId, DocumentId document);
}

public record KYBDecision(
    String merchantId,
    KYBStatus status,          // AUTO_APPROVE, AUTO_DENY, REVIEW
    Double riskScore,          // 0.0 (low) to 1.0 (high)
    String reason,             // "Valid CNPJ", "Sanctioned entity", etc.
    Map<String, String> details,
    OffsetDateTime evaluatedAt
) {}

public enum KYBStatus {
    AUTO_APPROVE,  // auto → ACTIVE
    AUTO_DENY,     // auto → DEACTIVATED
    REVIEW         // awaits manual review
}
```

### Sanction Check (OFAC Integration)

```java
public record SanctionCheckResult(
    boolean isSanctioned,
    String matchedList,        // "OFAC SDN", "EU Sanctions", "BR Negative List"
    String matchReason,
    OffsetDateTime checkedAt
) {}

public interface SanctionProvider {

    /**
     * Verifica documento contra listas de sanções
     * Retorna true se encontrado em alguma lista
     */
    CompletableFuture<SanctionCheckResult> checkDocument(DocumentId document);
}

// Implementação: OFAC via HTTP
@ApplicationScoped
public class OFACProvider implements SanctionProvider {

    @Override
    public CompletableFuture<SanctionCheckResult> checkDocument(DocumentId document) {
        // Call external OFAC API with retry logic
        // Parse response, return result
        // Log activity for audit (without PII)
    }
}
```

### Fraud Risk Evaluation

```java
public record FraudRiskScore(
    Double score,              // 0.0 to 1.0
    String reason,
    List<RiskIndicator> indicators
) {}

public record RiskIndicator(
    String type,               // "velocity", "document_age", "email_domain", etc.
    Double weight,
    String value
) {}

@ApplicationScoped
public class FraudRiskEngine {

    public CompletableFuture<FraudRiskScore> evaluate(DocumentId document) {
        var indicators = new ArrayList<RiskIndicator>();

        // Check velocity: multiple registrations same document in 24h
        if (hasManyRegistrationsIn24h(document)) {
            indicators.add(new RiskIndicator("velocity", 0.4, "8 registrations in 24h"));
        }

        // Check document age: CNPJ/CPF recently registered
        if (isDocumentRecent(document)) {
            indicators.add(new RiskIndicator("document_age", 0.2, "CNPJ registered < 6 months"));
        }

        // Email domain reputation
        if (isDisposableEmailDomain(document)) {
            indicators.add(new RiskIndicator("email_domain", 0.3, "Disposable email provider"));
        }

        double totalScore = indicators.stream()
            .mapToDouble(RiskIndicator::weight)
            .sum();

        return CompletableFuture.completedFuture(
            new FraudRiskScore(totalScore, "Risk assessment complete", indicators)
        );
    }
}
```

### Workflow: Async KYB Decision

```java
@ApplicationScoped
public class MerchantKYBOrchestrator {

    @Inject MerchantRepository merchantRepository;
    @Inject KYBBroker kybBroker;
    @Inject MerchantService merchantService;
    @Inject Tracer tracer;

    // Triggered after Merchant.create() → persisted in PENDING state
    @Transactional
    public void initiateKYBFlow(String merchantId) {
        var merchant = merchantRepository.findById(merchantId)
            .orElseThrow(() -> new MerchantNotFoundException(merchantId));

        var span = tracer.spanBuilder("kyb.initiated")
            .setAttribute("merchant.id", merchantId)
            .startSpan();

        kybBroker.evaluateMerchant(
            merchantId,
            new DocumentId(merchant.document()),
            merchant.legalName(),
            merchant.email()
        ).thenAccept(decision -> handleKYBDecision(decision, merchantId))
            .exceptionally(error -> {
                LOG.error("KYB evaluation failed for merchant {}", merchantId, error);
                // Schedule retry, or mark for manual review
                return null;
            });
    }

    private void handleKYBDecision(KYBDecision decision, String merchantId) {
        switch (decision.status()) {
            case AUTO_APPROVE:
                merchantService.activate(merchantId, "KYB auto-approved");
                break;

            case AUTO_DENY:
                merchantService.deactivate(merchantId, "KYB auto-denied: " + decision.reason());
                break;

            case REVIEW:
                // Create task for Compliance team
                LOG.info("KYB Review required for {}: risk_score={}, reason={}",
                    merchantId, decision.riskScore(), decision.reason());
                createComplianceReviewTask(merchantId, decision);
                break;
        }
    }
}
```

### REST Endpoint for Manual Review (Compliance Backoffice)

```java
@Path("/api/v1/merchants/{id}/kyb-review")
@ApplicationScoped
public class KYBReviewResource {

    @Inject MerchantService merchantService;
    @Inject ComplianceAudit auditService;

    @POST
    @Transactional
    public Response approveKYB(
        @PathParam("id") String merchantId,
        @Valid KYBReviewRequest request
    ) throws MerchantNotFoundException {
        merchantService.activate(merchantId, "KYB approved by compliance: " + request.notes());
        auditService.logReview(merchantId, "APPROVED", request.reviewedBy(), request.notes());
        return Response.ok().build();
    }

    @POST
    @Path("deny")
    @Transactional
    public Response denyKYB(
        @PathParam("id") String merchantId,
        @Valid KYBReviewRequest request
    ) throws MerchantNotFoundException {
        merchantService.deactivate(merchantId, "KYB denied: " + request.notes());
        auditService.logReview(merchantId, "DENIED", request.reviewedBy(), request.notes());
        return Response.ok().build();
    }
}

public record KYBReviewRequest(
    @NotBlank String notes,
    @NotBlank String reviewedBy
) {}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: KYB (Know Your Business) Validation

  Scenario: Valid CNPJ auto-approves merchant
    Given I POST /api/v1/merchants with valid CNPJ "12.345.678/0001-99"
    And OFAC check returns no match
    And fraud risk score < 0.3
    When KYB evaluation completes
    Then Merchant transitions from PENDING → ACTIVE
    And MerchantActivatedEvent is published

  Scenario: Sanctioned merchant auto-denied
    Given CNPJ "99.999.999/9999-99" is in OFAC SDN list
    When KYB evaluation runs
    Then KYBDecision.status is AUTO_DENY
    And Merchant transitions to DEACTIVATED
    And MerchantDeactivatedEvent contains sanction reason

  Scenario: High fraud risk requires manual review
    Given velocity check detects 8 registrations from same IP in 24h
    And fraud risk score = 0.75
    When KYB evaluation runs
    Then KYBDecision.status is REVIEW
    And Compliance backoffice receives task
    And Merchant remains in PENDING (no auto state change)

  Scenario: Compliance team approves merchant
    Given a Merchant in PENDING status with KYB REVIEW decision
    When Compliance officer POSTs to /api/v1/merchants/{id}/kyb-review/approve
    Then Merchant transitions to ACTIVE
    And audit log shows reviewer name and timestamp

  Scenario: Compliance team denies merchant
    Given a Merchant awaiting KYB review
    When Compliance officer POSTs to /api/v1/merchants/{id}/kyb-review/deny
    Then Merchant transitions to DEACTIVATED
    And reason includes compliance notes

  Scenario: Retry on temporary service failure
    Given OFAC service is temporarily unavailable
    When KYB evaluation is triggered
    Then evaluation is retried with exponential backoff
    And merchant remains PENDING during retries
    And after 5 failed attempts, escalated to manual review
```

## Sub-tarefas

1. **[VAN-004-A]** Design KYBBroker interface
2. **[VAN-004-B]** Implement SanctionProvider (OFAC integration)
3. **[VAN-004-C]** Implement FraudRiskEngine
4. **[VAN-004-D]** Implement MerchantKYBOrchestrator
5. **[VAN-004-E]** REST endpoint for manual review (Compliance team)
6. **[VAN-004-F]** Audit logging for KYB decisions
7. **[VAN-004-G]** Integration tests (KYB flow)

## Referências

- OFAC SDN List: https://home.treasury.gov/
- BR Negative List: https://www3.bcb.gov.br/

---

**Autor:** Eder
**Status:** Draft
