# Planejamento de Histórias de Usuário: Huginn

**Baseado em:** `docs/architecture/Huginn/Huginn.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Payment Orchestration):

### 1.1. Core Payment Flow (Orchestrator)

- **[FUNC-01]** Autorização de Pagamento Síncrona (Happy Path).
- **[FUNC-02]** Validação de Contexto Agregado (Merchant, Device, Taxas).
- **[FUNC-03]** Idempotência Estrita (Deduplicação de Requests).
- **[FUNC-04]** Integração com Conectores ISO8583 (gRPC).

### 1.2. Resilience & Reliability

- **[FUNC-05]** Gestão de Ghost Transactions (Late Reversal).
- **[FUNC-06]** Blind Reversal (Failover entre Células).
- **[FUNC-07]** Stand-in Processing (SiP) - Comportamento em modo degradado.

### 1.3. Observability & Compliance

- **[FUNC-08]** Emissão de Eventos de Domínio (Event Sourcing).

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core Payment Engine

_Foco: O sistema deve processar pagamentos com sucesso em condições normais._

- **US-HUG-01:** Validação de Contexto e Regras
- **US-HUG-02:** Autorização Síncrona (Orchestration)
- **US-HUG-03:** Idempotência e Deduplicação

### Epic 2: Connector Integration

_Foco: O sistema deve falar com o mundo externo (Adquirentes)._

- **US-HUG-04:** Interface gRPC com Conectores
- **US-HUG-05:** Tratamento de Ghost Transactions

### Epic 3: High Availability & Resilience

_Foco: O sistema deve sobreviver a falhas._

- **US-HUG-06:** Blind Reversal (Cross-Cell)
- **US-HUG-07:** Operação em Modo SiP (Offline)
- **US-HUG-08:** Event Sourcing e Auditoria

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - O Huginn aceita e valida requisições.
2.  **Sprint 2:** Epic 2 (Integration) - O Huginn fala com a Cielo/Rede e trata timeouts.
3.  **Sprint 3:** Epic 3 (Resilience) - O Huginn sobrevive a falhas de DB e Célula.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título                | Epic        | Arquivo                                                |
| :------------ | :-------------------- | :---------- | :----------------------------------------------------- |
| **US-HUG-01** | Validação de Contexto | Core        | `docs/stories/Huginn/US-HUG-01-context-validation.md`  |
| **US-HUG-02** | Autorização Síncrona  | Core        | `docs/stories/Huginn/US-HUG-02-authorization.md`       |
| **US-HUG-03** | Idempotência          | Core        | `docs/stories/Huginn/US-HUG-03-idempotency.md`         |
| **US-HUG-04** | Conector Interface    | Integration | `docs/stories/Huginn/US-HUG-04-connector-interface.md` |
| **US-HUG-05** | Ghost Transactions    | Integration | `docs/stories/Huginn/US-HUG-05-ghost-transactions.md`  |
| **US-HUG-06** | Blind Reversal        | Resilience  | `docs/stories/Huginn/US-HUG-06-blind-reversal.md`      |
| **US-HUG-07** | Modo SiP              | Resilience  | `docs/stories/Huginn/US-HUG-07-sip-mode.md`            |
| **US-HUG-08** | Event Sourcing        | Resilience  | `docs/stories/Huginn/US-HUG-08-event-sourcing.md`      |
| **US-HUG-09** | Connector Infra       | Operations  | `docs/stories/Huginn/US-HUG-09-connector-infra.md`     |
| **US-HUG-10** | Business Dashboards   | Operations  | `docs/stories/Huginn/US-HUG-10-business-dashboards.md` |
| **US-HUG-11** | Sidecar Config        | Operations  | `docs/stories/Huginn/US-HUG-11-sidecar-config.md`      |
| **US-HUG-12** | DLQ Management        | Operations  | `docs/stories/Huginn/US-HUG-12-dlq-management.md`      |
