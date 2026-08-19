---
id: SPEC-032
title: "Vanir — Cargas de Dados Mestre EMV/BIN/MCC"
phase: 3
services: [vanir, huginn, muninn]
depends_on: [SPEC-031]
status: proposed
sources:
  - v1/Vanir/infra/db/seeds/001_emv_tags_seed.sql
  - v1/Vanir/infra/db/seeds/002_mcc_codes_seed.sql
  - v1/Vanir/infra/db/seeds/003_card_brands_seed.sql
  - v1/Vanir/infra/db/seeds/004_card_bins_seed.sql
  - v1/Vanir/infra/db/seeds/005_emv_aids_seed.sql
  - v1/Vanir/infra/db/seeds/006_emv_capks_seed.sql
v2_refs:
  - v2/services/vanir.md
  - v2/services/muninn.md
  - v2/services/huginn.md
---

# SPEC-032 — Vanir — Cargas de Dados Mestre EMV/BIN/MCC

## 1. Objetivo

Migrar os seis seeds de dados mestre do Vanir v1 (EMV Tags, MCC, Bandeiras, BIN ranges, AIDs, CAPKs) para o schema v2 em PostgreSQL 16, especificar o pipeline de carga e versionamento (incluindo controle de expiração de CAPK), as APIs de distribuição consumidas pelo Muninn (inicialização de terminal) e pelo Huginn (cache Dragonfly L2), e o processo operacional de atualização contínua (novas BIN ranges, rotação de CAPK).

## 2. Valor de Negócio

- **Problema:** o [documento v2 do Vanir](../../v2/services/vanir.md) define as tabelas EMV/AID/CAPK/BIN como responsabilidade do serviço, mas não especifica de onde vêm os dados nem como são versionados e distribuídos. Sem carga inicial, nenhum terminal inicializa (sem AIDs/CAPKs não há leitura de chip) e o Huginn não deriva bandeira/produto (sem BINs).
- **Beneficiários:** Muninn (terminais funcionais desde o primeiro boot), Huginn (roteamento e validação de produto), operações (atualização de BIN/CAPK sem release), certificação EMV (dados rastreáveis por versão).
- **Métrica de sucesso:** terminal novo completa a carga de tabelas em < 10s; alteração de BIN range propagada ao cache L2 do Huginn em < 30s; zero CAPKs expiradas servidas a terminais.

## 3. Escopo

- Migrations (Flyway) criando o schema v2 das 6 tabelas: `emv_tags`, `mcc_codes`, `card_brands`, `card_bins`, `emv_aids`, `emv_capks`.
- Conversão dos seeds v1 (`v1/Vanir/infra/db/seeds/`) para o novo schema, com normalização de nomes de campos para o contrato do [v2](../../v2/services/vanir.md) (ex.: `key_index`→`capk_index`, TACs contact/contactless separados, limites contactless).
- Pipeline de carga e versionamento: toda escrita gera nova versão do catálogo (`table_versions` com hash por tabela) e evento `MasterDataChanged`.
- Controle de ciclo de vida de CAPK: `expiration_date`, job diário de expiração, bloqueio de distribuição de chaves expiradas.
- APIs de distribuição: `GET /api/v1/tables/{version|aids|capks|bins|mcc}` (init do Muninn); warm-up e invalidação do cache Dragonfly L2 consumido pelo Huginn.
- Processo operacional: inclusão de nova BIN range, rotação de CAPK (overlap por índice), atualização de MCC — via API autenticada + auditoria.

## 4. Fora de Escopo

- Onboarding de merchants — [SPEC-031](SPEC-031-vanir-onboarding-merchants.md) (o MCC do merchant referencia `mcc_codes` desta spec).
- Lógica EMV do terminal (Application Selection, SDA/DDA/CDA) — documentada no [Muninn v2](../../v2/services/muninn.md); aqui tratamos apenas os **dados**.
- Uso transacional da tabela de BINs pelo Huginn (derivação de brand no authorize) — specs da fase 4 (gateway); aqui entregamos a carga e a distribuição.
- Ingestão automática de arquivos das bandeiras (Visa/Mastercard bulletins) — processo futuro; nesta fase a atualização é via API operacional.
- CAPKs de produção: **chaves reais nunca são versionadas em Git** (regra herdada do seed v1); somente chaves de teste nos seeds.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-031 | Serviço Vanir operacional (API, PG Global, eventos Kafka, auditoria). |
| Serviço/Infra v2 | PostgreSQL Global | Persistência das tabelas de dados mestre. |
| Serviço/Infra v2 | Kafka Global | Evento `MasterDataChanged` (invalidação de caches). |
| Serviço/Infra v2 | Dragonfly (por Stamp) | Cache L2 consumido pelo [Huginn](../../v2/services/huginn.md). |

## 6. Arquitetura e Design

O Vanir permanece **source of truth**; consumidores recebem dados derivados:

```mermaid
graph LR
    OP["Operador / Pipeline<br/>(API autenticada)"] -->|"POST/PUT /tables/*"| VAN["Vanir (Stamp-MGMT)"]
    SEED["Seeds v3 (migrations)"] --> PG[("PostgreSQL Global<br/>emv_tags · mcc · brands<br/>bins · aids · capks<br/>table_versions")]
    VAN --> PG
    VAN -->|"MasterDataChanged"| K["Kafka Global"]
    K --> HUG["Huginn (Cell)"]
    HUG -->|"reload + SET"| DF[("Dragonfly L2<br/>bins:{version}")]
    MUN["Muninn (terminal)"] -->|"GET /tables/version<br/>GET /tables/aids|capks|bins"| VAN
```

**Decisões de design:**

1. **Versionamento por hash + época:** tabela `table_versions` guarda, por tabela lógica, `version` (monotônica), `content_hash` (SHA-256 do conteúdo canônico) e `published_at`. O Muninn compara hashes via `GET /api/v1/tables/version` e só baixa o que mudou (contrato já previsto no [v2](../../v2/services/vanir.md)).
2. **Escrita transacional:** alterações de dados mestre + bump de versão + registro de auditoria ocorrem na mesma transação PG; o evento `MasterDataChanged` (com `table`, `version`, `content_hash`) é publicado em seguida (Kafka publish + fallback).
3. **Cache L2 do Huginn:** chaves `bins:{version}` no Dragonfly; ao consumir `MasterDataChanged(table=card_bins)`, o Huginn carrega a nova versão do Vanir, popula o L2 e troca o ponteiro `bins:current` — invalidação atômica, sem janela de cache vazio.
4. **Expiração de CAPK:** job diário marca `status=EXPIRED` quando `expiration_date < NOW()`; CAPKs expiradas saem da resposta de `/tables/capks` (mas permanecem no histórico). Alerta antecipado em 90/30 dias.
5. **Sem MinIO/CDN:** distribuição é REST direto do Vanir (volumes baixos: 20–30 CAPKs, 6–12 AIDs, milhares de BIN ranges), com ETag/`If-None-Match` para economizar banda de terminal.

### Fluxo de atualização operacional (ex.: nova BIN range)

```mermaid
sequenceDiagram
    autonumber
    participant OP as Operador (Portal/CLI)
    participant VAN as Vanir API
    participant PG as PostgreSQL Global
    participant K as Kafka Global
    participant HUG as Huginn
    participant DF as Dragonfly L2

    OP->>VAN: POST /api/v1/tables/bins {bin_range_start, bin_range_end, brand, ...}
    VAN->>VAN: Valida overlap de ranges + brand existente
    VAN->>PG: INSERT card_bins + UPDATE table_versions (v+1, hash) + audit (TX única)
    VAN->>K: publish MasterDataChanged {table: card_bins, version, hash}
    VAN-->>OP: 201 {version}
    K->>HUG: MasterDataChanged
    HUG->>VAN: GET /api/v1/tables/bins (If-None-Match)
    VAN-->>HUG: 200 + ETag (nova versão)
    HUG->>DF: SET bins:{v+1} ... / SET bins:current = v+1
```

**Rotação de CAPK:** a nova chave entra com **novo índice** (`capk_index`) e convive com a anterior (overlap — cartões indicam o índice via tag 8F); a antiga expira por `expiration_date` ou é revogada manualmente. Nunca há substituição in-place de módulo/expoente de um índice publicado.

## 7. Contratos

- **REST (OpenAPI 3.0):**

| Endpoint | Método | Descrição |
| :-- | :-- | :-- |
| `/api/v1/tables/version` | GET | `{aids: {version, hash}, capks: {...}, bins: {...}, mcc: {...}}`. |
| `/api/v1/tables/aids` | GET | Lista de AIDs (campos do contrato v2: `aid`, `application_label`, TACs, floor limits, limites contactless...). ETag por versão. |
| `/api/v1/tables/capks` | GET | CAPKs ativas (não expiradas): `rid`, `capk_index`, `modulus`, `exponent`, `sha1_checksum`, `expiration_date`. |
| `/api/v1/tables/bins` | GET | BIN ranges: `bin_range_start/end`, `brand`, `product_type`, `issuer_id/name`, capacidades, `country_code`. |
| `/api/v1/tables/mcc` | GET | Códigos MCC + categoria (consulta operacional/validação de onboarding). |
| `/api/v1/tables/{aids|capks|bins|mcc}` | POST/PUT | Gestão (roles `masterdata:editor`); toda escrita versiona + audita. |
| `/api/v1/tables/capks/{rid}/{index}` | DELETE | Revogação manual de CAPK (marca `REVOKED`, versiona). |

- **Eventos Kafka (AsyncAPI):**

| Tópico | Chave | Evento | Payload |
| :-- | :-- | :-- | :-- |
| `bifrost.masterdata.changes` | `table_name` | `MasterDataChanged` | `{table, version, content_hash, changed_keys[], published_at}` |

  Consumidores: Huginn (invalidação L2 de BINs), Reporting DB, Portal ([SPEC-034](SPEC-034-bff-portal-operacional.md)).

- **ISO 8583:** os dados desta spec alimentam a montagem/validação de DEs no gateway (ex.: DE 2 → BIN lookup; DE 18 → MCC; DE 55 → tags EMV do dicionário `emv_tags`). Referência: [`v3/referencias/iso8583/`](../referencias/iso8583/).

## 8. Modelo de Dados

PostgreSQL 16, schema `vanir` (migrations Flyway `V3xx__`). Estrutura derivada dos seeds v1 com normalização para o contrato v2:

```sql
CREATE TABLE emv_tags (            -- seed 001 (dicionário EMV Books 3/4, ISO 7816-4)
    tag VARCHAR(4) PRIMARY KEY, name VARCHAR(120) NOT NULL, description TEXT,
    format VARCHAR(10) NOT NULL,   -- BCD | BINARY | ASCII
    source VARCHAR(10) NOT NULL,   -- EMV | ISO
    min_length SMALLINT, max_length SMALLINT, is_constructed BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE mcc_codes (           -- seed 002 (ISO 18245)
    mcc_code VARCHAR(4) PRIMARY KEY, description VARCHAR(120) NOT NULL,
    category_type VARCHAR(30) NOT NULL   -- Retail | Airline | Hotel | Service | ...
);

CREATE TABLE card_brands (         -- seed 003
    brand_id UUID PRIMARY KEY, name VARCHAR(40) NOT NULL UNIQUE,
    type VARCHAR(20) NOT NULL,     -- CREDIT | CREDIT_DEBIT | VOUCHER
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE card_bins (           -- seed 004
    id BIGSERIAL PRIMARY KEY,
    bin_range_start VARCHAR(8) NOT NULL, bin_range_end VARCHAR(8) NOT NULL,
    brand_id UUID NOT NULL REFERENCES card_brands(brand_id),
    product_type VARCHAR(10) NOT NULL, -- CREDIT | DEBIT | PREPAID | VOUCHER | MULTIPLE
    issuer_id VARCHAR(11), issuer_name VARCHAR(30),
    emv_supported BOOLEAN NOT NULL DEFAULT TRUE,
    contactless_supported BOOLEAN NOT NULL DEFAULT TRUE,
    international BOOLEAN NOT NULL DEFAULT FALSE, country_code VARCHAR(3),
    CONSTRAINT uq_bin_range UNIQUE (bin_range_start, bin_range_end),
    CONSTRAINT ck_bin_range CHECK (bin_range_end >= bin_range_start)
);
CREATE INDEX idx_card_bins_lookup ON card_bins (bin_range_start, bin_range_end);

CREATE TABLE emv_aids (            -- seed 005 (perfil "High Trust")
    aid VARCHAR(32) PRIMARY KEY, application_label VARCHAR(16) NOT NULL,
    application_version_number VARCHAR(4),
    tac_default VARCHAR(10) NOT NULL, tac_denial VARCHAR(10) NOT NULL, tac_online VARCHAR(10) NOT NULL,
    cless_tac_default VARCHAR(10), cless_tac_denial VARCHAR(10), cless_tac_online VARCHAR(10),
    terminal_floor_limit BIGINT NOT NULL, threshold_value BIGINT,
    target_percentage SMALLINT, max_target_percentage SMALLINT,
    contactless_floor_limit BIGINT, contactless_cvm_limit BIGINT, contactless_transaction_limit BIGINT,
    partial_aid_selection BOOLEAN NOT NULL DEFAULT TRUE,
    ddol VARCHAR(64), tdol VARCHAR(64),
    allow_online_pin BOOLEAN NOT NULL DEFAULT TRUE, allow_offline_pin BOOLEAN NOT NULL DEFAULT TRUE,
    allow_contactless BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE emv_capks (           -- seed 006 (somente chaves de TESTE em Git)
    rid VARCHAR(10) NOT NULL, capk_index VARCHAR(2) NOT NULL,
    modulus TEXT NOT NULL, exponent VARCHAR(6) NOT NULL,
    sha1_checksum VARCHAR(40) NOT NULL,
    expiration_date DATE NOT NULL,
    hash_algorithm VARCHAR(6) NOT NULL DEFAULT 'SHA1',
    pk_algorithm VARCHAR(6) NOT NULL DEFAULT 'RSA',
    status VARCHAR(10) NOT NULL DEFAULT 'ACTIVE',  -- ACTIVE | EXPIRED | REVOKED
    PRIMARY KEY (rid, capk_index)
);

CREATE TABLE table_versions (
    table_name VARCHAR(20) PRIMARY KEY,           -- aids | capks | bins | mcc | tags | brands
    version BIGINT NOT NULL, content_hash VARCHAR(64) NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**Retenção:** dados mestre não são apagados — alterações são versionadas e auditadas em `vanir_audit_log` ([SPEC-031](SPEC-031-vanir-onboarding-merchants.md)); CAPKs expiradas/revogadas permanecem para trilha de certificação.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Latência `GET /tables/*` (P95) | < 100ms (payload completo de BINs < 2MB) |
| Carga completa de tabelas no terminal (P95) | < 10s |
| Propagação de mudança até L2 do Huginn (P99) | < 30s |
| Disponibilidade das APIs de tabelas | 99.9% / 30 dias (leitura degrada para cache local do terminal) |

## 10. Segurança

- **Escrita** somente com mTLS de serviço ou OIDC com role `masterdata:editor` (segregada de `merchant:*`); DELETE de CAPK exige role `masterdata:admin`. Toda escrita auditada (actor, diff, trace_id).
- **CAPKs de produção** carregadas exclusivamente via API a partir de fonte segura (cerimônia operacional), nunca via seed em Git — o repositório contém apenas chaves de teste dos guias das bandeiras (regra herdada do seed v1).
- **Integridade na distribuição:** respostas com `content_hash`; terminal valida o hash após download (mitiga corrupção/MITM residual sob mTLS). Ameaças conforme SPEC-004.
- Sem dados pessoais nestas tabelas — LGPD N/A (apenas dados técnicos públicos das bandeiras).

## 11. Observabilidade

- **Métricas:** `vanir_tables_version{table}` (gauge), `vanir_tables_requests_total{table,status}`, `vanir_tables_payload_bytes{table}`, `vanir_capk_days_to_expiry` (gauge, mínimo entre ativas), `vanir_masterdata_changes_total{table}`, `huginn_bins_cache_version` (para detectar drift Vanir↔L2).
- **Alertas:** CAPK ativa expirando em < 30 dias (P2) e < 7 dias (P1); drift entre `vanir_tables_version{bins}` e `huginn_bins_cache_version` por > 5 min (P2); falha de carga de terminal > 1% (P2).
- **Dashboard:** versão corrente por tabela, idade da última publicação, mapa de adoção de versão pelos terminais (via métricas do Muninn).

## 12. Critérios de Aceite

```gherkin
Cenário: Migração dos seeds v1 para o schema v2
  Dado as migrations Flyway aplicadas em um banco vazio
  Quando os seeds convertidos são executados
  Então emv_tags, mcc_codes, card_brands, card_bins, emv_aids e emv_capks contêm os dados do v1
  E table_versions registra versão 1 e content_hash para cada tabela

Cenário: Inicialização de terminal (Muninn)
  Dado um terminal sem tabelas locais
  Quando o SDK chama GET /api/v1/tables/version e baixa aids, capks e bins
  Então cada resposta traz ETag e content_hash consistentes com table_versions
  E o terminal conclui a carga em menos de 10 segundos

Cenário: Terminal atualizado não rebaixa tabelas
  Dado um terminal com as versões correntes das tabelas
  Quando o SDK chama GET /api/v1/tables/aids com If-None-Match do ETag atual
  Então a resposta é 304 Not Modified

Cenário: Nova BIN range propaga ao cache do Huginn
  Dado o Huginn com bins:current apontando para a versão N no Dragonfly L2
  Quando o operador cadastra uma nova BIN range via POST /api/v1/tables/bins
  Então a versão de card_bins vira N+1 e MasterDataChanged é publicado
  E o Huginn materializa bins:{N+1} e troca bins:current em menos de 30 segundos

Cenário: Rejeição de BIN range sobreposta
  Dado uma BIN range existente 400000–400999 para Visa
  Quando o operador tenta cadastrar a range 400500–400600
  Então a resposta é 422 com Problem Details indicando overlap
  E nenhuma versão nova é publicada

Cenário: CAPK expirada sai da distribuição
  Dado uma CAPK com expiration_date anterior à data atual
  Quando o job diário de expiração executa
  Então a CAPK transita para EXPIRED
  E GET /api/v1/tables/capks não a retorna mais
  E a versão de capks é incrementada com evento MasterDataChanged

Cenário: Rotação de CAPK com overlap de índices
  Dado a CAPK ativa (rid A000000003, index 52)
  Quando o operador cadastra nova CAPK (rid A000000003, index 53)
  Então ambas aparecem em GET /api/v1/tables/capks até a expiração da antiga
  E é rejeitada com 409 qualquer tentativa de alterar modulus/exponent do index 52
```

## 13. Plano de Entrega

1. **Fatia 1 — Schema + seeds:** migrations das 6 tabelas + `table_versions`; conversão dos seeds v1; validação de integridade (FKs brand↔bin, checksums de CAPK).
2. **Fatia 2 — APIs de leitura:** `GET /tables/*` com ETag/hash; integração de referência com o fluxo de init do Muninn.
3. **Fatia 3 — APIs de escrita + versionamento:** POST/PUT com validações (overlap de BIN, imutabilidade de CAPK publicada), auditoria, `MasterDataChanged`.
4. **Fatia 4 — Cache L2 + expiração:** consumer no Huginn (reload + swap de ponteiro), job de expiração de CAPK, alertas.
5. **Fatia 5 — Processo operacional:** runbook de rotação de CAPK e inclusão de BIN, permissões RBAC, dashboard.

- **DoR:** SPEC-031 entregue (Vanir com API/auditoria/Kafka); Dragonfly disponível no Stamp de referência.
- **DoD:** cenários Gherkin automatizados; seeds v1 100% migrados com verificação de contagem/checksum; runbook operacional revisado; dashboard publicado.

## 14. Referências

- **Fontes v1:** `v1/Vanir/infra/db/seeds/001_emv_tags_seed.sql` … `006_emv_capks_seed.sql` (estrutura e amostras; fontes EMV Book 3/4, ISO 18245, ABECS, guias de teste Visa/Mastercard).
- **Documentos v2:** [`v2/services/vanir.md`](../../v2/services/vanir.md) (seção "Tabelas EMV (AID, CAPK, BIN)") · [`v2/services/muninn.md`](../../v2/services/muninn.md) (Carga de Tabelas EMV) · [`v2/services/huginn.md`](../../v2/services/huginn.md) (cache L2 de BINs) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- **Referências ISO:** [`v3/referencias/iso8583/`](../referencias/iso8583/).
