# Planejamento de Histórias de Usuário: Vanir

**Baseado em:** `docs/architecture/Vanir/Vanir.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Control Plane em Go + YugabyteDB):

### 1.1. Master Data Management (CRUD & Validation)

- **[FUNC-01]** API GraphQL para Criação/Edição de Merchants (Onboarding).
- **[FUNC-02]** API GraphQL para Gestão de Terminais e Chaves.
- **[FUNC-03]** Validação de Unicidade Global (CNPJ, Serial Number).
- **[FUNC-04]** Auditoria Imutável de todas as operações de escrita.

### 1.2. Placement Engine (Rules & Allocation)

- **[FUNC-05]** Motor de Regras para decisão de Home Stamp (Region/Size).
- **[FUNC-06]** Verificação de Capacidade de Stamp (Integração Sindri).
- **[FUNC-07]** API gRPC `DecidePlacement` para uso interno.
- **[FUNC-08]** Suporte a Re-homing (Mudança de Home Stamp).

### 1.3. Event-Driven Propagation (Replication)

- **[FUNC-09]** Publicação de Eventos de Catálogo no RabbitMQ (`merchant.created`, etc.).
- **[FUNC-10]** Versionamento de Catálogo (Epochs) para consistência.
- **[FUNC-11]** Integração com Heimdall para atualização de Topologia.

### 1.4. Legacy Integration (CDC)

- **[FUNC-12]** Ingestão de dados legados via `vanir-cdc-connector`.

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core Master Data & Onboarding

_Foco: Permitir o cadastro centralizado e autoritativo de clientes._

- **US-VAN-01:** Gestão de Ciclo de Vida de Merchant (CRUD)
- **US-VAN-02:** Auditoria de Mudanças Cadastrais
- **US-VAN-03:** API GraphQL de Backoffice

### Epic 2: Placement Engine & Topology

_Foco: Decidir onde os clientes devem operar fisicamente._

- **US-VAN-04:** Motor de Regras de Placement Dinâmico
- **US-VAN-05:** Integração de Capacidade com Sindri
- **US-VAN-06:** API de Topologia para Heimdall

### Epic 3: Propagation & Consistency

_Foco: Distribuir a "verdade" para os Stamps._

- **US-VAN-07:** Publicação de Eventos de Catálogo (RabbitMQ)
- **US-VAN-08:** Gestão de Epochs e Consistência Eventual

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - O sistema nasce capaz de cadastrar clientes e auditar.
2.  **Sprint 2:** Epic 2 (Placement) - O sistema aprende a alocar clientes em Stamps.
3.  **Sprint 3:** Epic 3 (Propagação) - O sistema conecta o cérebro (Vanir) ao corpo (Stamps).

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título                              | Epic        | Arquivo                                              |
| :------------ | :---------------------------------- | :---------- | :--------------------------------------------------- |
| **US-VAN-01** | Gestão de Ciclo de Vida de Merchant | Core        | `docs/stories/Vanir/US-VAN-01-merchant-lifecycle.md` |
| **US-VAN-02** | Auditoria de Mudanças Cadastrais    | Core        | `docs/stories/Vanir/US-VAN-02-audit-log.md`          |
| **US-VAN-03** | API GraphQL de Backoffice           | Core        | `docs/stories/Vanir/US-VAN-03-backoffice-api.md`     |
| **US-VAN-04** | Motor de Regras de Placement        | Placement   | `docs/stories/Vanir/US-VAN-04-placement-engine.md`   |
| **US-VAN-05** | Integração de Capacidade (Sindri)   | Placement   | `docs/stories/Vanir/US-VAN-05-capacity-check.md`     |
| **US-VAN-06** | API de Topologia (Heimdall)         | Placement   | `docs/stories/Vanir/US-VAN-06-topology-api.md`       |
| **US-VAN-07** | Publicação de Eventos de Catálogo   | Propagation | `docs/stories/Vanir/US-VAN-07-catalog-events.md`     |
| **US-VAN-08** | Gestão de Epochs                    | Propagation | `docs/stories/Vanir/US-VAN-08-catalog-epochs.md`     |
