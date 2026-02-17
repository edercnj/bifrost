# SVA-000 / STORY-004: OPA Policy Engine

**Epic:** SVA-000
**Status:** Draft
**Bloqueada Por:** STORY-001
**Prioridade:** ALTA

## Objetivo

Integrar Open Policy Agent (OPA) para decisões de autorização descentralizadas. Políticas definem quem pode solicitar que tipo de certificado, com fallback permissivo em outage.

## Especificação

### OPA Bundle Structure

```
bifrost-opa-bundle.tar.gz
├── policy/
│   ├── certificate.rego           # Regras de emissão de certificado
│   ├── revocation.rego            # Regras de revogação
│   └── merchant_permission.rego   # Permissões por merchant
├── data/
│   ├── merchants.json             # Master merchant data snapshot
│   └── operators.json             # Authorized operators
└── manifest.json
```

### Rego Policy Example

```rego
# policy/certificate.rego

package bifrost.certificate

import data.merchants

# Allow DEVICE certificate if Merchant is ACTIVE
allow_device_certificate {
    input.workload_type == "DEVICE"
    merchant := merchants[input.workload_id]
    merchant.status == "ACTIVE"
    merchant.suspension_until < now
}

# Allow SERVICE certificate if Service is in allowlist
allow_service_certificate {
    input.workload_type == "SERVICE"
    input.workload_id in ["sidecar", "huginn", "vanir", "yggdrasil-controller"]
}

# Allow VALIDATOR only if explicitly authorized
allow_validator_certificate {
    input.workload_type == "VALIDATOR"
    input.workload_id in data.authorized_validators
}

# Deny everything else by default
default allow = false

allow {
    allow_device_certificate
}

allow {
    allow_service_certificate
}

allow {
    allow_validator_certificate
}

# Reason for denial (for audit)
deny_reason[msg] {
    not allow
    input.workload_type == "DEVICE"
    merchant := merchants[input.workload_id]
    merchant.status != "ACTIVE"
    msg := sprintf("Merchant %s is %s", [input.workload_id, merchant.status])
}

deny_reason[msg] {
    not allow
    input.workload_type == "DEVICE"
    not merchants[input.workload_id]
    msg := sprintf("Merchant %s not found", [input.workload_id])
}
```

### Evaluation at SignIdentity

```
SignIdentityRequest
    ↓
OPA Evaluator:
  input: {
    workload_type: "DEVICE",
    workload_id: "M-123456789012345",
    cell_id: "CELL-BR-SP-01"
  }
  bundle: bifrost-opa-bundle.tar.gz
  timeout: 2 seconds
    ↓
  Query: data.bifrost.certificate.allow
    ↓
  Result: {allow: true, deny_reason: []}
    or
  Result: {allow: false, deny_reason: ["Merchant is SUSPENDED"]}
    ↓
  Return to SignIdentity
    │
    ├→ allow=true → proceed to Vault
    └→ allow=false → return PERMISSION_DENIED (403)
```

### Configuration

```properties
# application.properties
quarkus.opa.enabled=true
quarkus.opa.url=http://opa:8181
quarkus.opa.bundle=bifrost-opa-bundle
quarkus.opa.timeout=2000              # 2 seconds
quarkus.opa.failopen=true             # On timeout: allow (permissive fallback)
quarkus.opa.cache-ttl=300             # Cache bundle 5 minutes
```

### Failopen Behavior

If OPA is unavailable (timeout, network error):
1. Log WARN: "OPA unavailable, using failopen policy"
2. If `failopen=true`: ALLOW request (optimistic)
3. If `failopen=false`: DENY request (pessimistic)
4. Audit: log FAILOPEN event with reason

Bifrost uses `failopen=true` to prioritize availability over strict policy enforcement.

## Gherkin

```gherkin
Scenario: Certificate request allowed by OPA
  Given Merchant M-123 is ACTIVE in Vanir
  And OPA bundle includes rule: allow_device_certificate
  When SignIdentityRequest arrives for workload_id=M-123, type=DEVICE
  Then OPA evaluates policy/certificate.rego
  And result.allow = true
  And Svalinn proceeds to Vault signing
  And status is 200

Scenario: Certificate request denied by OPA
  Given Merchant M-456 is SUSPENDED
  When SignIdentityRequest arrives for M-456
  Then OPA evaluates and finds deny_reason
  And result.allow = false
  And Svalinn returns PERMISSION_DENIED (403)
  And audit log includes deny_reason

Scenario: OPA failopen on timeout
  Given OPA is unavailable (network error)
  And quarkus.opa.failopen=true
  When SignIdentityRequest arrives
  Then OPA evaluation times out after 2 seconds
  And Svalinn allows request (failopen behavior)
  And logs FAILOPEN_USED event
  And audit log tracks uncertainty
```

---

**Próxima Story:** STORY-005 (Sidecar Injection)
