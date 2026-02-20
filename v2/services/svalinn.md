---
service: svalinn
version: v5.0
runtime: Java 21 / Quarkus 3.x
location: Stamp-MGMT
domain: Control Plane
---

# Svalinn — Segurança e PKI

## Objetivo

PKI e gestão de identidade criptográfica. Emite certificados para dispositivos e workloads, gerencia mTLS e expõe CRLs. É o "escudo" que garante a cadeia de confiança da plataforma.

## Responsabilidades

- Emissão de certificados X.509 para dispositivos ([Muninn](muninn.md)) via fluxo CSR + ActivationCode.
- Gerenciamento de mTLS via integração com HashiCorp Vault e SPIFFE/SPIRE.
- Publicação de Certificate Revocation Lists (CRL) via API REST.
- Assinatura de mapas de topologia do [Heimdall](heimdall.md) (ES256).
- Rotação de certificados e gestão de ciclo de vida.
- Integração com cert-manager para workload identity.

## Stack Tecnológico

| Componente       | Tecnologia                           | Detalhes                                               |
| :--------------- | :----------------------------------- | :----------------------------------------------------- |
| **Runtime**      | Java 21 / Quarkus 3.x                | Serviço REST stateless.                                |
| **Vault**        | HashiCorp Vault                      | Backend de PKI. Armazena CA raiz e intermediárias.     |
| **SPIFFE/SPIRE** | SPIFFE/SPIRE                         | Workload Identity para comunicação entre serviços.     |
| **cert-manager** | cert-manager (K8s)                   | Automação de emissão/rotação de certificados.          |
| **Banco**        | PostgreSQL Global (compartilhado)    | Audit log de operações de PKI.                         |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Zero Trust:** toda comunicação autenticada. Nenhum serviço confia em outro sem certificado válido.
- **Device Identity:** cada dispositivo tem identidade criptográfica única (certificado X.509).
- **Workload Identity:** SPIFFE/SPIRE para mTLS entre pods.

## Interfaces

### Expõe (REST/JSON)

| Endpoint                            | Método | Descrição                                |
| :---------------------------------- | :----- | :--------------------------------------- |
| `/api/v1/certificates/issue`        | POST   | Emissão de certificado via CSR           |
| `/api/v1/certificates/{id}/revoke`  | POST   | Revogação de certificado                 |
| `/api/v1/certificates/{id}/rotate`  | POST   | Rotação de certificado                   |
| `/api/v1/crl/{issuer}`             | GET    | Certificate Revocation List              |

### Consome (Requires)

| Origem | Interface      | Propósito                                |
| :----- | :------------- | :--------------------------------------- |
| [Vanir](vanir.md)  | REST API       | Valida Merchant na ativação de dispositivo |
| Vault  | Vault API      | Backend de PKI                           |

## Métricas e Alertas

| Métrica                      | Warning    | Critical  | Ação                 |
| :--------------------------- | :--------- | :-------- | :------------------- |
| `svalinn_cert_expiry_days`   | < 30 dias  | < 7 dias  | Forçar rotação       |

## Dependências

### Hard (Obrigatórias)

- HashiCorp Vault
- PostgreSQL Global

### Soft (Degradáveis)

- [Vanir](vanir.md) (validação de Merchant)
- SPIFFE/SPIRE (workload identity)

## Localização

**Stamp-MGMT** (Nível 2 — Control Plane Global).
