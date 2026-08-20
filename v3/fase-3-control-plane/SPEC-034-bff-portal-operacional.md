---
id: SPEC-034
title: "BFF (bifrost-api) e Portal Operacional"
phase: 3
services: [tools]
depends_on: [SPEC-031, SPEC-033]
status: ready
sources:
  - v1/Bifrost/docs/components/bifrost-api.md
v2_refs:
  - v2/tools/ferramentas.md
  - v2/operations/dashboards.md
---

# SPEC-034 — BFF (bifrost-api) e Portal Operacional

## 1. Objetivo

Especificar o `bifrost-console-bff` (BFF REST/JSON que agrega Vanir, Sindri e Heimdall para o Portal e a CLI) e as telas mínimas do Portal Operacional (`bifrost-portal`): topologia da plataforma, saúde de Stamps/Cells e consulta de merchant. O BFF autentica operadores via Keycloak (OIDC) com RBAC por papel operacional e lê dados analíticos exclusivamente do Reporting DB — nunca acessa os bancos das Cells diretamente.

## 2. Valor de Negócio

- **Problema:** hoje a operação da plataforma exigiria `kubectl`, SQL manual e chamadas diretas às APIs de cada serviço. O [documento de ferramentas v2](../../v2/tools/ferramentas.md) lista `bifrost-console-bff` e `bifrost-portal`, mas sem contrato nem telas. O BFF v1 existia em GraphQL/gRPC — stack removida no v2.
- **Beneficiários:** SREs (visão de topologia e saúde), suporte N1/N2 (consulta de merchant sem acesso a banco), segurança (operações sensíveis auditadas e segregadas por papel), gestão (visão agregada de capacidade).
- **Métrica de sucesso:** 100% das consultas operacionais rotineiras atendidas pelo Portal sem acesso direto a banco/cluster; tempo de diagnóstico "merchant não transaciona" < 5 min usando apenas o Portal.

## 3. Escopo

- **BFF `bifrost-console-bff`** (Java 21/Quarkus, stateless, Stamp-MGMT): agregação scatter-gather sobre as APIs REST de [Vanir](../../v2/services/vanir.md), [Sindri](../../v2/services/sindri.md) e [Heimdall](../../v2/services/heimdall.md); leitura analítica via Reporting DB (PostgreSQL Global).
- **Autenticação/Autorização:** OIDC (Keycloak, realm `bifrost-ops`, MFA) + matriz de roles herdada do v1 (`bifrost:viewer` → `bifrost:superadmin`).
- **Endpoints REST/JSON** para: status da plataforma, topologia (Stamps → Cells), saúde agregada, consulta/gestão de merchants, jobs de provisionamento.
- **Portal `bifrost-portal`** (React/Next.js) com 3 telas mínimas: Topologia, Saúde de Stamps/Cells, Consulta de Merchant.
- Tratamento de falha parcial (serviço downstream fora → resposta `DEGRADED` com detalhe por componente) e banner de dados desatualizados quando o Reporting DB está com lag (cenário de chaos 11.3 do [SAD](../../v2/flows/fluxos-cross-service.md)).
- Suporte à `bifrost-cli` reutilizando os mesmos endpoints REST (sem gRPC).

## 4. Fora de Escopo

- Ações de mutação de infraestrutura destrutivas pelo Portal (drain/destroy de Stamp) — expostas somente via CLI + two-person rule ([SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md)); o Portal apenas exibe os jobs.
- Operações de PKI (revogação de certificados) no Portal — spec futura de console de segurança; o papel `bifrost:secops` já é reservado nesta matriz.
- Dashboards de métricas em tempo real (Grafana permanece a ferramenta — ver [`dashboards.md`](../../v2/operations/dashboards.md)); o Portal linka para eles, não os reimplementa.
- Onboarding self-service de merchants pelo Portal (usa a API da [SPEC-031](SPEC-031-vanir-onboarding-merchants.md); a tela de cadastro completo é evolução futura).
- Especificação do pipeline que popula o Reporting DB (consumo de `bifrost.payments.transactions`, `bifrost.masterdata.changes`, `bifrost.infra.stamps`, `bifrost.infra.cells`) — spec de dados da fase 4; aqui assumimos o schema de leitura (§8).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-031 | APIs de merchant/onboarding do Vanir a agregar. |
| Spec | SPEC-033 | APIs de Stamps/capacidade do Sindri e eventos de Cells. |
| Serviço/Infra v2 | Keycloak | OIDC para operadores (realm `bifrost-ops`, MFA). |
| Serviço/Infra v2 | Reporting DB (PostgreSQL Global) | Leituras analíticas e histórico de transações agregadas. |
| Serviço/Infra v2 | [Heimdall](../../v2/services/heimdall.md) | Visão de mapas de topologia publicados. |

## 6. Arquitetura e Design

Adaptação do `bifrost-api` v1: **GraphQL → REST/JSON** (padrão único do v2, OpenAPI 3.0) e **gRPC → REST** também para a CLI. Mantidos do v1: padrão BFF stateless, scatter-gather com tolerância a falha parcial, cache de requisição (Caffeine) contra N+1, RBAC por realm roles.

```mermaid
graph TB
    subgraph Edge ["Operadores"]
        Portal["bifrost-portal (React/Next.js)"]
        CLI["bifrost-cli"]
    end
    subgraph MGMT ["Stamp-MGMT"]
        KC["Keycloak (OIDC + MFA)"]
        BFF["bifrost-console-bff<br/>(Quarkus, stateless)"]
        VAN["Vanir API"]
        SIN["Sindri API"]
        HEI["Heimdall API"]
        REP[("Reporting DB<br/>(PostgreSQL Global — réplica de leitura)")]
    end
    Portal -->|"OIDC code flow + PKCE"| KC
    CLI -->|"device flow / client credentials"| KC
    Portal --> BFF
    CLI --> BFF
    BFF -->|"REST mTLS"| VAN
    BFF -->|"REST mTLS"| SIN
    BFF -->|"REST mTLS"| HEI
    BFF -->|"SQL read-only"| REP
```

**Regra de ouro de acesso a dados:** o BFF **nunca** conecta nos PostgreSQL das Cells. Dados transacionais/agregados chegam ao Reporting DB via eventos Kafka (pipeline fora desta spec); consultas de estado vivo vão às APIs de controle (Vanir/Sindri/Heimdall). Isso preserva o isolamento celular e evita que a operação vire vetor de acesso cross-tenant.

### Agregação com falha parcial (herdada do v1)

```mermaid
sequenceDiagram
    autonumber
    participant P as Portal
    participant BFF as bifrost-console-bff
    participant SIN as Sindri
    participant VAN as Vanir
    participant HEI as Heimdall

    P->>BFF: GET /api/v1/platform/status (Bearer OIDC)
    par Scatter (paralelo, timeout 2s por serviço)
        BFF->>SIN: GET /api/v1/stamps
        BFF->>VAN: GET /api/v1/topology/stamps
        BFF->>HEI: GET /api/v1/topology/health
    end
    SIN-->>BFF: stamps + capacidade
    VAN-->>BFF: catálogo + merchants ativos
    HEI--xBFF: timeout
    BFF->>BFF: Gather: status=DEGRADED (heimdall: UNREACHABLE)
    BFF-->>P: 200 {status: DEGRADED, components: [...]}
```

### Telas mínimas do Portal

| Tela | Conteúdo | Fonte |
| :-- | :-- | :-- |
| **Topologia** | Mapa Stamps → Cells (região, provider, phase, tenants por Cell), estado dos mapas publicados pelo Heimdall (versão, assinatura, idade). | Sindri + Vanir + Heimdall |
| **Saúde de Stamps/Cells** | Semáforo por Stamp (green/yellow/red), Cells por phase, capacidade (% e tendência), jobs de provisionamento em andamento, banner "dados desatualizados" se lag do Reporting/Kafka > 30s. Links profundos para os dashboards Grafana obrigatórios. | Sindri + Reporting DB |
| **Consulta de Merchant** | Busca por documento/ID; status + máquina de estados, Home/Spare Stamp, devices e status de certificado (via evento, não via Svalinn direto), últimos eventos de domínio, volume transacional agregado (Reporting DB). | Vanir + Reporting DB |

## 7. Contratos

### 7.1 REST (BFF, OpenAPI 3.0)

Prefixo `/api/v1`; Bearer OIDC obrigatório; erros em Problem Details (RFC 7807) com `code`, `service`, `trace_id`. Códigos comuns: `401` token ausente/expirado · `403` role insuficiente · `429` rate limit (100 req/min/operador).

**Matriz de roles** (herdada do v1, hierárquica: cada papel inclui os anteriores): `bifrost:viewer` ⊂ `bifrost:operator` ⊂ `bifrost:admin` ⊂ `bifrost:superadmin` (infra via CLI); `bifrost:secops` reservado para PKI (spec futura).

| Endpoint | Método | Role mínima | Descrição |
| :-- | :-- | :-- | :-- |
| `/platform/status` | GET | `bifrost:viewer` | Saúde agregada, stamps ativos, TPS global, componentes. |
| `/topology/stamps` | GET | `bifrost:viewer` | Stamps + phase + capacidade + contagem de Cells. |
| `/topology/stamps/{id}/cells` | GET | `bifrost:viewer` | Cells do Stamp (phase, tenant, versão, endpoints). |
| `/topology/maps/{merchant_id}` | GET | `bifrost:operator` | Mapa publicado pelo Heimdall (versão, kid, expiração) para diagnóstico. |
| `/merchants?document=…` | GET | `bifrost:operator` | Busca de merchant (dados mascarados conforme papel). |
| `/merchants/{id}` | GET | `bifrost:operator` | Ficha completa: status, placement, devices, últimos eventos. |
| `/merchants/{id}/summary/transactions` | GET | `bifrost:operator` | Agregados do Reporting DB (volume, aprovação, últimos N dias). |
| `/merchants` | POST | `bifrost:admin` | Proxy para onboarding do Vanir ([SPEC-031](SPEC-031-vanir-onboarding-merchants.md)) — repassa `202 {command_id}`. |
| `/merchants/{id}/suspend` | POST | `bifrost:admin` | Proxy para suspensão no Vanir (dispara Bulk Revocation via `MerchantSuspended`). |
| `/infra/jobs` | GET | `bifrost:operator` | Jobs de provisionamento do Sindri (somente leitura no Portal). |

#### GET `/api/v1/platform/status` — exemplo com falha parcial

```json
// Response 200 (Heimdall fora do ar)
{
  "status": "DEGRADED",
  "as_of": "2026-08-20T15:00:02Z",
  "summary": { "active_stamps": 3, "total_cells": 55, "global_tps": 4200, "active_merchants": 50210 },
  "components": [
    { "service": "sindri",   "status": "HEALTHY",     "latency_ms": 45 },
    { "service": "vanir",    "status": "HEALTHY",     "latency_ms": 62 },
    { "service": "heimdall", "status": "UNREACHABLE", "latency_ms": null, "error": "timeout after 2000ms" }
  ],
  "reporting": { "staleness_seconds": 4, "stale": false }
}
```

#### GET `/api/v1/topology/stamps` e `/topology/stamps/{id}/cells`

```json
// Response 200 (/topology/stamps)
{ "items": [ { "stamp_id": "stamp-br-south-1", "region": "br-south-1", "provider": "aws", "phase": "Ready", "capacity_pct": 42, "cells_count": 17 } ] }
```

```json
// Response 200 (/topology/stamps/stamp-br-south-1/cells)
{ "stamp_id": "stamp-br-south-1", "items": [ { "cell_id": "cell-m123-01", "phase": "Running", "tenant": "merchant-123", "tier": "gold", "version": "3.0.0", "endpoints": { "http": "cell-m123-01.stamp-br-south-1.bifrost.internal" } } ] }
```

#### GET `/api/v1/topology/maps/{merchant_id}`

Códigos: `200` · `404 MAP_NOT_FOUND`.

```json
// Response 200
{ "merchant_id": "8c9d0e1f-...", "map_version": 128, "home_cell": "cell-m123-01", "spare_cells": ["cell-spare-04"], "ttl_seconds": 300, "integrity": { "alg": "ES256", "kid": "svalinn-sign-2026a", "issued_at": "2026-08-20T14:58:00Z", "expires_at": "2026-08-20T15:58:00Z" } }
```

#### GET `/api/v1/merchants?document=12345678000199`

Mascaramento por papel: `bifrost:operator` vê documento parcialmente mascarado; apenas `bifrost:admin`+ vê completo. Códigos: `200` (lista, possivelmente vazia) · `422` documento malformado.

```json
// Response 200 (operator)
{ "items": [ { "id": "8c9d0e1f-...", "document_masked": "12.***.***/0001-99", "trade_name": "Padaria do João", "status": "ACTIVE", "home_stamp": "stamp-br-south-1" } ] }
```

#### GET `/api/v1/merchants/{id}` — ficha completa

```json
// Response 200
{
  "id": "8c9d0e1f-...",
  "document_masked": "12.***.***/0001-99",
  "trade_name": "Padaria do João",
  "status": "ACTIVE",
  "mcc": "5462",
  "placement": { "home_stamp": "stamp-br-south-1", "spare_stamps": ["stamp-br-southeast-1"], "effective_home": "stamp-br-south-1" },
  "devices": [ { "id": "d1e2f3a4-...", "type": "SMARTPOS", "status": "ACTIVE", "cert_status": "ISSUED", "cert_expires_at": "2026-11-18T10:30:00Z" } ],
  "recent_events": [ { "event_type": "HomeAssigned", "occurred_at": "2026-08-20T12:04:31Z" }, { "event_type": "MerchantCreated", "occurred_at": "2026-08-20T12:04:30Z" } ]
}
```

#### GET `/api/v1/merchants/{id}/summary/transactions?days=7`

```json
// Response 200
{ "merchant_id": "8c9d0e1f-...", "window_days": 7, "tx_count": 1520, "approved_pct": 96.4, "total_amount": 18234500, "last_tx_at": "2026-08-20T14:49:11Z", "updated_at": "2026-08-20T14:59:58Z", "stale": false }
```

#### POST `/api/v1/merchants/{id}/suspend`

Códigos: `202` aceito (repassa ao Vanir) · `404` · `409 INVALID_STATE` (não está ACTIVE) · `403`.

```json
// Request
{ "reason": "FRAUD_INVESTIGATION" }
// Response 202
{ "merchant_id": "8c9d0e1f-...", "requested_status": "SUSPENDED", "audit_id": 88213, "trace_id": "00-ffee1122ddcc-bb33-01" }
```

```json
// Response 403 (Problem Details)
{ "type": "https://bifrost.io/problems/forbidden", "title": "Papel insuficiente", "status": 403, "code": "ROLE_REQUIRED", "detail": "Operação exige bifrost:admin.", "service": "bff", "trace_id": "00-ffee1122ddcc-bb33-01" }
```

#### GET `/api/v1/infra/jobs?state=RUNNING`

```json
// Response 200
{ "items": [ { "job_id": "9e8d7c6b-...", "kind": "STAMP_CREATE", "state": "RUNNING", "stamp_id": "stamp-br-northeast-1", "created_at": "2026-08-20T13:00:00Z" } ] }
```

### 7.2 Eventos Kafka

O BFF **não publica** eventos; consome dados derivados apenas via Reporting DB (populado pelo pipeline que assina `bifrost.payments.transactions`, `bifrost.masterdata.changes`, `bifrost.infra.stamps`, `bifrost.infra.cells` — fora desta spec). N/A como produtor.

### 7.3 ISO 8583

N/A.

## 8. Modelo de Dados

O BFF é **stateless** (decisão herdada do v1 — ADR-BFF-004): nenhuma persistência própria. Consome do Reporting DB (schema `reporting`, acesso via role PostgreSQL read-only dedicada `bff_reader`) o seguinte **contrato de leitura** (tabelas materializadas pelo pipeline de reporting, fora desta spec):

```sql
CREATE TABLE reporting.merchant_summary (
    merchant_id       UUID PRIMARY KEY,
    status            VARCHAR(12) NOT NULL,
    home_stamp        VARCHAR(36),
    tx_count_7d       BIGINT NOT NULL DEFAULT 0,
    approval_rate_7d  NUMERIC(5,2),
    total_amount_7d   BIGINT NOT NULL DEFAULT 0,   -- centavos
    last_tx_at        TIMESTAMPTZ,
    updated_at        TIMESTAMPTZ NOT NULL
);

CREATE TABLE reporting.cell_health (
    cell_id           VARCHAR(64) PRIMARY KEY,
    stamp_id          VARCHAR(36) NOT NULL,
    phase             VARCHAR(16) NOT NULL,
    tps_1m            NUMERIC(10,2),
    error_rate_5m     NUMERIC(5,2),
    updated_at        TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_cell_health_stamp ON reporting.cell_health (stamp_id);

CREATE TABLE reporting.event_feed (
    event_id          UUID PRIMARY KEY,
    event_type        VARCHAR(60) NOT NULL,
    aggregate_id      VARCHAR(64) NOT NULL,        -- merchant_id | stamp_id | cell_id
    payload_redacted  JSONB NOT NULL,              -- sem dados pessoais
    occurred_at       TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_event_feed_aggregate ON reporting.event_feed (aggregate_id, occurred_at DESC);
```

Campo `updated_at` alimenta o banner de staleness (`MAX(NOW() - updated_at) > 30s` ⇒ "dados desatualizados"). Cache de leitura no BFF: Caffeine, TTL 15s por chave de consulta, apenas para respostas agregadas (nunca para decisões de autorização).

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Latência `GET /platform/status` (P95) | < 800ms (inclui scatter em 3 serviços) |
| Latência consultas de merchant (P95) | < 300ms |
| Disponibilidade do BFF | 99.9% / 30 dias |
| Timeout por serviço downstream | 2s (falha parcial nunca derruba a resposta) |
| Staleness máxima exibida sem banner | 30s |
| First Contentful Paint do Portal (P75) | < 2s (rede corporativa) |
| Vazão sustentada do BFF | ≥ 100 req/s com 50 operadores simultâneos |

## 10. Segurança

- **OIDC obrigatório** (Keycloak realm `bifrost-ops`, MFA, sessões de 8h) — Keycloak é usado **apenas** para humanos, coerente com a decisão GAP-14 do [gap analysis](../../v2/svalinn-gap-analysis.md); serviços downstream são acessados com mTLS de workload ([SPEC-030](SPEC-030-svalinn-pki-componentes.md)).
- **RBAC no BFF e no downstream:** o BFF valida a role e propaga o contexto do operador (claims assinadas) — o Vanir revalida (defense in depth); nenhuma operação é autorizada só pela camada de UI.
- **Auditoria:** toda mutação via BFF registra `actor` (sub/email), ação, alvo e `trace_id` no `vanir_audit_log`/jobs do Sindri.
- **LGPD:** máscara de documentos e dados de sócios conforme papel (`bifrost:viewer` nunca vê documento completo); `event_feed` só expõe payloads redigidos; exportações desabilitadas por padrão.
- **Hardening web:** CSP restritiva no Portal, cookies `HttpOnly/SameSite`, CSRF token nas mutações, rate limit por operador (100 req/min). Ameaças conforme SPEC-004.

## 11. Observabilidade

- **Métricas:** `bff_request_duration_seconds{route,status}`, `bff_downstream_duration_seconds{service}`, `bff_downstream_failures_total{service}`, `bff_degraded_responses_total`, `bff_reporting_staleness_seconds`, `bff_authz_denials_total{role,route}`, `bff_cache_hit_ratio`.
- **Alertas:** taxa de respostas `DEGRADED` > 10% por 10 min (P2); staleness do Reporting > 60s (P2 — casa com o cenário de chaos "Kafka consumer lag > 30s": alerta < 1 min e banner no Portal); falha de autenticação em rajada (possível credencial vazada, P2).
- **Traces:** OpenTelemetry com propagação de `traceparent` do Portal ao downstream; o `trace_id` aparece nos Problem Details para suporte.
- **Logs:** JSON com `actor`, `route`, `status`, sem dados pessoais em claro.

## 12. Critérios de Aceite

```gherkin
Cenário: Visão de topologia agregada
  Dado um operador autenticado com a role bifrost:viewer
  Quando ele acessa a tela de Topologia
  Então vê todos os Stamps com região, provider, phase e capacidade
  E consegue expandir um Stamp e ver suas Cells com phase e tenant

Cenário: Falha parcial não derruba o Portal
  Dado que o Heimdall está indisponível
  Quando o operador consulta GET /api/v1/platform/status
  Então a resposta é 200 com status DEGRADED
  E o componente heimdall aparece como UNREACHABLE com o erro de timeout
  E os dados de Sindri e Vanir são exibidos normalmente

Cenário: Consulta de merchant para suporte
  Dado um operador com a role bifrost:operator
  Quando busca o merchant pelo CNPJ
  Então vê status, Home Stamp, devices e o resumo transacional do Reporting DB
  E o documento é exibido mascarado conforme sua role

Cenário: RBAC bloqueia mutação sem papel adequado
  Dado um operador com a role bifrost:viewer
  Quando tenta POST /api/v1/merchants/{id}/suspend
  Então a resposta é 403 com Problem Details (code ROLE_REQUIRED)
  E o contador bff_authz_denials_total é incrementado
  E nenhuma chamada é feita ao Vanir

Cenário: Banner de dados desatualizados
  Dado que o Reporting DB está com updated_at defasado em mais de 30 segundos
  Quando o operador abre a tela de Saúde de Stamps/Cells
  Então o Portal exibe o banner "dados desatualizados"
  E a métrica bff_reporting_staleness_seconds reflete o atraso

Cenário: BFF não acessa bancos das Cells
  Dado a configuração de rede e credenciais do BFF
  Quando as NetworkPolicies e roles de banco são auditadas
  Então o BFF possui acesso somente ao Reporting DB (role bff_reader, read-only)
  E nenhuma rota de rede existe do BFF para PostgreSQL de Cells

Cenário: Keycloak indisponível degrada com segurança
  Dado que o Keycloak está fora do ar
  Quando um operador sem sessão válida tenta acessar o Portal
  Então o BFF responde 401 (sem stack trace ou detalhes internos)
  E sessões já emitidas continuam válidas até o exp do token (máx. 8h)

Cenário: Cache não serve dados de autorização
  Dado uma resposta agregada cacheada há 10 segundos (TTL 15s)
  Quando o mesmo operador repete a consulta
  Então a resposta vem do cache Caffeine
  E a revalidação de role acontece em toda requisição, sem cache
```

## 13. Plano de Entrega

| Fatia | Tamanho | Conteúdo | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1 — Esqueleto do BFF** | M | OIDC/Keycloak (code flow + PKCE, device flow p/ CLI), RBAC, `GET /platform/status` com scatter-gather e falha parcial | Realm `bifrost-ops` provisionado; APIs SPEC-031/033 estáveis em staging (ou mocks Pact) | 200 DEGRADED com downstream mockado testado; 401/403 testados; OpenAPI publicada |
| **S2 — Topologia** | M | Endpoints de Stamps/Cells/mapas + tela de Topologia no Portal | S1 concluída | Tela renderiza 3 Stamps/55 Cells de staging; teste e2e (Playwright) verde |
| **S3 — Merchant** | M | Busca/ficha/resumo transacional (Reporting DB) + tela de Consulta de Merchant, máscara por papel | Schema `reporting` acordado e populado com fixtures | Máscara por role testada (viewer/operator/admin); P95 < 300ms com 100k merchants de fixture |
| **S4 — Saúde e jobs** | M | Tela de Saúde com semáforos, staleness banner, listagem de jobs do Sindri; suporte da CLI aos mesmos endpoints | S2 concluída | Banner ativado por fixture de lag > 30s; CLI autentica via device flow e lista stamps/jobs |
| **S5 — Mutações auditadas** | P | Proxies de onboarding/suspensão com auditoria e CSRF | S3 concluída; endpoints do Vanir de suspensão disponíveis | 202 proxy + audit trail verificado no `vanir_audit_log`; CSRF testado; rate limit ativo |

- **DoR global:** SPEC-031 e SPEC-033 com APIs estáveis em staging; realm `bifrost-ops` provisionado no Keycloak; schema `reporting` acordado.
- **DoD global:** cenários Gherkin automatizados (downstream mockado + testes e2e no Portal); revisão de segurança (RBAC, CSP, LGPD); OpenAPI do BFF publicada; telas validadas com SRE/suporte.

## 14. Referências

- **Fontes v1:** `v1/Bifrost/docs/components/bifrost-api.md` (BFF, matriz de roles, scatter-gather, tratamento de erro RFC 7807 — adaptado de GraphQL/gRPC para REST/JSON).
- **Documentos v2:** [`v2/tools/ferramentas.md`](../../v2/tools/ferramentas.md) · [`v2/operations/dashboards.md`](../../v2/operations/dashboards.md) · [`v2/services/vanir.md`](../../v2/services/vanir.md) · [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/services/heimdall.md`](../../v2/services/heimdall.md) · [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.3) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
