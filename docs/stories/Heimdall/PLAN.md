# Planejamento de Histórias de Usuário: Heimdall

**Baseado em:** `docs/architecture/Heimdall/Heimdall.md` e ADRs associadas.
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

Com base na documentação, as seguintes funcionalidades foram identificadas para o MVP (Discovery & Topology):

### 1.1. Core Publishing (The Publisher)

- **[FUNC-01]** Ingestão de Eventos de Infraestrutura (`CellUp`, `CellDown`) do Brokkr.
- **[FUNC-02]** Ingestão de Eventos de Placement (`HomeAssigned`) do Vanir.
- **[FUNC-03]** Geração e Assinatura de Mapas JSON (ECDSA P-256).
- **[FUNC-04]** Publicação Estática (Upload S3 + Purge CDN).

### 1.2. Distribution & Resilience

- **[FUNC-05]** Seed Server (HTTP Fallback) para bootstrapping.
- **[FUNC-06]** API de Gestão (Rebuild/Purge Manual).
- **[FUNC-07]** Gestão de Chaves Regionais (Rotação/Vault).

### 1.3. Client-Side Logic (SDK Support)

- **[FUNC-08]** Schema de Topologia (`v2`) com suporte a Sticky Routing.
- **[FUNC-09]** Chain of Trust para rotação de chaves sem update de binário.

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Core Topology Publishing

_Foco: O sistema deve gerar mapas válidos a partir de eventos._

- **US-HEIM-01:** Ingestão de Eventos de Célula e Placement
- **US-HEIM-02:** Geração e Assinatura de Mapa (JSON)
- **US-HEIM-03:** Publicação em CDN e S3

### Epic 2: Resilience & Fallback

_Foco: O sistema deve garantir que o mapa chegue ao cliente, mesmo na crise._

- **US-HEIM-04:** Seed Server (Fallback DNS)
- **US-HEIM-05:** API de Gestão de Emergência (Rebuild/Purge)

### Epic 3: Security & Governance

_Foco: O sistema deve proteger a integridade da rota._

- **US-HEIM-06:** Gestão de Chaves Regionais (Vault)
- **US-HEIM-07:** Rotação de Chaves com Chain of Trust

---

## 3. Roadmap Incremental

1.  **Sprint 1:** Epic 1 (Core) - O Heimdall ouve e fala (gera JSON).
2.  **Sprint 2:** Epic 2 (Resilience) - O Heimdall garante entrega (Seed/API).
3.  **Sprint 3:** Epic 3 (Security) - O Heimdall protege a rota (Chaves/Rotação).
4.  **Sprint 4:** Epic 4 (Operations) - O Heimdall opera e aprende (CDN/Analytics/Arquivamento/Rate Limiting).

---

## 4. Índice de Histórias (Arquivos)

| ID             | Título                        | Epic       | Arquivo                                               |
| :------------- | :---------------------------- | :--------- | :---------------------------------------------------- |
| **US-HEIM-01** | Ingestão de Eventos           | Core       | `docs/stories/Heimdall/US-HEIM-01-event-ingestion.md` |
| **US-HEIM-02** | Geração de Mapa               | Core       | `docs/stories/Heimdall/US-HEIM-02-map-generation.md`  |
| **US-HEIM-03** | Publicação CDN/Object Storage | Core       | `docs/stories/Heimdall/US-HEIM-03-publication.md`     |
| **US-HEIM-04** | Seed Server                   | Resilience | `docs/stories/Heimdall/US-HEIM-04-seed-server.md`     |
| **US-HEIM-05** | Management API                | Resilience | `docs/stories/Heimdall/US-HEIM-05-management-api.md`  |
| **US-HEIM-06** | Key Management                | Security   | `docs/stories/Heimdall/US-HEIM-06-key-management.md`  |
| **US-HEIM-07** | Key Rotation                  | Security   | `docs/stories/Heimdall/US-HEIM-07-key-rotation.md`    |
| **US-HEIM-08** | CDN Config                    | Operations | `docs/stories/Heimdall/US-HEIM-08-cdn-config.md`      |
| **US-HEIM-09** | Analytics                     | Operations | `docs/stories/Heimdall/US-HEIM-09-analytics.md`       |
| **US-HEIM-10** | Archival                      | Operations | `docs/stories/Heimdall/US-HEIM-10-archival.md`        |
| **US-HEIM-11** | Rate Limiting                 | Operations | `docs/stories/Heimdall/US-HEIM-11-rate-limiting.md`   |
