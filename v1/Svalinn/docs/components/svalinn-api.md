---
id: svalinn-api
title: Svalinn API (PKI Interface)
type: Component-Architecture
version: 3.0.0
compatibility: ["svalinn-v3.0"]
tech_stack: ["Java 21", "gRPC", "Protobuf"]
domain: Security-API
owners: ["Bifrost Security Team"]
status: Final
---

# Svalinn API (PKI Interface)

**Svalinn API** é a porta de entrada para todas as operações criptográficas. É
usada por Apps (via Muninn SDK) para onboarding e por Operadores para revogação.

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    Client[Muninn SDK] -- "mTLS (Boot)" --> API[Svalinn API]
    API -- "Valida Token" --> Keycloak
    API -- "CSR" --> Core[Svalinn Core]

    Core -- "X.509" --> API
```

---

## 2. Especificações da API (gRPC)

### 2.1 Serviço: `Citizenship`

Gerencia o ciclo de vida da identidade do dispositivo.

```protobuf
service Citizenship {
  // Troca Token de Instalação por Certificado X.509
  rpc SignIdentity(CSRRequest) returns (CertificateBundle);

  // Renova certificado antes da expiração
  rpc RotateIdentity(RotateRequest) returns (CertificateBundle);

  // Obtém cadeia de confiança atualizada (Trust Anchor)
  rpc GetTrustBundle(Empty) returns (TrustBundle);
}

message CSRRequest {
  bytes csr_pem = 1;
  string activation_token = 2; // JWT temporário
  DeviceMetadata device_info = 3;
}
```

### 2.2 Serviço: `Revocation`

```protobuf
service Revocation {
  rpc RevokeCertificate(RevokeRequest) returns (Empty);
  rpc CheckStatus(SerialList) returns (StatusList); // OCSP-like
}
```

---

## 3. Lógica de Dados

### 3.1 Validação de Token

O `SignIdentity` requer um JWT de "One-Time-Use" gerado pelo Vanir no momento do
onboarding do Merchant.

---

## 4. Observabilidade

| Nome da Métrica             | Tipo    | Descrição              |
| :-------------------------- | :------ | :--------------------- |
| `svalinn_enrollments_total` | Counter | Sucesso vs Falha       |
| `svalinn_revocations_total` | Counter | Certificados revogados |
