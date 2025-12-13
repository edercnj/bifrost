---
id: svalinn-api
title: Svalinn API (The Gatekeeper)
type: Component-Architecture
version: 2.3.0
compatibility: ["muninn-v2.2", "hashicorp-vault-v1.15"]
tech_stack: ["Go 1.22", "gRPC", "Protobuf", "Keycloak"]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Draft
---

**Tipo:** Componente (Service)
**Responsabilidade:** Interface de emissão, rotação e revogação de identidade. Atua como gatekeeper para o Vault, aplicando políticas de negócio e autenticação antes de permitir assinaturas.

---

## 1. Visão Geral

O **Svalinn API** é a interface pública do sistema de PKI do Bifrost. Ele isola o motor criptográfico (Vault) do mundo externo, garantindo que apenas requisições autenticadas e autorizadas resultem em assinaturas digitais.

> **Filosofia:** "Trust Identify, Verify Policy."
> O serviço nunca manipula chaves privadas de dispositivos. Ele apenas valida a intenção (CSR) e delega a assinatura para o Vault.

### 1.1 Responsabilidades

1. **Identity Issuer:**

   - Recebe CSRs (Certificate Signing Requests) de dispositivos.
   - Valida Tokens de Ativação (via Keycloak) para novos dispositivos.
   - Solicita ao Vault a assinatura do certificado.

2. **Identity Rotator:**

   - Gerencia a renovação de certificados via mTLS (o certificado antigo autentica a emissão do novo).

3. **Revocation Manager:**

   - Recebe comandos de revogação do Backoffice.
   - Persiste o status de revogação para ser consumido pelo `svalinn-crl-distributor`.

4. **Audit Logger:**
   - Registra metadados de todas as operações (Emissão, Falha, Revogação) no YugabyteDB.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Svalinn API (Service Layer)

    Person(device, "Device / SDK", "Solicita Identidade")
    Person(admin, "Security Operator", "Solicita Revogação")

    Container_Boundary(svalinn_boundary, "Svalinn Service") {
        Container(grpc_server, "gRPC Server", "Go/gRPC", "Endpoint externo (mTLS)")
        Container(policy_engine, "Policy Engine", "Go", "Valida regras (ex: Rate Limit, Activation Code)")
        Container(audit_logger, "Audit Logger", "Go/Async", "Envia logs para Sidecar")
        Container(vault_client, "Vault Client", "Go", "Conecta no PKI Engine")
    }

    System_Ext(keycloak, "Keycloak", "Identity Provider (Humans)")
    System_Ext(vault, "HashiCorp Vault", "PKI Engine & Signer")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Unified Persistence Agent")
    System_Ext(db, "YugabyteDB", "Audit & Revocation Store")

    Rel(device, grpc_server, "1. SignIdentity (CSR)", "gRPC/mTLS")
    Rel(grpc_server, policy_engine, "2. Validate Request")
    Rel(policy_engine, keycloak, "3. Validate Token", "HTTPS")
    Rel(policy_engine, vault_client, "4. Sign CSR", "Vault Protocol")
    Rel(vault_client, vault, "5. Sign", "mTLS")
    Rel(audit_logger, sidecar, "6. Emit Log", "gRPC")
    Rel(sidecar, db, "7. Persist", "SQL")
```

---

## 3. Contratos e Interfaces (gRPC)

O serviço expõe uma API gRPC oficial para todos os clientes (SDKs e Serviços).

```protobuf
syntax = "proto3";
package bifrost.svalinn.v1;

service CertificateAuthority {
  // Usado no Onboarding (com token de ativação)
  rpc SignIdentity (SignRequest) returns (SignResponse);

  // Usado na Renovação (autenticado via mTLS atual)
  rpc RotateIdentity (RotateRequest) returns (SignResponse);

  // Usado pelo Portal para revogar
  rpc RevokeCertificate (RevokeRequest) returns (RevokeResponse);
}

message SignRequest {
  bytes csr_pem = 1;           // O CSR gerado no device
  string activation_code = 2;  // Prova de autorização inicial
  string device_fingerprint = 3;
}

message SignResponse {
  bytes certificate_pem = 1;   // O certificado assinado
  bytes ca_chain_pem = 2;      // A cadeia de confiança (Intermediate + Root)
  int64 expires_at = 3;
}

message RotateRequest {
  bytes csr_pem = 1;           // Novo CSR assinado com a nova chave privada
  // A autenticação é feita via mTLS com o certificado antigo (Identity existente)
}

message RevokeRequest {
  string serial_number = 1;    // Serial do certificado a revogar
  string reason = 2;           // Motivo (ex: "key_compromise", "cessation_of_operation")
  string operator_id = 3;      // ID do operador solicitante
}

message RevokeResponse {
  bool success = 1;
  int64 revocation_time = 2;
}
```

### 3.1 Tratamento de Erros

| Código gRPC         | Situação                          | Ação do Cliente                             |
| :------------------ | :-------------------------------- | :------------------------------------------ |
| `INVALID_ARGUMENT`  | CSR malformado ou Token inválido. | Não retentar. Corrigir input.               |
| `UNAUTHENTICATED`   | Token expirado ou mTLS falhou.    | Solicitar novo token ou intervenção manual. |
| `PERMISSION_DENIED` | Device bloqueado ou revogado.     | Abortar operação.                           |
| `UNAVAILABLE`       | Vault ou DB fora do ar.           | Retry com Backoff (Exponential).            |

---

## 4. Observabilidade

| Métrica                             | Tipo      | Descrição                                                    |
| :---------------------------------- | :-------- | :----------------------------------------------------------- |
| `svalinn_certificates_issued_total` | Counter   | Total de certificados emitidos. Labels: `type` (new/rotate). |
| `svalinn_signing_latency_seconds`   | Histogram | Latência da assinatura no Vault.                             |
| `svalinn_auth_failures_total`       | Counter   | Falhas de validação de token ou mTLS.                        |

---

## 5. Dependências

| Componente            | Criticidade                          | Ação em Falha                                                                     |
| :-------------------- | :----------------------------------- | :-------------------------------------------------------------------------------- |
| **HashiCorp Vault**   | BLOQUEANTE                           | Serviço retorna `UNAVAILABLE`. Nenhuma emissão possível.                          |
| **Yggdrasil Sidecar** | NECESSÁRIO (Auditoria)               | Se falhar, serviço entra em modo "Fail-Close" ou "Buffer" (dependendo da config). |
| **Keycloak**          | ESTRITAMENTE NECESSÁRIO (Onboarding) | Falha apenas em novos cadastros. Rotação (que usa mTLS) continua funcionando.     |
| **YugabyteDB**        | NECESSÁRIO (via Sidecar)             | Persistência final dos logs.                                                      |
