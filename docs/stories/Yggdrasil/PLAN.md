# Planejamento de Histórias de Usuário: Yggdrasil

**Baseado em:** `docs/architecture/Yggdrasil/Yggdrasil.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Data Plane em Go + YugabyteDB):

### 1.1. Sidecar Data Plane (Proxy & Resilience)

- **[FUNC-01]** Proxy gRPC para `PublishEvent` (Escrita).
- **[FUNC-02]** Proxy gRPC para `GetProjection` (Leitura).
- **[FUNC-03]** Connection Pooling Inteligente com YugabyteDB.
- **[FUNC-04]** Autenticação mTLS (SPIFFE) entre Huginn e Sidecar.
- **[FUNC-05]** Smart Routing (Tablet Awareness) para reduzir hops.
- **[FUNC-06]** Cache L1 (In-Memory) para "Read-Your-Own-Writes".

### 1.2. Stand-in Processing (SiP) - Offline Mode

- **[FUNC-07]** Detecção de Falha (Circuit Breaker) e ativação do modo Offline.
- **[FUNC-08]** Bufferização de escritas em disco (PVC) durante falha.
- **[FUNC-09]** Leitura degradada (Cache Only) durante falha.
- **[FUNC-10]** Drenagem automática (Draining) do buffer após recuperação.

### 1.3. Observabilidade

- **[FUNC-11]** Métricas Prometheus (Latência, Pool, SiP Buffer).
- **[FUNC-12]** Logs estruturados para auditoria de queries lentas.

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core Data Plane & Connectivity

_Foco: Estabelecer a comunicação básica segura e eficiente entre Aplicação e Banco._

- **US-YGG-01:** Proxy de Escrita de Eventos (PublishEvent)
- **US-YGG-02:** Connection Pooling e Multiplexação
- **US-YGG-03:** Segurança Zero-Trust (mTLS) Local

### Epic 2: Resilience & Offline Mode (SiP)

_Foco: Garantir disponibilidade (AP) mesmo com falha total do banco._

- **US-YGG-04:** Mecanismo de Circuit Breaker e Detecção de Falha
- **US-YGG-05:** Bufferização em Disco (SiP Write)
- **US-YGG-06:** Recuperação e Drenagem de Buffer (SiP Drain)

### Epic 3: Performance & Smart Routing

_Foco: Otimizar latência e consistência._

- **US-YGG-07:** Implementação de Smart Routing (Tablet Aware)
- **US-YGG-08:** Cache L1 para Consistência de Leitura

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - Entregar o Sidecar capaz de falar com o Yugabyte.
2.  **Sprint 2:** Epic 2 (SiP) - Implementar a rede de segurança para falhas.
3.  **Sprint 3:** Epic 3 (Perf) - Otimizar a latência com Smart Routing e Cache.
4.  **Sprint 4:** Epic 4 (Ops/DevExp) - Melhorar a experiência de operação e desenvolvimento.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título                | Epic        | Arquivo                                                   |
| :------------ | :-------------------- | :---------- | :-------------------------------------------------------- |
| **US-YGG-01** | Proxy de Escrita      | Core        | `docs/stories/Yggdrasil/US-YGG-01-proxy-escrita.md`       |
| **US-YGG-02** | Connection Pooling    | Performance | `docs/stories/Yggdrasil/US-YGG-02-connection-pool.md`     |
| **US-YGG-03** | Segurança mTLS        | Security    | `docs/stories/Yggdrasil/US-YGG-03-mtls-security.md`       |
| **US-YGG-04** | Circuit Breaker (SiP) | Resilience  | `docs/stories/Yggdrasil/US-YGG-04-circuit-breaker-sip.md` |
| **US-YGG-05** | Buffer em Disco       | Resilience  | `docs/stories/Yggdrasil/US-YGG-05-buffer-disco.md`        |
| **US-YGG-06** | Drenagem de Buffer    | Resilience  | `docs/stories/Yggdrasil/US-YGG-06-drenagem-buffer.md`     |
| **US-YGG-07** | Smart Routing         | Core        | `docs/stories/Yggdrasil/US-YGG-07-smart-routing.md`       |
| **US-YGG-08** | Cache L1              | Performance | `docs/stories/Yggdrasil/US-YGG-08-cache-l1.md`            |
| **US-YGG-09** | Auto Injection        | DevExp      | `docs/stories/Yggdrasil/US-YGG-09-auto-injection.md`      |
| **US-YGG-10** | Hot Reload            | Operations  | `docs/stories/Yggdrasil/US-YGG-10-hot-reload.md`          |
| **US-YGG-11** | Tracing Propagation   | Operations  | `docs/stories/Yggdrasil/US-YGG-11-tracing-propagation.md` |
| **US-YGG-12** | Local Admin           | Operations  | `docs/stories/Yggdrasil/US-YGG-12-local-admin.md`         |
