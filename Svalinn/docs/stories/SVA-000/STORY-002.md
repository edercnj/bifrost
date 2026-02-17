# SVA-000 / STORY-002: API gRPC de Certificados (SignIdentity/RotateIdentity)

**Epic:** SVA-000 — Fundação Svalinn
**Status:** Draft
**Bloqueada Por:** STORY-001 (Trust Broker Core)
**Prioridade:** CRÍTICA
**Autor:** Bifrost Architect
**Data:** 2026-02-16

## Objetivo

Especificar a API gRPC que expõe as operações de emissão de certificados do Svalinn:

- **SignIdentity**: Emite novo certificado para identidade requerida (Device, Service, Validator)
- **RotateIdentity**: Renova certificado existente (rotação com zero-downtime)
- **RevokeCertificate**: Revoga certificado antes de expirar
- **GetCertificateStatus**: Consulta status de um certificado
- **ListCertificates**: Lista certificados por workload_id ou status

Interface em Protobuf v3, implementada em Quarkus com async/reactive para alta concorrência.

## Contexto

A API gRPC é a **interface pública** do Svalinn. Ela é consumida por:

1. **Muninn SDK (Devices)**: CSR de dispositivos móveis
2. **Yggdrasil Sidecar**: Rotação de certificados Workload
3. **cert-manager (K8s Operator)**: Injeção de identidade em Pods
4. **Admin CLI**: Operações de revogação e auditoria
5. **Muninn Dashboard**: Visualização de certificados ativos

Deve suportar alta concorrência (100+k requisições simultâneas em Bifrost global), retry automático, idempotência, e observabilidade completa via OpenTelemetry.

## Especificação

### 1. Componentes Envolvidos

| Componente | Papel | Tecnologia |
|:---|:---|:---|
| **Svalinn gRPC Server** | Expõe serviços RPC | Quarkus gRPC (io.quarkus:quarkus-grpc), Protobuf v3 |
| **Request Validator** | Valida CSR, Activation Code | Java logic, Keycloak |
| **OPA Policy Evaluator** | Autorização descentralizada | OPA bundle, evaluation engine |
| **Vault Client** | Chama PKI Sign API | Vault HTTP client (async) |
| **Metadata Repository** | Persiste certificado metadata | YugabyteDB, Panache |
| **Audit Logger** | Registra operações | immuDB writer |
| **Tracer** | Distributed tracing | OpenTelemetry API |

### 2. Protobuf Service Contract

```protobuf
syntax = "proto3";

package bifrost.svalinn.v1;

import "google/protobuf/timestamp.proto";

// ============================================================================
// Serviço Principal
// ============================================================================

service CertificateService {
  // Emite novo certificado para identidade
  rpc SignIdentity(SignIdentityRequest) returns (IssuedCertificateResponse);

  // Renova certificado existente (rotação)
  rpc RotateIdentity(RotateIdentityRequest) returns (IssuedCertificateResponse);

  // Revoga certificado antes de expirar
  rpc RevokeCertificate(RevokeCertificateRequest) returns (RevokeCertificateResponse);

  // Consulta status de certificado
  rpc GetCertificateStatus(GetCertificateStatusRequest) returns (CertificateStatus);

  // Lista certificados por filtros
  rpc ListCertificates(ListCertificatesRequest) returns (ListCertificatesResponse);

  // Consulta status do serviço Svalinn
  rpc HealthCheck(HealthCheckRequest) returns (HealthCheckResponse);
}

// ============================================================================
// Request/Response Messages
// ============================================================================

message SignIdentityRequest {
  // CSR em formato PEM
  string csr_pem = 1;

  // Tipo de workload
  WorkloadType workload_type = 2;

  // ID único do workload
  string workload_id = 3;

  // Opcional: Código de ativação (obrigatório para DEVICE)
  string activation_code = 4;

  // Opcional: ID da célula regional
  string cell_id = 5;

  // TTL desejado em segundos (Svalinn impõe máximo baseado em workload_type)
  int32 ttl_seconds = 6;

  // Correlação para rastreamento
  string correlation_id = 7;
}

message RotateIdentityRequest {
  // CSR novo em formato PEM
  string csr_pem = 1;

  // Certificado anterior (PEM) para validação
  string previous_certificate_pem = 2;

  // Workload type (confirmar)
  WorkloadType workload_type = 3;

  // Workload ID (confirmar)
  string workload_id = 4;

  // Opcional: cell_id
  string cell_id = 5;

  // TTL desejado
  int32 ttl_seconds = 6;

  // Correlação
  string correlation_id = 7;
}

message RevokeCertificateRequest {
  // SHA-256 thumbprint do certificado a revogar
  string certificate_id = 1;

  // Razão da revogação (enumerado)
  RevocationReason reason = 2;

  // Comentário opcional
  string comment = 3;

  // Actor information (quem está revogando)
  string actor_id = 4;  // Usuário Keycloak ou Service Account

  // Correlação
  string correlation_id = 5;
}

message GetCertificateStatusRequest {
  // SHA-256 thumbprint do certificado
  string certificate_id = 1;

  // Opcional: validar revogação contra CRL
  bool check_revocation = 2;
}

message ListCertificatesRequest {
  // Filtro por workload_id (pode ser wildcard)
  string workload_id_filter = 1;

  // Filtro por workload_type
  WorkloadType workload_type = 2;

  // Filtro por status
  CertificateStatusEnum status = 3;

  // Paginação
  int32 page_number = 4;    // 0-indexed
  int32 page_size = 5;      // Default 50, max 1000

  // Ordenação
  string order_by = 6;      // "issued_at:desc", "expires_at:asc"
}

message IssuedCertificateResponse {
  // Certificado assinado em PEM
  string certificate_pem = 1;

  // Cadeia de certificados (Intermediate + Root) em PEM
  repeated string ca_chain_pem = 2;

  // Metadados
  CertificateMetadata metadata = 3;

  // Timestamp Unix quando rotação é recomendada
  int64 rotation_recommended_at = 4;

  // Endpoint gRPC para rotação
  string renewal_endpoint = 5;

  // Duração sugerida para retry em caso de falha (segundos)
  int32 retry_after_seconds = 6;
}

message RevokeCertificateResponse {
  // Status da revogação
  RevocationStatus status = 1;

  // ID da entrada no audit log
  string audit_log_id = 2;

  // Mensagem de status
  string message = 3;

  // Timestamp quando revogação foi processada
  int64 revoked_at_timestamp = 4;

  // ETA para inclusão em CRL
  int64 crl_update_timestamp = 5;
}

message CertificateStatus {
  // ID do certificado
  string certificate_id = 1;

  // Status atual
  CertificateStatusEnum status = 2;

  // Metadados completos
  CertificateMetadata metadata = 3;

  // Revocation info (se revogado)
  RevocationInfo revocation_info = 4;

  // Validação de revogação contra CRL
  RevocationCheckResult revocation_check = 5;
}

message ListCertificatesResponse {
  // Lista de certificados (apenas metadados, não PEM)
  repeated CertificateMetadata certificates = 1;

  // Paginação
  int32 total_count = 2;
  int32 page_number = 3;
  int32 page_size = 4;
}

message CertificateMetadata {
  // ID do certificado (SHA-256 thumbprint)
  string certificate_id = 1;

  // SPIFFE ID
  string spiffe_id = 2;

  // Workload
  WorkloadType workload_type = 3;
  string workload_id = 4;

  // Datas
  int64 issued_at = 5;       // Unix timestamp
  int64 expires_at = 6;      // Unix timestamp
  int64 rotation_at = 7;     // Quando rotação é recomendada

  // Algoritmo
  string public_key_algorithm = 8;  // "ECDSA-P256", "ECDSA-P384", "RSA-2048"

  // Serial number
  string serial_number = 9;

  // Status
  CertificateStatusEnum status = 10;

  // Cell ID
  string cell_id = 11;
}

message RevocationInfo {
  // Data de revogação
  int64 revoked_at = 1;

  // Razão
  RevocationReason reason = 2;

  // Quem revogou
  string revoked_by = 3;

  // Comentário
  string comment = 4;
}

message RevocationCheckResult {
  // Status: NOT_REVOKED, REVOKED, CRL_UNAVAILABLE
  string status = 1;

  // Timestamp do último CRL verificado
  int64 crl_checked_at = 2;

  // Mensagem
  string message = 3;
}

message HealthCheckRequest {
  // Opcional: verificar subcomponentes
  bool check_vault = 1;
  bool check_database = 2;
  bool check_opa = 3;
}

message HealthCheckResponse {
  // Status geral
  enum HealthStatus {
    UNKNOWN = 0;
    SERVING = 1;
    NOT_SERVING = 2;
  }
  HealthStatus status = 1;

  // Detalhes por componente
  map<string, ComponentHealth> component_status = 2;

  // Timestamp do health check
  int64 checked_at = 3;
}

message ComponentHealth {
  enum Status {
    UNKNOWN = 0;
    OK = 1;
    DEGRADED = 2;
    ERROR = 3;
  }
  Status status = 1;
  string message = 2;
  int64 last_check_at = 3;
}

// ============================================================================
// Enums
// ============================================================================

enum WorkloadType {
  WORKLOAD_TYPE_UNSPECIFIED = 0;
  DEVICE = 1;          // Mobile/Web SDK
  SIDECAR = 2;         // Yggdrasil regional Sidecar
  SERVICE = 3;         // Microserviço (Huginn, Vanir, etc)
  VALIDATOR = 4;       // PoA validator
}

enum CertificateStatusEnum {
  STATUS_UNSPECIFIED = 0;
  ACTIVE = 1;
  RENEWING = 2;
  EXPIRED = 3;
  REVOKED = 4;
  PENDING = 5;
}

enum RevocationReason {
  REASON_UNSPECIFIED = 0;
  UNSPECIFIED = 1;
  KEY_COMPROMISE = 2;
  CA_COMPROMISE = 3;
  AFFILIATION_CHANGED = 4;
  SUPERSEDED = 5;
  CESSATION_OF_OPERATION = 6;
  CERTIFICATE_HOLD = 7;
  REMOVE_FROM_CRL = 8;
  PRIVILEGE_WITHDRAWN = 9;
  AA_COMPROMISE = 10;
}

enum RevocationStatus {
  REVOCATION_STATUS_UNSPECIFIED = 0;
  REVOCATION_ACCEPTED = 1;
  REVOCATION_PENDING = 2;
  REVOCATION_FAILED = 3;
}
```

### 3. Error Handling & Response Codes

```
gRPC Status Code | HTTP | Contexto
─────────────────────────────────────────────────────────────────────────
OK (0)           | 200  | Sucesso
INVALID_ARGUMENT | 400  | CSR malformado, Activation Code inválido
UNAUTHENTICATED  | 401  | Keycloak MFA falhou, token expirado
PERMISSION_DENIED| 403  | OPA policy bloqueou (operador sem permissão)
NOT_FOUND        | 404  | Certificado não encontrado
ALREADY_EXISTS   | 409  | Mercadoria/Dispositivo já tem certificado ativo
RESOURCE_EXHAUSTED| 429 | Rate limiting excedido
UNAVAILABLE      | 503  | Vault/YugabyteDB/immuDB indisponíveis
INTERNAL         | 500  | Erro inesperado (logar contexto completo)
```

**Exemplo Error Response:**
```protobuf
message ErrorDetail {
  string code = 1;                   // "CSR_VALIDATION_FAILED"
  string message = 2;                // "CSR signature verification failed"
  map<string, string> context = 3;   // {"csr_hash": "abc123", "error_detail": "..."}
  string correlation_id = 4;         // Para rastreamento
  int64 timestamp = 5;               // Unix timestamp
}
```

### 4. Diagrama de Fluxo: SignIdentity Request

```mermaid
graph TD
    A["Client: SignIdentityRequest<br/>(CSR, Activation Code)"] -->|gRPC| B["Svalinn API Server"]
    B --> C["Validate CSR<br/>(Format, Signature, PubKey Alg)"]
    C -->|❌ Invalid| D["Return INVALID_ARGUMENT<br/>400"]
    C -->|✅ Valid| E["Validate Activation Code<br/>(Keycloak)"]
    E -->|❌ Invalid/Expired| F["Return UNAUTHENTICATED<br/>401"]
    E -->|✅ Valid| G["Validate Merchant Status<br/>(Vanir)"]
    G -->|❌ Inactive| H["Return PERMISSION_DENIED<br/>403"]
    G -->|✅ Active| I["OPA Policy Evaluation<br/>(workload_type, workload_id)"]
    I -->|❌ Denied| J["Return PERMISSION_DENIED<br/>403"]
    I -->|✅ Allowed| K["Call Vault Sign API<br/>(CSR, Role, TTL)"]
    K -->|❌ Vault Error| L["Return UNAVAILABLE<br/>503"]
    K -->|✅ Cert Issued| M["Store Metadata<br/>(YugabyteDB)"]
    M --> N["Audit Log<br/>(immuDB: ISSUED)"]
    N --> O["Return IssuedCertificateResponse<br/>200"]
    O -->|gRPC| P["Client: Stores cert<br/>in Secure Enclave"]

    style A fill:#e1f5ff
    style P fill:#c8e6c9
    style D fill:#ffcdd2
    style F fill:#ffcdd2
    style H fill:#ffcdd2
    style J fill:#ffcdd2
    style L fill:#ffcdd2
```

### 5. Retry Strategy & Idempotency

**Idempotency Key:**
- Client deve providenciar `correlation_id` único (UUID v4)
- Svalinn armazena mapeamento: `{correlation_id → response}` em cache (TTL 24h)
- Se mesmo `correlation_id` é reenviado, retorna resposta cacheada (sem re-processar)

```
Cenário: Device envia CSR, recebe Issued, mas rede cai antes de confirmação
────────────────────────────────────────────────────────────────────────
T1: Device → Svalinn: SignIdentityRequest {correlation_id: "uuid-abc"}
T2: Svalinn → Vault: Sign
T3: Svalinn: Cria metadata YugabyteDB
T4: Svalinn → immuDB: Log "ISSUED"
T5: Svalinn → Device: IssuedCertificateResponse (REDE CAI)
    Device não recebe, timeout

T6: Device → Svalinn: SignIdentityRequest {correlation_id: "uuid-abc"} (retry)
T7: Svalinn: Lookup cache, encontra resposta anterior
T8: Svalinn → Device: IssuedCertificateResponse (cached, idempotent!)
```

### 6. Observabilidade

**Spans OpenTelemetry:**
```
svalinn.sign-identity (root span)
├── svalinn.validate-csr
├── svalinn.validate-activation-code
├── svalinn.check-merchant-status
├── svalinn.opa-policy-eval
├── vault.sign-certificate
├── db.store-metadata
└── immodb.audit-log
```

**Métricas:**
```
svalinn_certificate_issued{workload_type, cell_id} Counter
svalinn_certificate_rotated{workload_type} Counter
svalinn_certificate_revoked{revocation_reason} Counter
svalinn_sign_identity_duration_seconds{status} Histogram (ok, invalid_csr, auth_failed, vault_error)
svalinn_opa_policy_denials{policy_rule} Counter
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Svalinn Certificate Service API

  Scenario: SignIdentity with valid CSR and Activation Code
    Given a Device has generated a CSR with ECDSA-P256 public key
    And a valid Activation Code is available
    When Device calls SignIdentity(csr_pem, DEVICE, device_id, activation_code)
    Then Svalinn validates CSR signature
    And Svalinn validates Activation Code against Keycloak
    And Svalinn queries Vanir to confirm Merchant is ACTIVE
    And OPA policy permits DEVICE workload for this Merchant
    And Svalinn calls Vault Sign API with role "device"
    And Vault returns signed certificate with SPIFFE ID
    Then Svalinn stores metadata in YugabyteDB
    And Svalinn logs ISSUED event to immuDB
    And response IssuedCertificateResponse includes:
      - certificate_pem (Device cert)
      - ca_chain_pem (Intermediate + Root)
      - rotation_recommended_at (72h - 33%)
      - renewal_endpoint (gRPC address)
    And status is OK (200)

  Scenario: SignIdentity with malformed CSR
    Given a Device sends a malformed CSR
    When Svalinn receives SignIdentityRequest
    Then Svalinn validates CSR format
    And CSR validation fails
    And response status is INVALID_ARGUMENT (400)
    And error includes correlation_id for tracing

  Scenario: SignIdentity with expired Activation Code
    Given Activation Code was issued 30 minutes ago
    And Activation Code TTL is 15 minutes
    When Device calls SignIdentity with expired code
    Then Svalinn validates Activation Code against Keycloak
    And Keycloak returns "Code expired"
    And response status is UNAUTHENTICATED (401)

  Scenario: RotateIdentity preserves workload identity
    Given Device has valid certificate expiring in 48h
    When Device generates new CSR (same public key? optional)
    And Device calls RotateIdentity(new_csr, old_cert_pem, DEVICE, device_id)
    Then Svalinn validates new CSR
    And Svalinn retrieves old certificate metadata
    And Svalinn validates that device_id matches old certificate
    And OPA policy permits ROTATE for this Device
    And Svalinn calls Vault Sign with role "device"
    Then Vault issues new certificate with:
      - Same SPIFFE ID
      - Same workload_id
      - New serial number
      - Fresh TTL (72h)
    And old certificate status = RENEWING (grace period)
    And new certificate status = ACTIVE
    And response includes rotation_recommended_at for next rotation

  Scenario: RevokeCertificate with proper authorization
    Given a Merchant wants to revoke a compromised device certificate
    When admin calls RevokeCertificate(cert_id, reason=KEY_COMPROMISE)
    Then Svalinn validates admin has CERT_ADMIN role in Keycloak
    And Svalinn finds certificate in YugabyteDB
    And Svalinn calls Vault revoke endpoint
    And Vault adds certificate to CRL
    And Svalinn marks certificate status = REVOKED
    And Svalinn logs REVOKED event to immuDB (actor_id, reason, timestamp)
    And response RevokeCertificateResponse includes:
      - status = REVOCATION_ACCEPTED
      - crl_update_timestamp (< 60 seconds)
    And status is OK (200)

  Scenario: ListCertificates with pagination
    Given Merchant has 150 active device certificates
    When admin calls ListCertificates(workload_id_filter="M-123", page_number=0, page_size=50)
    Then Svalinn queries YugabyteDB with filters
    And returns 50 CertificateMetadata objects
    And response includes:
      - certificates (array of metadata)
      - total_count = 150
      - page_number = 0
      - page_size = 50
    And subsequent call ListCertificates(..., page_number=1) returns next 50

  Scenario: HealthCheck verifies all components
    When client calls HealthCheck(check_vault=true, check_database=true, check_opa=true)
    Then Svalinn checks:
      - Vault connectivity (POST /sys/health)
      - YugabyteDB connectivity (SELECT 1)
      - immuDB connectivity (health check)
      - OPA bundle freshness
    And response includes component_status map with OK/DEGRADED/ERROR
    And if Vault is down, status = NOT_SERVING (503)

  Scenario: Idempotent SignIdentity with correlation_id
    Given Device sends SignIdentityRequest with correlation_id="uuid-1"
    When Svalinn processes and returns IssuedCertificateResponse
    And Device sends SAME request again (network retry)
    Then Svalinn checks idempotency cache
    And returns SAME IssuedCertificateResponse (cached)
    And does NOT call Vault again
    And does NOT create duplicate audit log entries
    And status is OK (200)
```

## Sub-tarefas de Documentação

- [ ] Protobuf message versioning strategy
- [ ] Rate limiting configuration (per API Key, per IP)
- [ ] API authentication (mTLS for service-to-service, API Key for external clients)
- [ ] Client library examples (Go, Python, Java)
- [ ] gRPC load balancing strategy
- [ ] Circuit breaker patterns for external dependencies

## Referências

- [gRPC Protocol Buffers v3](https://developers.google.com/protocol-buffers/docs/proto3)
- [gRPC Best Practices](https://grpc.io/docs/guides/performance-best-practices/)
- [Google Cloud Error Model](https://cloud.google.com/apis/design/errors)
- [OpenTelemetry gRPC Instrumentation](https://opentelemetry.io/docs/instrumentation/java/automatic/agent-config/)

---

**Próxima Story:** STORY-003 (CRL Distribution)
