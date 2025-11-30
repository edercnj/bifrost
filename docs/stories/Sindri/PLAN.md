# Planejamento de Histórias de Usuário: Sindri

**Baseado em:** `docs/architecture/Sindri/Sindri.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Control Plane em Go + Crossplane/CAPI):

### 1.1. Core Provisioning (The Forge)

- **[FUNC-01]** Loop de Controle Global (`sindri-controller`) para monitoramento de capacidade.
- **[FUNC-02]** Integração com Crossplane para criação de VPC/Rede.
- **[FUNC-03]** Integração com CAPI para criação de Clusters K8s.
- **[FUNC-04]** Pipeline de Bootstrap (Instalação de Base Apps: Brokkr, Ingress, etc.).

### 1.2. Governança & Políticas

- **[FUNC-05]** CRD `InfrastructurePolicy` para definição de regras regionais (Min/Max Stamps).
- **[FUNC-06]** Verificação de Budget/Limites antes do provisionamento.
- **[FUNC-07]** T-Shirt Sizing (Templates de Stamp S/M/L).

### 1.3. Lifecycle & Manutenção

- **[FUNC-08]** Rotação de Stamps (Blue/Green) para upgrades.
- **[FUNC-09]** Drenagem de Stamps (Integração com Brokkr).
- **[FUNC-10]** Destruição segura de recursos (Cleanup).

### 1.4. Alta Disponibilidade

- **[FUNC-11]** Leader Election via YugabyteDB Global (Lease Table).

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core Orchestration & Provisioning

_Foco: O sistema deve ser capaz de criar um Stamp do zero._

- **US-SIN-01:** Loop de Controle de Capacidade
- **US-SIN-02:** Provisionamento de Infraestrutura (Crossplane/CAPI)
- **US-SIN-03:** Bootstrap de Stamp (Base Apps)

### Epic 2: Governance & Policies

_Foco: O sistema deve respeitar regras de negócio e custos._

- **US-SIN-04:** Gestão de Políticas de Infraestrutura (CRD)
- **US-SIN-05:** Templates de Stamp (T-Shirt Sizing)

### Epic 3: Lifecycle & Resilience

_Foco: O sistema deve manter a frota saudável e atualizada._

- **US-SIN-06:** Rotação de Stamp Blue/Green
- **US-SIN-07:** Leader Election Global (HA)
- **US-SIN-08:** Drenagem e Decomissionamento

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - O Sindri nasce e consegue criar um cluster.
2.  **Sprint 2:** Epic 2 (Governance) - O Sindri aprende a respeitar limites e tamanhos.
3.  **Sprint 3:** Epic 3 (Lifecycle) - O Sindri aprende a atualizar e destruir clusters com segurança.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título                  | Epic       | Arquivo                                                 |
| :------------ | :---------------------- | :--------- | :------------------------------------------------------ |
| **US-SIN-01** | Loop de Controle        | Core       | `docs/stories/Sindri/US-SIN-01-control-loop.md`         |
| **US-SIN-02** | Provisionamento Infra   | Core       | `docs/stories/Sindri/US-SIN-02-provisioning.md`         |
| **US-SIN-03** | Bootstrapping K8s       | Core       | `docs/stories/Sindri/US-SIN-03-bootstrap.md`            |
| **US-SIN-04** | Políticas de Compliance | Governance | `docs/stories/Sindri/US-SIN-04-policies.md`             |
| **US-SIN-05** | T-Shirt Sizing          | Governance | `docs/stories/Sindri/US-SIN-05-sizing.md`               |
| **US-SIN-06** | Rotação de Credenciais  | Security   | `docs/stories/Sindri/US-SIN-06-rotation.md`             |
| **US-SIN-07** | Leader Election         | Resilience | `docs/stories/Sindri/US-SIN-07-leader-election.md`      |
| **US-SIN-08** | Decommissioning         | Resilience | `docs/stories/Sindri/US-SIN-08-decommission.md`         |
| **US-SIN-09** | Crossplane Providers    | Infra Mgmt | `docs/stories/Sindri/US-SIN-09-crossplane-providers.md` |
| **US-SIN-10** | Cost Estimation         | Governance | `docs/stories/Sindri/US-SIN-10-cost-estimation.md`      |
| **US-SIN-11** | Region Evacuation       | Resilience | `docs/stories/Sindri/US-SIN-11-region-evacuation.md`    |
| **US-SIN-12** | Audit Logging           | Governance | `docs/stories/Sindri/US-SIN-12-audit-logging.md`        |
