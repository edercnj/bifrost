# Planejamento de Histórias de Usuário: Svalinn

**Baseado em:** `docs/architecture/Svalinn/Svalinn.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Control Plane em Go + Vault):

### 1.1. Core PKI & Emissão (Sign/Rotate)

- **[FUNC-01]** API gRPC `SignIdentity` para emissão inicial (Onboarding).
- **[FUNC-02]** Validação de `ActivationCode` com Keycloak.
- **[FUNC-03]** Integração com HashiCorp Vault para assinatura de CSRs.
- **[FUNC-04]** API gRPC `RotateIdentity` para renovação automática (mTLS auth).

### 1.2. Governança & Revogação (Revoke/CRL)

- **[FUNC-05]** API gRPC `RevokeCertificate` para revogação administrativa.
- **[FUNC-06]** Worker `svalinn-crl-distributor` para geração de CRLs.
- **[FUNC-07]** Publicação de CRLs no Heimdall/CDN.

### 1.3. Auditoria & Compliance

- **[FUNC-08]** Registro de auditoria imutável em YugabyteDB (Audit Log).
- **[FUNC-09]** Replicação multi-regional de logs de auditoria.

### 1.4. Integração Kubernetes (Workload ID)

- **[FUNC-10]** Webhook para integração com `cert-manager` (K8s Pods).

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core PKI & Onboarding

_Foco: Permitir que dispositivos nasçam com identidade segura._

- **US-SVA-01:** Emissão de Identidade Inicial (Onboarding)
- **US-SVA-02:** Integração com Vault (Signing Engine)
- **US-SVA-03:** Validação de Código de Ativação (Keycloak)

### Epic 2: Lifecycle & Rotation

_Foco: Manter as identidades vivas e seguras._

- **US-SVA-04:** Renovação Automática de Certificado (Rotate)
- **US-SVA-05:** Auditoria de Ciclo de Vida (Log Imutável)

### Epic 3: Revocation & Governance

_Foco: Matar identidades comprometidas._

- **US-SVA-06:** Revogação Administrativa de Certificado
- **US-SVA-07:** Distribuição de CRL (Heimdall Integration)
- **US-SVA-08:** Integração com Cert-Manager (K8s Workloads)

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - O sistema consegue emitir certificados válidos.
2.  **Sprint 2:** Epic 2 (Lifecycle) - O sistema gerencia renovação e auditoria.
3.  **Sprint 3:** Epic 3 (Revocation) - O sistema implementa mecanismos de defesa e integração K8s.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título             | Epic         | Arquivo                                               |
| :------------ | :----------------- | :----------- | :---------------------------------------------------- |
| **US-SVA-01** | Emissão Inicial    | Core         | `docs/stories/Svalinn/US-SVA-01-initial-issuance.md`  |
| **US-SVA-02** | Integração Vault   | Core         | `docs/stories/Svalinn/US-SVA-02-vault-integration.md` |
| **US-SVA-03** | Código de Ativação | Core         | `docs/stories/Svalinn/US-SVA-03-activation-code.md`   |
| **US-SVA-04** | Rotação Automática | Lifecycle    | `docs/stories/Svalinn/US-SVA-04-auto-rotation.md`     |
| **US-SVA-05** | Audit Logging      | Governance   | `docs/stories/Svalinn/US-SVA-05-audit-logging.md`     |
| **US-SVA-06** | API de Revogação   | Security     | `docs/stories/Svalinn/US-SVA-06-revocation-api.md`    |
| **US-SVA-07** | Distribuição CRL   | Security     | `docs/stories/Svalinn/US-SVA-07-crl-distribution.md`  |
| **US-SVA-08** | K8s Integration    | Integration  | `docs/stories/Svalinn/US-SVA-08-k8s-integration.md`   |
| **US-SVA-09** | Cloud HSM          | Advanced Sec | `docs/stories/Svalinn/US-SVA-09-cloud-hsm.md`         |
| **US-SVA-10** | Cert Profiles      | Operations   | `docs/stories/Svalinn/US-SVA-10-cert-profiles.md`     |
| **US-SVA-11** | Root Rotation      | Advanced Sec | `docs/stories/Svalinn/US-SVA-11-root-rotation.md`     |
| **US-SVA-12** | RA Dashboard       | Operations   | `docs/stories/Svalinn/US-SVA-12-ra-dashboard.md`      |
