# Planejamento de Histórias de Usuário: Brokkr

**Baseado em:** `docs/architecture/Brokkr/Brokkr.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Local Operator):

### 1.1. Core Orchestration (The Forge)

- **[FUNC-01]** Loop de Reconciliação de UBCs (Create/Update/Heal).
- **[FUNC-02]** Provisionamento Atômico de Recursos (Namespace, DB, Deploy).
- **[FUNC-03]** Integração com Heimdall (Registro de Topologia).

### 1.2. Auto-Scaling & Policies

- **[FUNC-04]** Monitoramento de Métricas (Prometheus Client).
- **[FUNC-05]** Lógica de Mitose (Scale Up) baseada em Thresholds.
- **[FUNC-06]** Safety Rails (Stamp Cap, Cooldown, Anti-Flapping).
- **[FUNC-07]** Fail-Static Mode (Resiliência à falta de métricas).

### 1.3. Governance & Operations

- **[FUNC-08]** CRD `UnifiedBusinessCell` (Definição de Estado).
- **[FUNC-09]** CRD `CellAutoscaler` (Definição de Política).
- **[FUNC-10]** Métricas Operacionais e Logs Estruturados.

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core Provisioning (The Forge)

_Foco: O operador deve ser capaz de criar e manter uma Célula (UBC) funcional._

- **US-BRO-01:** Reconciliação de CRD UBC
- **US-BRO-02:** Provisionamento de Infraestrutura (Namespace/DB)
- **US-BRO-03:** Registro de Topologia no Heimdall

### Epic 2: Intelligent Auto-Scaling

_Foco: O operador deve escalar a capacidade autonomamente com segurança._

- **US-BRO-04:** Ingestão de Métricas e Decisão de Mitose
- **US-BRO-05:** Aplicação de Safety Rails (Cap/Cooldown)
- **US-BRO-06:** Modo Fail-Static (Resiliência)

### Epic 3: Governance & Observability

_Foco: O operador deve ser auditável e configurável via GitOps._

- **US-BRO-07:** Gestão de Políticas via CRD CellAutoscaler
- **US-BRO-08:** Telemetria Operacional (Prometheus Exporter)

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - O Brokkr cria células a partir de CRDs.
2.  **Sprint 2:** Epic 2 (Scaling) - O Brokkr escala células baseado em carga.
3.  **Sprint 3:** Epic 3 (Ops) - O Brokkr é observável e seguro.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título                | Epic        | Arquivo                                                        |
| :------------ | :-------------------- | :---------- | :------------------------------------------------------------- |
| **US-BRO-01** | Reconciliação UBC     | Core        | `docs/stories/Brokkr/US-BRO-01-ubc-reconciliation.md`          |
| **US-BRO-02** | Provisionamento Infra | Core        | `docs/stories/Brokkr/US-BRO-02-infrastructure-provisioning.md` |
| **US-BRO-03** | Registro Heimdall     | Core        | `docs/stories/Brokkr/US-BRO-03-heimdall-registration.md`       |
| **US-BRO-04** | Decisão de Mitose     | Scaling     | `docs/stories/Brokkr/US-BRO-04-mitosis-decision.md`            |
| **US-BRO-05** | Safety Rails          | Scaling     | `docs/stories/Brokkr/US-BRO-05-safety-rails.md`                |
| **US-BRO-06** | Fail-Static           | Scaling     | `docs/stories/Brokkr/US-BRO-06-fail-static.md`                 |
| **US-BRO-07** | CRD Autoscaler        | Governance  | `docs/stories/Brokkr/US-BRO-07-autoscaler-policy.md`           |
| **US-BRO-08** | Telemetria            | Governance  | `docs/stories/Brokkr/US-BRO-08-telemetry.md`                   |
| **US-BRO-09** | RBAC Setup            | Security    | `docs/stories/Brokkr/US-BRO-09-rbac-setup.md`                  |
| **US-BRO-10** | Lifecycle Events      | Integration | `docs/stories/Brokkr/US-BRO-10-lifecycle-events.md`            |
| **US-BRO-11** | Validating Webhook    | Security    | `docs/stories/Brokkr/US-BRO-11-validating-webhook.md`          |
| **US-BRO-12** | Chaos Testing         | Reliability | `docs/stories/Brokkr/US-BRO-12-chaos-testing.md`               |
