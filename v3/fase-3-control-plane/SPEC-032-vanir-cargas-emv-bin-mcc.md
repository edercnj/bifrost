---
id: SPEC-032
title: "Vanir — Cargas de Dados Mestre EMV/BIN/MCC"
phase: 3
services: [vanir, huginn, muninn]
depends_on: [SPEC-031]
status: ready
sources:
  - v1/Vanir/infra/db/seeds/001_emv_tags_seed.sql
  - v1/Vanir/infra/db/seeds/002_mcc_codes_seed.sql
  - v1/Vanir/infra/db/seeds/003_card_brands_seed.sql
  - v1/Vanir/infra/db/seeds/004_card_bins_seed.sql
  - v1/Vanir/infra/db/seeds/005_emv_aids_seed.sql
  - v1/Vanir/infra/db/seeds/006_emv_capks_seed.sql
  - v3/referencias/tef-pinpad/README.md
v2_refs:
  - v2/services/vanir.md
  - v2/services/muninn.md
  - v2/services/huginn.md
---

# SPEC-032 — Vanir — Cargas de Dados Mestre EMV/BIN/MCC

## 1. Objetivo

Migrar os seis seeds de dados mestre do Vanir v1 (EMV Tags, MCC, Bandeiras, BIN ranges, AIDs, CAPKs) para o schema v2 em PostgreSQL 16, especificar o pipeline de carga e versionamento (incluindo controle de expiração de CAPK), as APIs de distribuição consumidas pelo Muninn (inicialização de terminal) e pelo Huginn (cache Dragonfly L2), e o processo operacional de atualização contínua (novas BIN ranges, rotação de CAPK).

Para o PDV com TEF, esta especificação inclui o [contrato de integração do pinpad ABECS](pinpad-abecs.md). A mesma aplicação pode ter parâmetros distintos em cada rede. O Vanir conserva os originais por adquirente e o Muninn entrega ao dispositivo a combinação autorizada para a loja.

## 2. Valor de Negócio

- **Problema:** o [documento v2 do Vanir](../../v2/services/vanir.md) define as tabelas EMV/AID/CAPK/BIN como responsabilidade do serviço, mas não especifica de onde vêm os dados nem como são versionados e distribuídos. Sem carga inicial, nenhum terminal inicializa (sem AIDs/CAPKs não há leitura de chip) e o Huginn não deriva bandeira/produto (sem BINs).
- **Beneficiários:** Muninn (terminais funcionais desde o primeiro boot), Huginn (roteamento e validação de produto), operações (atualização de BIN/CAPK sem release), certificação EMV (dados rastreáveis por versão).
- **Métrica de sucesso:** terminal novo completa a carga de tabelas em < 10s; alteração de BIN range propagada ao cache L2 do Huginn em < 30s; zero CAPKs expiradas servidas a terminais.

## 3. Escopo

- Migrations (Flyway) para revogações de certificados de emissor, versões e as seis tabelas de origem: `emv_tags`, `mcc_codes`, `card_brands`, `card_bins`, `emv_aids`, `emv_capks`.
- Conversão dos seeds v1 (`v1/Vanir/infra/db/seeds/`) para o novo schema, com normalização de nomes de campos para o contrato do [v2](../../v2/services/vanir.md) (mapa de-para completo no §8.1).
- Pipeline de carga e versionamento: toda escrita gera nova versão do catálogo (`table_versions` com hash por tabela) e evento `MasterDataChanged`.
- Controle de ciclo de vida de CAPK: `expiration_date`, job diário de expiração, bloqueio de distribuição de chaves expiradas.
- APIs de distribuição: `GET /api/v1/tables/{version|aids|capks|bins|mcc}` (init do Muninn); warm-up e invalidação do cache Dragonfly L2 consumido pelo Huginn.
- Processo operacional: inclusão de nova BIN range, rotação de CAPK (overlap por índice), atualização de MCC — via API autenticada + auditoria.

## 4. Fora de Escopo

- Onboarding de merchants — [SPEC-031](SPEC-031-vanir-onboarding-merchants.md) (o MCC do merchant referencia `mcc_codes` desta spec).
- Lógica EMV do terminal (Application Selection, SDA/DDA/CDA) — documentada no [Muninn v2](../../v2/services/muninn.md); o kernel permanece no dispositivo. O anexo cobre a orquestração local pelo Muninn.
- Uso transacional da tabela de BINs pelo Huginn (derivação de brand no authorize) — specs da fase 4 (gateway); aqui entregamos a carga e a distribuição.
- Ingestão automática de arquivos das bandeiras (Visa/Mastercard bulletins) — processo futuro; nesta fase a atualização é via API operacional.
- CAPKs de produção: **chaves reais nunca são versionadas em Git** (regra herdada do seed v1); somente chaves de teste nos seeds.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-031 | Serviço Vanir operacional (API, PG Global, eventos Kafka, auditoria). |
| Serviço/Infra v2 | PostgreSQL Global | Persistência das tabelas de dados mestre. |
| Serviço/Infra v2 | Kafka Global | Evento `MasterDataChanged` em `bifrost.masterdata.changes` (invalidação de caches). |
| Serviço/Infra v2 | Dragonfly (por Stamp) | Cache L2 consumido pelo [Huginn](../../v2/services/huginn.md). |

## 6. Arquitetura e Design

O Vanir permanece **source of truth**; consumidores recebem dados derivados:

```mermaid
graph LR
    OP["Operador / Pipeline<br/>(API autenticada)"] -->|"POST/PUT /tables/*"| VAN["Vanir (Stamp-MGMT)"]
    SEED["Seeds v3 (migrations)"] --> PG[("PostgreSQL Global<br/>emv_tags · mcc · brands<br/>bins · aids · capks<br/>table_versions")]
    VAN --> PG
    VAN -->|"MasterDataChanged"| K["Kafka Global<br/>bifrost.masterdata.changes"]
    K --> HUG["Huginn (Cell)"]
    HUG -->|"reload + SET"| DF[("Dragonfly L2<br/>bins:{version}")]
    MUN["Muninn (terminal)"] -->|"GET /tables/version<br/>GET /tables/aids|capks|bins"| VAN
```

**Decisões de design:**

1. **Versionamento por hash + época:** tabela `table_versions` guarda, por tabela lógica e escopo, `version` (monotônica), `content_hash` (SHA-256 do conteúdo canônico: linhas ordenadas por PK, serialização JSON estável) e `published_at`. O Muninn compara hashes via `GET /api/v1/tables/version` e só baixa o que mudou (contrato já previsto no [v2](../../v2/services/vanir.md)).
2. **Escrita transacional:** alterações de dados mestre + bump de versão + registro em `vanir_audit_log` ocorrem na mesma transação PG; o evento `MasterDataChanged` (com `table`, `version`, `content_hash`) é publicado em seguida (Kafka publish + fallback, [SPEC-031](SPEC-031-vanir-onboarding-merchants.md)).
3. **Cache L2 do Huginn:** chaves `bins:{version}` no Dragonfly; ao consumir `MasterDataChanged(table=card_bins)`, o Huginn carrega a nova versão do Vanir, popula o L2 e troca o ponteiro `bins:current` — invalidação atômica, sem janela de cache vazio.
4. **Expiração de CAPK:** job diário (02:00 UTC) marca `status=EXPIRED` quando `expiration_date < NOW()`; CAPKs expiradas saem da resposta de `/tables/capks` (mas permanecem no histórico). Alerta antecipado em 90/30/7 dias.
5. **Sem CDN/armazenamento de objetos para tabelas:** distribuição é REST direto do Vanir (volumes baixos: 20–30 CAPKs, 6–12 AIDs, milhares de BIN ranges), com ETag/`If-None-Match` para economizar banda de terminal.

### 6.1 Fluxo de atualização operacional (ex.: nova BIN range)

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

### 6.2 Ciclo de vida da CAPK

**Rotação:** a nova chave entra com **novo índice** (`capk_index`) e convive com a anterior (overlap — cartões indicam o índice via tag 8F); a antiga expira por `expiration_date` ou é revogada manualmente. Nunca há substituição in-place de módulo/expoente de um índice publicado (imutabilidade — `409` na API).

```mermaid
stateDiagram-v2
    [*] --> ACTIVE: POST /tables/capks (nova chave, novo índice)
    ACTIVE --> EXPIRED: Job diário (expiration_date < NOW)
    ACTIVE --> REVOKED: DELETE /tables/capks/{rid}/{index} (comprometimento/erro)
    EXPIRED --> [*]: Permanece no histórico (trilha de certificação)
    REVOKED --> [*]: Permanece no histórico (trilha de certificação)
```

| De | Para | Gatilho | Efeito |
| :-- | :-- | :-- | :-- |
| — | ACTIVE | `POST /tables/capks` (validações: checksum SHA-1 confere, índice inédito para o RID nessa adquirente) | Entra em `/tables/capks`; versão `capks` +1; `MasterDataChanged` |
| ACTIVE | EXPIRED | Job diário de expiração | Sai de `/tables/capks`; versão +1; `MasterDataChanged`; alerta se era a única do RID |
| ACTIVE | REVOKED | `DELETE` com role `masterdata:admin` | Sai de `/tables/capks`; versão +1; `MasterDataChanged`; audit com motivo |

### 6.3 Perfil da rede e pacote de carga

O adaptador de cada parceiro normaliza seus registros e conserva a origem e a revisão do contrato. O identificador interno `acquirer_id` acompanha a configuração do parceiro. O pacote de cada vínculo autenticado contém a associação entre esse identificador e um único `TAB_ACQ` de 01 a 99, sem colisões entre redes. O identificador 00 fica reservado à projeção compartilhada de CAPKs. Nenhum registro de origem pertence a 00.

O manifesto assinado do vínculo identifica integradora, estabelecimento, filial, dispositivo, modo de carga, redes autorizadas, versão de dez caracteres e validade. Para cada rede inclui a versão e o hash das três tabelas, inclusive da lista vazia de certificados revogados. Uma alteração de permissões ou do mapa também invalida o pacote. No modo apartado manter uma versão por rede. No unificado calcular uma versão para o conjunto. O Muninn confere o manifesto, monta os lotes e confronta as versões antes de enviar. Se uma versão mudar durante o download, descarta a montagem e começa com o manifesto novo.

A composição mantém a identidade de cada registro e os campos exigidos pelo perfil ABECS (§4.1). Validar comprimento, tipo de aplicação, formato, índices exclusivos dentro de cada tabela e cobertura de chaves antes da publicação. O DDL abaixo mostra os campos pesquisáveis. O adaptador preserva os demais parâmetros do perfil no registro de origem. Aglutinação ocorre só na projeção para o pinpad. Ver [regras de carga, contato e aproximação](pinpad-abecs.md).

## 7. Contratos

### 7.1 REST (OpenAPI 3.0)

Prefixo `/api/v1`. Leitura: mTLS de serviço/dispositivo. Escrita: OIDC role `masterdata:editor` (DELETE de CAPK: `masterdata:admin`). Erros em Problem Details (RFC 7807).

**Escopo EMV.** Usar `?acquirer_id=REDE_A` nas operações de AIDs, CAPKs, certificados revogados e na consulta de versões por rede. Conferir permissão pelo vínculo autenticado antes de resolver a tabela ou responder 304. Escrita sem escopo ou leitura ambígua retorna 400. Rede fora do vínculo retorna 403. Para compatibilidade, uma leitura antiga sem seletor só resolve a rede quando há exatamente uma autorizada. BIN, marcas, tags e MCC continuam globais. O ETag de uma tabela EMV inclui rede, tabela e versão. O cliente separa o cache também por vínculo.

`GET /api/v1/tables/manifest` resolve o manifesto da seção 6.3 para o dispositivo autenticado. Validar as versões e hashes de cada resposta contra esse manifesto. `GET /api/v1/tables/revoked` retorna o mesmo envelope de AIDs com os campos do registro de revogação da seção 8.2. `PUT /api/v1/tables/revoked` substitui a lista inteira da rede com auditoria e validação de duplicatas. Uma lista vazia explícita é diferente de uma resposta ausente.

#### GET `/api/v1/tables/version`

Códigos: `200`.

```json
// Response 200
{
  "acquirer_id": "REDE_A",
  "revoked": { "version": 1, "content_hash": "4f53cd...64hex", "published_at": "2026-08-01T10:00:00Z" },
  "tags":   { "version": 3,  "content_hash": "9c2f8e...64hex", "published_at": "2026-08-01T10:00:00Z" },
  "mcc":    { "version": 2,  "content_hash": "1ab2cd...64hex", "published_at": "2026-07-15T09:00:00Z" },
  "brands": { "version": 1,  "content_hash": "77aa88...64hex", "published_at": "2026-06-01T08:00:00Z" },
  "bins":   { "version": 41, "content_hash": "f0e1d2...64hex", "published_at": "2026-08-20T14:02:11Z" },
  "aids":   { "version": 5,  "content_hash": "3c4d5e...64hex", "published_at": "2026-08-10T11:00:00Z" },
  "capks":  { "version": 8,  "content_hash": "b6a7c8...64hex", "published_at": "2026-08-18T02:00:05Z" }
}
```

#### GET `/api/v1/tables/aids`

Códigos: `200` (headers `ETag: "REDE_A-aids-v5"`, `X-Content-Hash`) · `304` (If-None-Match).

```json
// Response 200 (excerto)
{
  "acquirer_id": "REDE_A",
  "version": 5,
  "content_hash": "3c4d5e...64hex",
  "items": [
    {
      "tab_recidx": "01", "app_type": "01",
      "aid": "A0000000031010", "application_label": "Visa Credit", "application_version_number": "008C",
      "tac_default": "DC4000A800", "tac_denial": "0010000000", "tac_online": "DC4004F800",
      "cless_tac_default": "DC4000A800", "cless_tac_denial": "0010000000", "cless_tac_online": "DC4004F800",
      "terminal_floor_limit": 5000, "threshold_value": 20000,
      "target_percentage": 0, "max_target_percentage": 20,
      "contactless_floor_limit": 10000, "contactless_cvm_limit": 20000, "contactless_transaction_limit": 50000,
      "partial_aid_selection": true, "ddol": "9F3704", "tdol": "9F6304",
      "allow_online_pin": true, "allow_offline_pin": true, "allow_contactless": true
    }
  ]
}
```

#### GET `/api/v1/tables/capks`

Somente CAPKs `ACTIVE` (não expiradas/revogadas). Códigos: `200` · `304`.

```json
// Response 200 (excerto)
{
  "acquirer_id": "REDE_A",
  "version": 8,
  "content_hash": "b6a7c8...64hex",
  "items": [
    { "tab_recidx": "02", "rid": "A000000003", "capk_index": "52", "modulus": "C94383D680...hex", "exponent": "03", "sha1_checksum": "d83135b54acc9c336592285153291585973e4453", "expiration_date": "2030-12-31", "hash_algorithm": "SHA1", "pk_algorithm": "RSA" }
  ]
}
```

#### GET `/api/v1/tables/bins`

Códigos: `200` · `304`. Payload completo < 2MB (milhares de ranges).

```json
// Response 200 (excerto)
{
  "version": 41,
  "content_hash": "f0e1d2...64hex",
  "items": [
    { "bin_range_start": "40000000", "bin_range_end": "40099999", "brand": "Visa", "product_type": "CREDIT", "issuer_id": null, "issuer_name": "Bradesco", "emv_supported": true, "contactless_supported": true, "international": false, "country_code": "BRA" }
  ]
}
```

#### GET `/api/v1/tables/mcc`

Códigos: `200` · `304`.

```json
// Response 200 (excerto)
{ "version": 2, "content_hash": "1ab2cd...64hex", "items": [ { "mcc_code": "5462", "description": "Bakeries", "category_type": "Retail" } ] }
```

#### POST `/api/v1/tables/bins` — inclusão de BIN range

Códigos: `201` · `404 BRAND_NOT_FOUND` · `422 BIN_RANGE_OVERLAP` / `BIN_RANGE_INVALID` · `403` sem role.

```json
// Request
{ "bin_range_start": "40620000", "bin_range_end": "40629999", "brand": "Visa", "product_type": "CREDIT", "issuer_name": "Banco Novo", "emv_supported": true, "contactless_supported": true, "international": false, "country_code": "BRA" }
```

```json
// Response 201
{ "id": 4302, "table": "bins", "version": 42, "content_hash": "aa12bb...64hex" }
```

```json
// Response 422 (Problem Details)
{ "type": "https://bifrost.io/problems/bin-range-overlap", "title": "BIN range sobreposta", "status": 422, "code": "BIN_RANGE_OVERLAP", "detail": "Range 40050000-40060000 conflita com 40000000-40099999 (Visa/CREDIT).", "conflicting_range": { "bin_range_start": "40000000", "bin_range_end": "40099999" }, "trace_id": "00-1122...-01" }
```

#### POST `/api/v1/tables/capks` — nova CAPK

Códigos: `201` · `409 CAPK_INDEX_IMMUTABLE` (tentativa de alterar modulus/exponent de índice publicado) · `422 CAPK_CHECKSUM_MISMATCH` · `403`.

#### PUT `/api/v1/tables/{aids|mcc}` — atualização versionada

Códigos: `200` (nova versão) · `422` validação · `403`. AIDs: atualização de parâmetros (TACs, limites) é permitida — a identidade (adquirente, AID, tipo de aplicação) é imutável.

#### DELETE `/api/v1/tables/capks/{rid}/{index}` — revogação manual

Role `masterdata:admin`. Códigos: `200` (marca `REVOKED`, versiona) · `404` · `410` já revogada/expirada (idempotência informativa).

```json
// Request
{ "reason": "KEY_COMPROMISE" }
// Response 200
{ "acquirer_id": "REDE_A", "rid": "A000000003", "capk_index": "52", "status": "REVOKED", "table": "capks", "version": 9 }
```

### 7.2 Eventos Kafka (AsyncAPI)

| Tópico | Chave de partição | Evento |
| :-- | :-- | :-- |
| `bifrost.masterdata.changes` | `table_name` para globais e `acquirer_id:table_name` para EMV | `MasterDataChanged` |

Eventos de AIDs, CAPKs e revogações incluem `data.acquirer_id`. Comparar versões por escopo e tabela para que um evento de uma rede não descarte atualizações de outra.

**Semântica: at-least-once** (publish pós-commit + `kafka_fallback`); consumidores deduplicam por `event_id` e, adicionalmente, ignoram versões ≤ à corrente (`version` monotônica torna o consumo naturalmente idempotente).

```json
// bifrost.masterdata.changes — MasterDataChanged (chave: "card_bins")
{
  "event_id": "c1d2e3f4-a5b6-4c7d-8e9f-0a1b2c3d4e5f",
  "event_type": "MasterDataChanged",
  "timestamp": "2026-08-20T14:02:11Z",
  "trace_id": "00-1122aabb3344-cc55-01",
  "data": {
    "table": "card_bins",
    "version": 42,
    "content_hash": "aa12bb...64hex",
    "changed_keys": ["40620000-40629999"],
    "published_at": "2026-08-20T14:02:11Z"
  }
}
```

Consumidores: Huginn (invalidação L2 de BINs), Reporting DB, Portal ([SPEC-034](SPEC-034-bff-portal-operacional.md)). O Muninn **não** consome Kafka — detecta mudanças por polling de `/tables/version`.

### 7.3 ISO 8583

Os dados desta spec alimentam a montagem/validação de DEs no gateway (ex.: DE 2 → BIN lookup; DE 18 → MCC; DE 55 → tags EMV do dicionário `emv_tags`). Referência: [`v3/referencias/iso8583/`](../referencias/iso8583/).

## 8. Modelo de Dados

### 8.1 Mapa de-para seeds v1 → schema v2

| Tabela | Campo v1 (seed) | Campo v2 | Transformação |
| :-- | :-- | :-- | :-- |
| `emv_tags` | todos | idênticos | Cópia direta (remover linhas duplicadas do seed — `9F26`/`9F10` aparecem 2×; PK deduplica) |
| `mcc_codes` | todos | idênticos | Cópia direta |
| `card_brands` | `logo_url` | — (removido) | Descartado; adicionado `active BOOLEAN DEFAULT TRUE` |
| `card_bins` | `type` | `product_type` | Rename; domínio ampliado (`MULTIPLE`) |
| `card_bins` | `issuer_code` | `issuer_name` | Rename (v1 guardava o nome); `issuer_id` novo (nullable) |
| `card_bins` | ranges de 6 dígitos | ranges de 8 dígitos | Padding: start + `"00"`, end + `"99"` (ex.: `400000`→`40000000`, `400999`→`40099999`) |
| `card_bins` | — | `emv_supported`, `contactless_supported`, `international` | Novos; default `TRUE/TRUE/FALSE` na migração |
| `emv_aids` | `label` | `application_label` | Rename |
| `emv_aids` | `floor_limit` | `terminal_floor_limit` | Rename |
| `emv_aids` | `cless_floor_limit`, `cless_cvm_limit`, `cless_transaction_limit` | `contactless_floor_limit`, `contactless_cvm_limit`, `contactless_transaction_limit` | Rename (TACs contactless mantêm prefixo `cless_tac_*`) |
| `emv_aids` | — | `target_percentage`, `partial_aid_selection` | Novos; default `0` / `TRUE` |
| `emv_capks` | `key_index` | `capk_index` | Rename |
| `emv_capks` | `checksum` | `sha1_checksum` | Rename |
| `emv_capks` | `expiry_date` | `expiration_date` | Rename |
| `emv_capks` | `hash_algorithm INT (1)` | `hash_algorithm VARCHAR ('SHA1')` | Decodificação de enum |
| `emv_capks` | `public_key_algorithm INT (1)` | `pk_algorithm VARCHAR ('RSA')` | Decodificação de enum |
| `emv_capks` | — | `status` | Novo (`ACTIVE` na carga; ciclo §6.2) |

Migrar os seeds EMV para a adquirente de laboratório `SIMULADOR` com índices estáveis por tabela. Em bases existentes exigir associação explícita à rede de origem, tipo de aplicação e índice antes de migrar. Recusar registros ambíguos e verificar totais e hashes por rede. Não replicar o perfil legado para todos os parceiros.

### 8.2 DDL

PostgreSQL 16, schema `vanir` (migrations Flyway `V032x__`; seeds convertidos como `R__seed_masterdata_*.sql` idempotentes):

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

CREATE TABLE card_bins (           -- seed 004 (ranges normalizados para 8 dígitos)
    id BIGSERIAL PRIMARY KEY,
    bin_range_start VARCHAR(8) NOT NULL, bin_range_end VARCHAR(8) NOT NULL,
    brand_id UUID NOT NULL REFERENCES card_brands(brand_id),
    product_type VARCHAR(10) NOT NULL, -- CREDIT | DEBIT | PREPAID | VOUCHER | MULTIPLE
    issuer_id VARCHAR(11), issuer_name VARCHAR(30),
    emv_supported BOOLEAN NOT NULL DEFAULT TRUE,
    contactless_supported BOOLEAN NOT NULL DEFAULT TRUE,
    international BOOLEAN NOT NULL DEFAULT FALSE, country_code VARCHAR(3),
    CONSTRAINT uq_bin_range UNIQUE (bin_range_start, bin_range_end),
    CONSTRAINT ck_bin_range CHECK (bin_range_end >= bin_range_start),
    CONSTRAINT ck_bin_digits CHECK (bin_range_start ~ '^[0-9]{8}$' AND bin_range_end ~ '^[0-9]{8}$')
);
CREATE INDEX idx_card_bins_lookup ON card_bins (bin_range_start, bin_range_end);
-- Anti-overlap declarativo (além da validação de aplicação):
-- ALTER TABLE card_bins ADD CONSTRAINT excl_bin_overlap EXCLUDE USING gist
--   (int8range(bin_range_start::bigint, bin_range_end::bigint, '[]') WITH &&);  -- requer btree_gist

CREATE TABLE emv_aids (            -- seed 005 (perfil "High Trust")
    acquirer_id VARCHAR(20) NOT NULL CHECK (acquirer_id ~ '^[A-Z0-9_]{2,20}$' AND acquirer_id <> '00'),
    tab_recidx VARCHAR(2) NOT NULL CHECK (tab_recidx ~ '^[0-9A-Z]{2}$' AND tab_recidx <> '00'),
    app_type VARCHAR(2) NOT NULL CHECK (app_type ~ '^[0-9]{2}$' AND app_type BETWEEN '01' AND '98'),
    aid VARCHAR(32) NOT NULL CHECK (aid ~ '^([0-9A-F]{2}){5,16}$'),
    PRIMARY KEY (acquirer_id, aid, app_type),
    UNIQUE (acquirer_id, tab_recidx),
    profile_parameters JSONB NOT NULL,
    application_label VARCHAR(16) NOT NULL,
    application_version_number VARCHAR(4),
    tac_default VARCHAR(10) NOT NULL, tac_denial VARCHAR(10) NOT NULL, tac_online VARCHAR(10) NOT NULL,
    cless_tac_default VARCHAR(10), cless_tac_denial VARCHAR(10), cless_tac_online VARCHAR(10),
    terminal_floor_limit BIGINT NOT NULL, threshold_value BIGINT,
    target_percentage SMALLINT NOT NULL DEFAULT 0, max_target_percentage SMALLINT,
    contactless_floor_limit BIGINT, contactless_cvm_limit BIGINT, contactless_transaction_limit BIGINT,
    partial_aid_selection BOOLEAN NOT NULL DEFAULT TRUE,
    ddol VARCHAR(64), tdol VARCHAR(64),
    allow_online_pin BOOLEAN NOT NULL DEFAULT TRUE, allow_offline_pin BOOLEAN NOT NULL DEFAULT TRUE,
    allow_contactless BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE emv_capks (           -- seed 006 (somente chaves de TESTE em Git)
    acquirer_id VARCHAR(20) NOT NULL CHECK (acquirer_id ~ '^[A-Z0-9_]{2,20}$' AND acquirer_id <> '00'),
    tab_recidx VARCHAR(2) NOT NULL CHECK (tab_recidx ~ '^[0-9A-Z]{2}$' AND tab_recidx <> '00'),
    UNIQUE (acquirer_id, tab_recidx),
    rid VARCHAR(10) NOT NULL, capk_index VARCHAR(2) NOT NULL,
    modulus TEXT NOT NULL, exponent VARCHAR(6) NOT NULL,
    sha1_checksum VARCHAR(40) NOT NULL,
    expiration_date DATE NOT NULL,
    hash_algorithm VARCHAR(6) NOT NULL DEFAULT 'SHA1',
    pk_algorithm VARCHAR(6) NOT NULL DEFAULT 'RSA',
    status VARCHAR(10) NOT NULL DEFAULT 'ACTIVE',  -- ACTIVE | EXPIRED | REVOKED
    PRIMARY KEY (acquirer_id, rid, capk_index),
    CONSTRAINT ck_capk_status CHECK (status IN ('ACTIVE','EXPIRED','REVOKED'))
);
CREATE INDEX idx_capks_active ON emv_capks (expiration_date) WHERE status = 'ACTIVE';

CREATE TABLE emv_revoked (
    acquirer_id VARCHAR(20) NOT NULL CHECK (acquirer_id ~ '^[A-Z0-9_]{2,20}$' AND acquirer_id <> '00'),
    tab_recidx VARCHAR(2) NOT NULL CHECK (tab_recidx ~ '^[0-9A-Z]{2}$' AND tab_recidx <> '00'),
    rid VARCHAR(10) NOT NULL CHECK (rid ~ '^[0-9A-F]{10}$'),
    capk_index VARCHAR(2) NOT NULL CHECK (capk_index ~ '^[0-9A-F]{2}$'),
    cert_serial VARCHAR(6) NOT NULL CHECK (cert_serial ~ '^[0-9A-F]{6}$'),
    PRIMARY KEY (acquirer_id, rid, capk_index, cert_serial),
    UNIQUE (acquirer_id, tab_recidx)
);

CREATE TABLE table_versions (
    table_name VARCHAR(20) NOT NULL,
    scope_id VARCHAR(20) NOT NULL,
    PRIMARY KEY (scope_id, table_name),
    CHECK ((table_name IN ('tags','mcc','brands','bins') AND scope_id = '*')
        OR (table_name IN ('aids','capks','revoked') AND scope_id ~ '^[A-Z0-9_]{2,20}$' AND scope_id <> '00')),
    version BIGINT NOT NULL, content_hash VARCHAR(64) NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
-- Carga inicial: uma linha por tabela e escopo com version = 1 e hash calculado pós-seed.
```

**Retenção:** dados mestre não são apagados — alterações são versionadas e auditadas em `vanir_audit_log` ([SPEC-031](SPEC-031-vanir-onboarding-merchants.md)); CAPKs expiradas/revogadas permanecem para trilha de certificação.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| Latência `GET /tables/*` (P95) | < 100ms (payload completo de BINs < 2MB) |
| Latência `GET /tables/version` (P95) | < 30ms |
| Carga completa de tabelas no terminal (P95) | < 10s |
| Propagação de mudança até L2 do Huginn (P99) | < 30s |
| Disponibilidade das APIs de tabelas | 99.9% / 30 dias (leitura degrada para cache local do terminal) |
| Taxa de 304 em terminais atualizados | > 95% das chamadas de verificação |

## 10. Segurança

- **Escrita** somente com mTLS de serviço ou OIDC com role `masterdata:editor` (segregada de `merchant:*`); DELETE de CAPK exige role `masterdata:admin`. Toda escrita auditada (actor, diff, trace_id) em `vanir_audit_log`.
- **CAPKs de produção** carregadas exclusivamente via API a partir de fonte segura (cerimônia operacional com dois operadores), nunca via seed em Git — o repositório contém apenas chaves de teste dos guias das bandeiras (regra herdada do seed v1).
- **Integridade na distribuição:** respostas com `content_hash` (SHA-256); terminal valida o hash após download e valida `sha1_checksum` de cada CAPK (mitiga corrupção/MITM residual sob mTLS). Ameaças conforme SPEC-004.
- Sem dados pessoais nestas tabelas — LGPD N/A (apenas dados técnicos públicos das bandeiras).

## 11. Observabilidade

- **Métricas:** `vanir_tables_version{table}` (gauge), `vanir_tables_requests_total{table,status}`, `vanir_tables_payload_bytes{table}`, `vanir_capk_days_to_expiry` (gauge, mínimo entre ativas), `vanir_masterdata_changes_total{table}`, `huginn_bins_cache_version` (para detectar drift Vanir↔L2).
- **Alertas:** CAPK ativa expirando em < 30 dias (P2) e < 7 dias (P1); drift entre `vanir_tables_version{bins}` e `huginn_bins_cache_version` por > 5 min (P2); falha de carga de terminal > 1% (P2); RID sem nenhuma CAPK ativa (P1 — quebra ODA da bandeira).
- **Dashboard:** versão corrente por tabela, idade da última publicação, mapa de adoção de versão pelos terminais (via métricas do Muninn).

## 12. Critérios de Aceite

```gherkin
Cenário: Migração dos seeds v1 para o schema v2
  Dado as migrations Flyway aplicadas em um banco vazio
  Quando os seeds convertidos são executados
  Então emv_tags, mcc_codes, card_brands, card_bins, emv_aids e emv_capks contêm os dados do v1
    com os renames do mapa de-para (capk_index, sha1_checksum, product_type, ranges de 8 dígitos)
  E table_versions registra versão 1 e content_hash para cada tabela

Cenário: Duas redes com o mesmo AID e parâmetros diferentes
  Dado o mesmo AID nas redes A e B com limites de aproximação de 500 e 300 reais
  Quando um editor altera apenas o limite de A
  Então o limite e a versão de B permanecem iguais
  E o ETag de A nunca produz 304 na consulta de B
  E uma consulta sem rede nesse vínculo retorna 400

Cenário: Chaves com o mesmo RID e índice
  Dadas duas redes com CAPKs idênticas e cobertura completa para aproximação
  Quando o Muninn monta uma carga unificada com aglutinação
  Então há duas origens no Vanir e uma cópia no índice 00 do pacote
  E uma divergência de conteúdo impede compartilhar a chave
  E uma revogação invalida o conjunto afetado antes de outra venda

Cenário: Inicialização de terminal (Muninn)
  Dado um terminal sem tabelas locais
  Quando o SDK chama GET /api/v1/tables/version e baixa o manifesto, aids, capks, revoked e bins
  Então cada resposta traz ETag e content_hash consistentes com table_versions
  E o terminal valida o content_hash localmente e conclui a carga em menos de 10 segundos

Cenário: Terminal atualizado não rebaixa tabelas
  Dado um terminal com as versões correntes das tabelas
  Quando o SDK chama GET /api/v1/tables/aids com If-None-Match do ETag atual
  Então a resposta é 304 Not Modified

Cenário: Nova BIN range propaga ao cache do Huginn
  Dado o Huginn com bins:current apontando para a versão N no Dragonfly L2
  Quando o operador cadastra uma nova BIN range via POST /api/v1/tables/bins
  Então a versão de card_bins vira N+1 e MasterDataChanged é publicado com chave "card_bins"
  E o Huginn materializa bins:{N+1} e troca bins:current em menos de 30 segundos

Cenário: Rejeição de BIN range sobreposta
  Dado uma BIN range existente 40000000–40099999 para Visa
  Quando o operador tenta cadastrar a range 40050000–40060000
  Então a resposta é 422 BIN_RANGE_OVERLAP com a range conflitante no corpo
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
  E é rejeitada com 409 CAPK_INDEX_IMMUTABLE qualquer tentativa de alterar modulus/exponent do index 52

Cenário: Kafka indisponível não bloqueia a escrita de dados mestre
  Dado que o Kafka Global está indisponível
  Quando o operador cadastra uma nova BIN range com sucesso (201)
  Então o MasterDataChanged é gravado em kafka_fallback
  E o drainer o publica quando o Kafka retorna; o Huginn, ao consumi-lo, ignora versões que já aplicou

Cenário: Evento duplicado não causa reload duplo no Huginn
  Dado o Huginn já em bins:current = N+1
  Quando o mesmo MasterDataChanged (version N+1) é entregue novamente
  Então o Huginn descarta o evento (versão não é maior que a corrente)
  E nenhuma chamada extra a GET /tables/bins é feita
```

## 13. Plano de Entrega

| Fatia | Tamanho | Conteúdo | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1 — Schema + seeds** | M | Migrations das 6 tabelas, revogações por adquirente e `table_versions`; conversão dos seeds v1 (mapa §8.1); validação de integridade (FKs brand↔bin, checksums de CAPK, dedupe de tags) | SPEC-031 S1 entregue (Vanir com Flyway/PG) | Contagens e checksums v1↔v2 verificados por teste automatizado; `table_versions` populada (v1 por tabela) |
| **S2 — APIs de leitura** | M | `GET /tables/*` com ETag/`content_hash`; integração de referência com o fluxo de init do Muninn | S1 concluída | Todos os GETs com 200/304 testados; carga de terminal simulada < 10s; payload BINs < 2MB confirmado |
| **S3 — APIs de escrita + versionamento** | G | POST/PUT/DELETE com validações (overlap de BIN, imutabilidade de CAPK, checksum), auditoria, `MasterDataChanged` + fallback | S2 concluída; tópico `bifrost.masterdata.changes` disponível | Cenários 201/409/422 automatizados; escrita+versão+audit em TX única verificada; evento com envelope validado |
| **S4 — Cache L2 + expiração** | M | Consumer no Huginn (reload + swap de ponteiro `bins:current`), job de expiração de CAPK, alertas de expiração/drift | S3 em staging; Dragonfly disponível no Stamp de referência | Propagação < 30s medida; cenário de expiração automatizado; deduplicação por versão testada |
| **S5 — Processo operacional** | P | Runbook de rotação de CAPK e inclusão de BIN, permissões RBAC (`masterdata:editor/admin`), dashboard | S3/S4 concluídas; roles criadas no IdP | Runbook revisado por operações; dashboard publicado; dry-run de rotação de CAPK executado em staging |
| **S6 — Pinpad** | G | Montar o manifesto por vínculo, carregar e verificar o pinpad. Integrar GCX, GOX e FCX ao PDV | S2–S4, cliente e perfis de teste | [Ensaios do pinpad](pinpad-abecs.md) com contato, aproximação e interrupções, separados por modelo e firmware |

- **DoR global:** SPEC-031 entregue (Vanir com API/auditoria/Kafka); Dragonfly disponível no Stamp de referência.
- **DoD global:** cenários Gherkin automatizados; seeds v1 100% migrados com verificação de contagem/checksum; runbook operacional revisado; dashboard publicado.

## 14. Referências

- [Pinpad ABECS, documentação TEF e referências dos protocolos](../referencias/tef-pinpad/README.md)

- **Fontes v1:** `v1/Vanir/infra/db/seeds/001_emv_tags_seed.sql` … `006_emv_capks_seed.sql` (estrutura e amostras; fontes EMV Book 3/4, ISO 18245, ABECS, guias de teste Visa/Mastercard).
- **Documentos v2:** [`v2/services/vanir.md`](../../v2/services/vanir.md) (seção "Tabelas EMV (AID, CAPK, BIN)") · [`v2/services/muninn.md`](../../v2/services/muninn.md) (Carga de Tabelas EMV) · [`v2/services/huginn.md`](../../v2/services/huginn.md) (cache L2 de BINs) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- **Referências ISO:** [`v3/referencias/iso8583/`](../referencias/iso8583/).
