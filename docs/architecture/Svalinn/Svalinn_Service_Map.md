# 🛡️ Svalinn — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Svalinn** é a autoridade de **Identidade e Segurança Zero Trust** da plataforma. Ele gerencia o ciclo de vida de certificados X.509 para dispositivos (Muninn) e serviços (Huginn, Yggdrasil Sidecars), além de integrar com o IdP (Keycloak) para autenticação humana.

Este mapa detalha os componentes de PKI, gestão de segredos e interfaces de identidade.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido          | Tipo                            | Stack           | Responsabilidade                                                                                                                 | Origem             | Observações                                                              |
| :----------------------------- | :------------------------------ | :-------------- | :------------------------------------------------------------------------------------------------------------------------------- | :----------------- | :----------------------------------------------------------------------- |
| `svalinn-api`                  | **Service** (Deployment)        | Go 1.21+ / gRPC | Interface principal para emissão (`SignIdentity`), rotação (`RotateIdentity`) e revogação. Valida Activation Codes com Keycloak. | `ADR-09`, `ADR-05` | Atua como fachada para o Vault. Expõe gRPC interno e HTTP (via Gateway). |
| `svalinn-crl-distributor`      | **Worker** (CronJob/Deployment) | Go 1.21+        | Gera periodicamente a CRL a partir do Vault/DB e publica em CDN/S3 para consumo pelos Sidecars.                                  | `ADR-08`           | Garante que a lista de revogação esteja sempre fresca nas bordas.        |
| `svalinn-cert-manager-webhook` | **Service** (K8s Webhook)       | Go              | Integração com `cert-manager` para emitir certificados de workload (Pods) automaticamente via Svalinn CA.                        | `Svalinn.md`       | Permite que Pods do K8s obtenham identidades mTLS nativamente.           |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador   | CRDs Gerenciados        | Escopo | Origem     | Descrição                                                                                                                 |
| :----------------- | :---------------------- | :----- | :--------- | :------------------------------------------------------------------------------------------------------------------------ |
| `cert-manager`     | `Certificate`, `Issuer` | Global | _Standard_ | Operador padrão da CNCF para gestão de certificados em K8s. Deve ser configurado para usar o Svalinn (Vault) como Issuer. |
| `external-secrets` | `ExternalSecret`        | Global | _Standard_ | Sincroniza segredos do Vault para Kubernetes Secrets (se necessário).                                                     |

---

## 4. Databases, Schemas e Storage

| Nome Lógico        | Tipo         | Engine              | Papel                                                         | Origem   | Observações                                                          |
| :----------------- | :----------- | :------------------ | :------------------------------------------------------------ | :------- | :------------------------------------------------------------------- |
| `svalinn-audit-db` | **Database** | YugabyteDB (Global) | Armazena logs de auditoria de todas as emissões e revogações. | `ADR-08` | Replicado globalmente para garantir imutabilidade e rastreabilidade. |
| `vault-backend`    | **Storage**  | Consul / Raft       | Backend de armazenamento criptografado do HashiCorp Vault.    | `ADR-02` | Dados críticos. Backup frequente e snapshots obrigatórios.           |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject       | Tipo      | Sistema  | Produtores    | Consumidores                        | Origem   |
| :--------------------- | :-------- | :------- | :------------ | :---------------------------------- | :------- |
| `svalinn.audit.events` | **Event** | RabbitMQ | `svalinn-api` | `svalinn-audit-db` (via sink), SIEM | `ADR-08` |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib         | Linguagem | Propósito                                                       | Origem   |
| :------------------ | :-------- | :-------------------------------------------------------------- | :------- |
| `svalinn-go-client` | Go        | Client gRPC para serviços internos consumirem a API do Svalinn. | `ADR-09` |
| `svalinn-proto`     | Protobuf  | Contratos `.proto` da API de Autoridade de Certificação.        | `ADR-09` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente        | Tipo        | Papel                | Origem                                                                                                 | Observações        |
| :---------------- | :---------- | :------------------- | :----------------------------------------------------------------------------------------------------- | :----------------- | ----------------------------------------------------------- |
| `hashicorp-vault` | **Service** | Vault Enterprise/OSS | **PKI Engine:** Motor criptográfico que assina os certificados. Protegido por Shamir's Secret Sharing. | `ADR-02`, `ADR-03` | Componente mais crítico de segurança.                       |
| `keycloak`        | **IdP**     | Keycloak             | **Identity Provider:** Gerencia usuários humanos (lojistas, operadores) e valida Activation Codes.     | `ADR-05`           | Fonte de verdade para identidades não-máquina.              |
| `bifrost-root-ca` | **Offline** | USB/Paper            | **Root of Trust:** Chave raiz mantida offline (air-gapped).                                            | `ADR-03`           | Usada apenas em cerimônias de assinatura de intermediárias. |

---

## 8. Diagramas Necessários

### Fluxo de Emissão (Onboarding/Rotate)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "Muninn SDK"
    participant Keycloak as "Keycloak"
    participant Svalinn as "svalinn-api"
    participant Vault as "Vault (PKI)"
    participant Audit as "svalinn-audit-db"
    participant CDN as "Heimdall/CDN (CRL)"

    SDK->>Svalinn: SignIdentity/Rotate (CSR + ActivationCode?)
    Svalinn->>Keycloak: ValidateActivationCode
    Keycloak-->>Svalinn: OK / Deny
    Svalinn->>Vault: Sign CSR (TTL 90d)
    Vault-->>Svalinn: Certificate
    Svalinn->>Audit: Log issue
    Svalinn-->>SDK: Cert + Chain
    Svalinn->>CDN: Publish CRL (via Heimdall)
```

### Arquitetura de PKI (Trust Chain)

```mermaid
flowchart LR
    Root["Root CA (Offline)"]
    Inter["Intermediate CA (Vault)"]
    Device["Leaf Cert (Device/Service)"]

    Root -- "Signs" --> Inter
    Inter -- "Signs" --> Device
```

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Detalhar integração com `cert-manager`:** Explicar como workloads K8s obtêm seus certificados (via `ClusterIssuer` apontando para Vault ou via Webhook próprio).
- [ ] **Especificar SLA de CRL:** Definir o tempo máximo de propagação de uma revogação (ex: 5 minutos).
