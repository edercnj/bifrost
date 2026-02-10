---
id: svalinn-core
title: Svalinn Core (Trust Broker)
type: Component-Architecture
version: 3.0.0
compatibility: ["svalinn-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "Bouncy Castle"]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Final
---

# Svalinn Core (Trust Broker)

**Svalinn Core** é a Autoridade de Certificação (CA) interna e Motor de Políticas. Ele não gerencia usuários (isso é Keycloak), mas gerencia **Identidades de Máquina** (mTLS) e integridade de Regras de Negócio.

## 1. Arquitetura Interna

O Core opera em um ambiente altamente seguro (HSM ou Vault Transit).

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Svalinn_Core ["Svalinn Core"]
        PolicyEng[Policy Engine (OPA)]
        VaultAdapt[Vault Adapter]
        AuditLog[Audit Logger]

        Request[CSR Input] --> PolicyEng
        PolicyEng -- "Approved" --> VaultAdapt
        PolicyEng -- "Denied" --> AuditLog

        VaultAdapt -- "Sign" --> HSM[HashiCorp Vault / HSM]
        HSM -- "Certificate" --> AuditLog
    end
```

### 1.2 Regras de Negócio (Registration Authority)

Antes de assinar um CSR, o Svalinn verifica:

1.  **Merchant Status**: O merchant está `ACTIVE` no Vanir?
2.  **Device Limit**: O merchant já atingiu o limite de 5 terminais?
3.  **Risk Profile**: O perfil de risco permite auto-aprovação?

---

## 2. Lógica de Assinatura

### 2.1 Padrão RA (Registration Authority)

Svalinn age como uma RA que delega a assinatura real para o Vault.

1.  **Valida**: Checa Prova de Posse (PoP) da chave privada.
2.  **Autoriza**: Checa regras de negócio.
3.  **Assina**: Envia hash para Vault.
4.  **Emite**: Retorna X.509 cert.

---

## 3. Configuração

| Variável             | Tipo | Padrão  | Descrição               |
| :------------------- | :--- | :------ | :---------------------- |
| `CA_TTL_DAYS`        | Int  | `365`   | Validade do Certificado |
| `POLICY_BUNDLE_PATH` | Path | `/reqs` | Regras OPA/Rego         |

---

## 4. Observabilidade

| Nome da Métrica             | Tipo    | Descrição                    |
| :-------------------------- | :------ | :--------------------------- |
| `svalinn_certs_issued`      | Counter | Total de identidades criadas |
| `svalinn_policy_rejections` | Counter | Requests negados por regra   |
