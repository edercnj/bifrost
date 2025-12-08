# Planejamento de Histórias de Usuário: Muninn

**Baseado em:** `docs/architecture/Muninn/Muninn.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Smart SDK - Android/iOS/POS):

### 1.1. Core Connectivity & Routing (CSLB)

- **[FUNC-01]** Download e validação de Mapa de Topologia (CDN).
- **[FUNC-02]** Lógica de Seleção de Rota (Home First + Failover).
- **[FUNC-03]** Bootstrapping Resiliente (Seed Nodes + Jitter).

### 1.2. Security & Identity (Zero Trust)

- **[FUNC-04]** Geração de Chaves e CSR (Secure Enclave).
- **[FUNC-05]** Onboarding Inicial (Activation Code).
- **[FUNC-06]** Auto-Rotação de Certificado (Self-Rotation).
- **[FUNC-07]** Handshake mTLS com Pinning.

### 1.3. Transaction Lifecycle

- **[FUNC-08]** Transporte de `panToken` (Opaque Blob).
- **[FUNC-09]** Garantia de Idempotência (`idempotency_key`).
- **[FUNC-10]** Store & Forward para Confirmações (Offline Parcial).

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Connectivity & Routing

_Foco: O SDK deve conseguir encontrar o backend e se conectar de forma resiliente._

- **US-MUN-01:** Discovery e Validação de Topologia
- **US-MUN-02:** Client-Side Load Balancing (CSLB)
- **US-MUN-03:** Bootstrapping de Emergência (Seed Nodes)

### Epic 2: Identity & Security

_Foco: O SDK deve provar quem é e garantir canal seguro._

- **US-MUN-04:** Onboarding de Dispositivo
- **US-MUN-05:** Renovação Automática de Identidade
- **US-MUN-06:** Estabelecimento de Conexão Segura (mTLS)

### Epic 3: Transaction Reliability

_Foco: O SDK deve garantir que a transação ocorra com integridade._

- **US-MUN-07:** Execução de Transação Idempotente
- **US-MUN-08:** Sincronização Offline (Store & Forward)

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Connectivity) - O SDK "acorda" e sabe para onde ir.
2.  **Sprint 2:** Epic 2 (Security) - O SDK consegue se autenticar e falar seguro.
3.  **Sprint 3:** Epic 3 (Reliability) - O SDK processa transações de forma robusta.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título               | Epic        | Arquivo                                               |
| :------------ | :------------------- | :---------- | :---------------------------------------------------- |
| **US-MUN-01** | Descoberta Topologia | Core        | `docs/stories/Muninn/US-MUN-01-topology-discovery.md` |
| **US-MUN-02** | Roteamento CSLB      | Core        | `docs/stories/Muninn/US-MUN-02-cslb-routing.md`       |
| **US-MUN-03** | Seed Bootstrap       | Resilience  | `docs/stories/Muninn/US-MUN-03-seed-bootstrap.md`     |
| **US-MUN-04** | Onboarding           | Core        | `docs/stories/Muninn/US-MUN-04-device-onboarding.md`  |
| **US-MUN-05** | Rotação Automática   | Security    | `docs/stories/Muninn/US-MUN-05-auto-rotation.md`      |
| **US-MUN-06** | Conexão mTLS         | Security    | `docs/stories/Muninn/US-MUN-06-mtls-connection.md`    |
| **US-MUN-07** | Idempotência         | Reliability | `docs/stories/Muninn/US-MUN-07-idempotency.md`        |
| **US-MUN-08** | Offline Sync         | Reliability | `docs/stories/Muninn/US-MUN-08-offline-sync.md`       |
| **US-MUN-09** | Android Keystore     | Platform    | `docs/stories/Muninn/US-MUN-09-android-keystore.md`   |
| **US-MUN-10** | iOS Keychain         | Platform    | `docs/stories/Muninn/US-MUN-10-ios-keychain.md`       |
| **US-MUN-11** | Reference App        | DevExp      | `docs/stories/Muninn/US-MUN-11-reference-app.md`      |
| **US-MUN-12** | Telemetry            | DevExp      | `docs/stories/Muninn/US-MUN-12-telemetry.md`          |
