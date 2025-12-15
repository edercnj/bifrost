---
id: svalinn-core
title: Svalinn Core (Trust Broker)
type: Component-Architecture
version: 2.3.0
compatibility: ["muninn-v2.2", "hashicorp-vault-v1.15"]
tech_stack: ["Go 1.22", "gRPC", "Protobuf", "Keycloak"]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Draft
---

**Tipo:** Componente (Core Service)
**Responsabilidade:** Coração do sistema de PKI. Centraliza as regras de negócio de emissão (Policy), validação de onboarding e orquestração de assinaturas com o Vault.

---

## 1. Visão Geral

O **Svalinn Core** (anteriormente `svalinn-api`) é o componente central que detém o domínio de segurança do Bifrost. Ele não é apenas uma "API" de passagem; ele é a autoridade que decide quem recebe uma identidade e quem é revogado.

> **Filosofia:** "O porteiro, não apenas a porta."
> Ele protege o Vault (o cofre) garantindo que apenas solicitações que satisfaçam todas as políticas de negócio (Business Rules) sejam assinadas.

### 1.1 Responsabilidades

1. **Identity Issuer (Policy Enforcement):**

   - Recebe CSRs e aplica validações de negócio (ex: O Merchant está ativo no Vanir? O dispositivo é confiável?).
   - Valida Tokens de Ativação (via Keycloak) para novos dispositivos.
   - Solicita ao Vault a assinatura do certificado _após_ aprovação.

2. **Identity Rotator:**

   - Gerencia a renovação de certificados via mTLS (o certificado antigo autentica a emissão do novo).

3. **Revocation Manager (Write Side):**

   - Centraliza a lógica de revogação. Quando o Backoffice solicita uma revogação, é o Core quem valida a permissão e altera o estado no DB/Vault.
   - O `svalinn-crl-distributor` é apenas um consumidor assíncrono desse estado (Read Side).

4. **Audit Logger:**
   - Registra com fidelidade (Audit Trail) todas as decisões tomadas.
   - Envia logs para Sidecar.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Svalinn Core (Service Layer)

    Person(device, "Device / SDK", "Solicita Identidade")
    Person(admin, "Security Operator", "Solicita Revogação")

    Container_Boundary(svalinn_boundary, "Svalinn Core") {
        Container(grpc_server, "gRPC Listener", "Go/gRPC", "Entrada de Comandos")
        Container(policy_engine, "Policy Engine", "Go", "Domain Logic / Regras de Negócio")
        Container(audit_logger, "Audit Logger", "Go/Async", "Envia logs para Sidecar")
        Container(consumer, "Merchant Status Consumer", "Go/AMQP", "Escuta eventos de suspensão do Vanir")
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

## 3. Fluxos Detalhados

Esta seção detalha os principais processos de negócio orquestrados pelo Svalinn Core.

### 3.1 Identity Issuer (Emissão de Identidade)

Este fluxo ocorre quando um dispositivo novo (Muninn) é ativado pela primeira vez. Ele requer um `ActivationCode` válido.

```mermaid
sequenceDiagram
    autonumber
    participant Device as 📱 Muninn SDK
    participant Core as 🛡️ Svalinn Core
    participant Keycloak as 🔐 Keycloak
    participant Vault as 🏛️ Vault
    participant Sidecar as 🧭 Sidecar (Audit)

    Note over Device, Core: 1. Chamada Inicial (Não autenticada via mTLS)
    Device->>Core: SignIdentity(CSR, ActivationCode, HardwareID)

    Note over Core, Keycloak: 2. Validação de Autorização
    Core->>Keycloak: ValidateToken(ActivationCode)
    alt Token Inválido
        Keycloak-->>Core: 401 Unauthorized
        Core-->>Device: Error: INVALID_TOKEN
    end

    Note over Core, Vault: 3. Assinatura Criptográfica
    Core->>Core: Validate Policy (Merchant Active?)
    Core->>Vault: Sign(CSR)
    Vault-->>Core: Certificate (X.509)

    Note over Core, Sidecar: 4. Auditoria Assíncrona
    Core-)Sidecar: EmitLog(Event: IDENTITY_ISSUED, HardwareID)

    Core-->>Device: Certificate + CA Chain
```

**Passo a Passo:**

1. **Request:** O SDK envia o CSR gerado no Secure Enclave junto com o Código de Ativação.
2. **Auth:** O Core valida o código no Keycloak (garantindo que pertence a um Merchant real).
3. **Policy:** Verifica se o Merchant está ativo e se o dispositivo não está na blacklist.
4. **Sign:** Ordena ao Vault que assine o CSR.
5. **Audit:** Envia evento de sucesso para o Sidecar (que persiste no YugabyteDB).
6. **Response:** Retorna o certificado assinado, permitindo que o dispositivo inicie conexões mTLS.

### 3.2 Identity Rotator (Renovação)

A renovação é automática e autenticada pelo certificado _atual_ antes de expirar.

```mermaid
sequenceDiagram
    autonumber
    participant Device as 📱 Muninn SDK
    participant Ingress as 🚪 mTLS Ingress
    participant Core as 🛡️ Svalinn Core
    participant Vault as 🏛️ Vault

    Note over Device, Ingress: 1. Conexão Segura
    Device->>Ingress: mTLS Handshake (Old Cert)
    Ingress->>Core: RotateIdentity(New CSR) + ClientIdentityContext

    Note over Core, Vault: 2. Validação e Assinatura
    Core->>Core: Verify Device Status (Active?)
    Core->>Vault: Sign(New CSR)
    Vault-->>Core: New Certificate

    Core-->>Device: New Certificate
```

**Diferença Chave:** Não há validação no Keycloak. A confiança é trasitiva: "Se você tem um certificado válido e não revogado, confiamos em você para renovar."

### 3.3 Revocation Manager

Fluxo administrativo disparado pelo Portal ou processos de segurança.

```mermaid
sequenceDiagram
    autonumber
    participant Admin as 👮 Security Operator
    participant Core as 🛡️ Svalinn Core
    participant Vault as 🏛️ Vault
    participant Sidecar as 🧭 Sidecar (DB)

    Admin->>Core: RevokeCertificate(Serial, Reason)

    Core->>Core: Valida Permissões (RBAC)

    par Atualiza Vault
        Core->>Vault: Revoke(Serial)
    and Persiste Evento (Source of Truth)
        Core->>Sidecar: PersistRevocation(Serial, Reason, Date)
    end

    Core-->>Admin: Success

    Note right of Sidecar: O "Distributor" lerá este evento<br/>do DB para gerar a CRL depois.
```

### 3.4 Bulk Revocation (Automated)

Processo assíncrono disparado pelo Vanir (`merchant.suspended`).

1. **Reverse Lookup:** `SELECT serial FROM certificates WHERE merchant_id = ? AND status = 'VALID'`
2. **Safety Breaker:** Se `count > 10.000`, pausa e emite alerta `CRITICAL` para aprovação manual (evita nuking acidental).
3. **Batch Execution:** Processa em janelas de 50 itens para não sobrecarregar o Vault.
4. **Distributor Trigger:** Ao final, notifica o Distributor para regenerar a CRL da região afetada.

### 3.4 Política de Ciclo de Vida (Time Governance)

O **Svalinn Core** é a autoridade final sobre o tempo de vida das identidades.

> **Regra de Ouro:** O Core **ignora** qualquer campo `NotAfter` ou `Validity` solicitado no CSR pelo cliente.

A política aplicada é:

1. **Emissão (New):** `NotBefore = Now() - 5min` (Clock Skew) até `NotAfter = Now() + Config.DeviceTTL`.
2. **Renovação (Rotate):** Ocorre somente se `Certificate.Age > Config.RotationThreshold` (ex: 70% do TTL).
3. **Expiração Dinâmica:** A validade do certificado (TTL) é parametrizável via ambiente (`SVALINN_DEVICE_TTL_HOURS`), permitindo redução da janela de ataque. Se não renovar até o fim do TTL, perde acesso.

### 3.5 Gestão de Perfis (Profiles)

Para atender a requisitos de segurança distintos (`US-SVA-10`), o Svalinn aplica perfis de certificado baseados no tipo de cliente.

| Perfil              | Uso                       | TTL (Típico) | KeyUsage                          | ExtendedKeyUsage            |
| :------------------ | :------------------------ | :----------- | :-------------------------------- | :-------------------------- |
| **POS_TERMINAL**    | Dispositivos de Pagamento | 7 Dias       | DigitalSignature                  | ClientAuth                  |
| **BACKEND_SERVICE** | Microserviços (Sidecars)  | 24 Horas     | DigitalSignature, KeyEncipherment | ServerAuth, ClientAuth      |
| **ADMIN_USER**      | Operadores (Smartcard)    | 12 Horas     | DigitalSignature                  | ClientAuth, EmailProtection |

> **Seleção:** O perfil é inferido automaticamente com base nas claims do OIDC (para humanos) ou Metadados do Provisionamento (para Devices). O cliente _não pode_ forçar um perfil via API.

### 3.6 Fluxo de Aprovação Manual (RA Dashboard)

Casos de exceção ou parceiros sem automação (`US-SVA-12`) podem requerer aprovação humana.

1.  **Solicitação:** Cliente envia `SignIdentity` com flag `manual_request=true` (ou falha na automação cai em fallback).
2.  **Estado:** Pedido entra em estado `PENDING_APPROVAL`.
3.  **Notificação:** Operadores recebem alerta no Slack/Email.
4.  **Decisão:**
    - **Dashboard:** Operador visualiza CNPJ/Razão Social e Fingerprint.
    - **Ação:** Chama `ApproveRequest(RequestID)` ou `RejectRequest(RequestID, Reason)`.
5.  **Emissão:** Se aprovado, o certificado é assinado e disponibilizado para download (Long Polling ou Callback).

## 4. Contratos e Interfaces (gRPC)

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

  // RA / Aprovação Manual
  rpc ApproveRequest (ApprovalRequest) returns (ApprovalResponse);
  rpc RejectRequest (RejectRequest) returns (RejectResponse);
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

## 5. Observabilidade

| Métrica                             | Tipo      | Descrição                                                    |
| :---------------------------------- | :-------- | :----------------------------------------------------------- |
| `svalinn_certificates_issued_total` | Counter   | Total de certificados emitidos. Labels: `type` (new/rotate). |
| `svalinn_signing_latency_seconds`   | Histogram | Latência da assinatura no Vault.                             |
| `svalinn_auth_failures_total`       | Counter   | Falhas de validação de token ou mTLS.                        |

---

## 6. Dependências

| Componente            | Criticidade                          | Ação em Falha                                                                     |
| :-------------------- | :----------------------------------- | :-------------------------------------------------------------------------------- |
| **HashiCorp Vault**   | BLOQUEANTE                           | Serviço retorna `UNAVAILABLE`. Nenhuma emissão possível.                          |
| **Yggdrasil Sidecar** | NECESSÁRIO (Auditoria)               | Se falhar, serviço entra em modo "Fail-Close" ou "Buffer" (dependendo da config). |
| **Keycloak**          | ESTRITAMENTE NECESSÁRIO (Onboarding) | Falha apenas em novos cadastros. Rotação (que usa mTLS) continua funcionando.     |
| **YugabyteDB**        | NECESSÁRIO (via Sidecar)             | Persistência final dos logs.                                                      |
