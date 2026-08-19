---
id: SPEC-044
title: "Gestão de Dialetos e Parâmetros de Adquirentes"
phase: 4
services: [vanir, huginn, b8583]
depends_on: [SPEC-012, SPEC-032, SPEC-040]
status: proposed
sources:
  - v1/Mimir/docs/ARCHITECTURE-OVERVIEW.md
  - v1/Mimir/docs/components/mimir-core.md
  - v1/Mimir/docs/components/mimir-api.md
  - v1/Mimir/docs/components/mimir-controller.md
v2_refs:
  - v2/services/huginn.md
  - v2/services/vanir.md
  - v2/services/svalinn.md
---

# SPEC-044 — Gestão de Dialetos e Parâmetros de Adquirentes

> **Aviso de escopo arquitetural:** esta spec **não ressuscita o serviço Mimir**. O v2 já absorveu no Vanir o acervo técnico do extinto Mimir (tabelas EMV: AIDs, CAPKs, BINs). O que ainda **não** foi absorvido é o **delta de governança**: hoje, adicionar ou alterar uma adquirente no Huginn (dialeto b8583, endpoints, pool, circuit breaker, comportamento sem X202) exige mudança de configuração estática e **deploy**. Esta spec transforma esse acervo de governança do Mimir (versionamento, staging/approval, rollback, auditoria, distribuição assinada) em **features do Vanir + Huginn + b8583** — adquirente passa a ser **dado**, não código.

## 1. Objetivo

Criar o **catálogo de adquirentes** no Vanir — dialeto b8583, versão ISO, endpoints TCP, parâmetros de pool e circuit breaker, timeouts e comportamento na ausência de X202 (auto-reversal vs auto-confirm) — com distribuição **assinada pelo Svalinn**, cache L2 (Dragonfly) no Huginn, invalidação via `MasterDataChanged`, versionamento com rollback e trilha de auditoria completa. Resultado: cadastrar ou reparametrizar uma adquirente **sem deploy** do Huginn.

## 2. Valor de Negócio

- **Problema:** os parâmetros por adquirente estão espalhados na documentação do Huginn como valores fixos (§3.10 pool, §3.11 circuit breaker, §3.1 timeout override, §2.1 nota sobre ausência de X202) sem uma fonte de verdade operável. Onboarding de nova adquirente ou ajuste de contrato vira release; um erro de parâmetro não tem rollback rastreável.
- **Beneficiários:** operação de pagamentos (onboarding de adquirente em horas), SRE (ajuste de pool/CB em incidente sem deploy), compliance (quem mudou o quê, quando, com qual aprovação), time do Huginn (elimina configuração estática por adquirente).
- **Métrica de sucesso:** nova adquirente (ou novo dialeto de uma existente) ativada em ambiente sem nenhum deploy do Huginn; rollback de versão de parâmetros efetivo em < 60s em todas as Cells; 100% das alterações com trilha de auditoria e assinatura válida.

## 3. Escopo

- **Catálogo de adquirentes no Vanir** (source of truth, PostgreSQL Global), por adquirente:
  - **Protocolo:** `dialect_id` (dialeto b8583 — ex.: `cielo-1987`, `simulador-1993`), `iso_version` (1987/1993/2021), template de mapeamento de campos privados (DE48/60/61/62/63) referenciando o dialeto empacotado na b8583 (SPEC-012);
  - **Conectividade:** endpoints primário/secundário (host, porta, TLS, SNI), `socket_timeout_override` por cenário (card-present/CNP/transit);
  - **Pool TCP:** `min_idle`, `max_active`, `max_wait`, `idle_timeout`, `validation_interval` (defaults da §3.10 do Huginn);
  - **Circuit breaker/bulkhead:** thresholds Resilience4j (§3.11) por adquirente;
  - **Comportamento transacional:** `on_missing_x202` = `AUTO_REVERSAL` | `AUTO_CONFIRM` (nota da §2.1 — consumido pela reconciliação e pelo alerta de `ConfirmationFailed`), `x202_deadline_seconds`, `supports_preauth` (SPEC-041), `fallback_acquirer`;
  - **Ciclo de vida:** `DRAFT → STAGED → ACTIVE → SUSPENDED → RETIRED` (herdando o ciclo de mandates do Mimir: mudança de alto impacto exige aprovação manual antes de `ACTIVE`).
- **Versionamento e rollback:** cada publicação gera `acquirer_config_version` imutável (semver + hash); rollback = republicação de versão anterior (nova versão apontando para conteúdo antigo), nunca edição in-place.
- **Distribuição assinada:** Svalinn assina o pacote de configuração (ES256, mesma cadeia das Routing Rules — SPEC-032); Huginn rejeita pacote com assinatura inválida.
- **Consumo no Huginn:** cache L2 Dragonfly (`txn:acq:{version}` / `txn:acq:current`), invalidação via `MasterDataChanged`; **hot reload seguro**: novo pool criado com a nova configuração e aquecido (warmup + X800) antes de drenar o antigo; circuit breaker preservando estado quando apenas parâmetros não estruturais mudam.
- **Trilha de auditoria** no Vanir (padrão herdado do Mimir): ator, ação, diff de campos, justificativa, aprovadores.
- Validação e2e contra o simulador (SPEC-040): trocar dialeto/parâmetros do adquirente `SIMULADOR` em runtime e provar o comportamento.

## 4. Fora de Escopo

- Tabelas EMV (AIDs/CAPKs/BINs) — já absorvidas pelo Vanir no v2 (nada muda aqui).
- Ingestão automática de arquivos de bandeira (ETL do `mimir-controller`) — se necessária, será spec própria da fase de dados; aqui o cadastro é operacional/manual via API.
- Criação de novos dialetos na b8583 (empacotamento/testes do dialeto em si é SPEC-012 e sucessoras); esta spec só **seleciona e parametriza** dialetos existentes.
- Acquirer Cost Table e Routing Rules — já cobertas pelo v2 (§2.4 do Huginn); esta spec não as altera, apenas convive com a mesma cadeia de distribuição.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-012 | Dialetos b8583 registráveis por identificador (`dialect_id`) e carregáveis por configuração |
| Spec | SPEC-032 | Cadeia de assinatura de artefatos do Svalinn (ES256) reutilizada para o pacote de adquirente |
| Spec | SPEC-040 | Ambiente de prova: alterar parâmetros do `SIMULADOR` em runtime e validar via suíte e2e |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Source of truth + API + eventos `MasterDataChanged` |
| Serviço/Infra v2 | Kafka Global (KRaft) / Dragonfly L2 | Distribuição e cache dos pacotes nas Cells |

## 6. Arquitetura e Design

```mermaid
sequenceDiagram
    participant Op as Operador (backoffice)
    participant Vanir as Vanir (catálogo)
    participant Sval as Svalinn (ES256)
    participant Kafka as Kafka Global
    participant Hug as Huginn (Cell)
    participant L2 as Dragonfly L2

    Op->>Vanir: PUT /api/v1/acquirers/CIELO (nova versão DRAFT)
    Op->>Vanir: POST .../versions/{v}/stage → STAGED
    Op->>Vanir: POST .../versions/{v}/approve (2º aprovador)
    Vanir->>Sval: assina pacote (hash + ES256)
    Sval-->>Vanir: signature
    Vanir->>Kafka: MasterDataChanged {type: acquirer_config, acquirer, version}
    Kafka->>Hug: consume → DEL txn:acq:current
    Hug->>L2: miss → carrega pacote (Vanir/PG) + verifica assinatura
    Note over Hug: hot reload: novo pool warmup (X800)<br/>antes de drenar o pool antigo
    Hug->>Vanir: ack de versão aplicada (telemetria)
```

Decisões de design:

- **Vanir é o dono, Huginn é consumidor puro:** mesmo padrão de BINs/Routing Rules/Cost Table — nenhum canal novo de distribuição.
- **Configuração estrutural vs operacional:** mudanças estruturais (dialeto, endpoint, versão ISO) forçam recriação do pool com warmup; mudanças operacionais (thresholds de CB, `max_active`) aplicam in-place. O pacote declara a categoria de cada campo.
- **Fail-safe:** se o pacote novo falhar validação (assinatura, schema, dialeto inexistente na b8583 embarcada), o Huginn mantém a versão corrente e emite alerta — nunca fica sem configuração.
- **Herança do Mimir:** ciclo `STAGED → APPROVED` para alto impacto, auditoria por evento com justificativa, e distribuição assinada (o Mimir assinava pacotes de tabelas; aqui a mesma disciplina se aplica ao pacote de adquirente).

## 7. Contratos

- **REST (Vanir):**

| Endpoint | Método | Descrição |
| :-- | :-- | :-- |
| `/api/v1/acquirers` | GET/POST | Lista/cria adquirentes do catálogo |
| `/api/v1/acquirers/{id}` | GET/PUT | Consulta/edita (gera versão DRAFT) |
| `/api/v1/acquirers/{id}/versions` | GET | Histórico de versões (semver, hash, assinatura, status) |
| `/api/v1/acquirers/{id}/versions/{v}/stage` | POST | DRAFT → STAGED (validação de schema + dry-run de dialeto) |
| `/api/v1/acquirers/{id}/versions/{v}/approve` | POST | STAGED → ACTIVE (exige aprovador distinto do autor) |
| `/api/v1/acquirers/{id}/rollback` | POST | Republica versão anterior como nova versão ACTIVE |
| `/api/v1/acquirers/{id}/audit` | GET | Trilha de auditoria (ator, diff, justificativa, aprovadores) |

- **Eventos Kafka:** `MasterDataChanged` no tópico `bifrost.masterdata.changes` com `entity_type: acquirer_config`, `acquirer_id`, `version`, `content_hash` (key = `acquirer_id`). Huginn publica telemetria de aplicação (`acquirer_config_applied`) via métrica/log — sem tópico novo.
- **ISO 8583:** nenhum MTI novo. O pacote determina como os MTIs existentes são serializados: versão ISO (X-notation → 0xxx/1xxx/xxx), templates de campos privados por dialeto (ver [referências ISO](../referencias/iso8583/) e [dialeto Cielo](../referencias/dialeto-cielo/cielo-matriz-mensagens.md) como primeiro dialeto real candidato ao catálogo).

## 8. Modelo de Dados

Vanir (PostgreSQL Global):

```sql
CREATE TABLE acquirers (
    acquirer_id     VARCHAR(20) PRIMARY KEY,
    display_name    VARCHAR(60) NOT NULL,
    status          VARCHAR(12) NOT NULL,      -- DRAFT|STAGED|ACTIVE|SUSPENDED|RETIRED
    current_version VARCHAR(20),               -- semver da versão ACTIVE
    created_at      TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE acquirer_config_versions (
    acquirer_id     VARCHAR(20) NOT NULL REFERENCES acquirers,
    version         VARCHAR(20) NOT NULL,      -- semver
    config          JSONB NOT NULL,            -- dialeto, endpoints, pool, CB, timeouts, on_missing_x202...
    content_hash    VARCHAR(64) NOT NULL,      -- SHA-256 do config canônico
    signature       TEXT NOT NULL,             -- ES256 (Svalinn)
    status          VARCHAR(12) NOT NULL,      -- DRAFT|STAGED|ACTIVE|SUPERSEDED|ROLLED_BACK
    created_by      VARCHAR(120) NOT NULL,
    approved_by     VARCHAR(120),
    justification   TEXT,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (acquirer_id, version)
);
-- Versões são imutáveis após STAGED (trigger bloqueia UPDATE em config/hash/signature).
```

Auditoria no padrão de master data do Vanir (append-only). No Huginn, nada persiste além do cache L2 — a Cell consulta o PG local apenas como réplica do contexto já distribuído.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- Propagação de nova versão (approve → aplicada em todas as Cells do Stamp) em **< 60s** (p95).
- Hot reload sem perda: zero transações falhas atribuíveis à troca de pool (drenagem do pool antigo espera transações in-flight, teto de 30s).
- Verificação de assinatura fora do hot path (na carga do pacote), custo zero por transação.

## 10. Segurança

- **Cadeia de confiança:** pacote assinado ES256 pelo Svalinn (SPEC-032); Huginn com pacote inválido mantém versão anterior e alerta — mitiga adulteração de endpoint (redirecionar tráfego financeiro para host malicioso é o risco número um deste catálogo; referenciar modelo de ameaças da SPEC-004).
- **Segregação de funções:** autor ≠ aprovador (herdado da matriz de autorização do Mimir); alteração de endpoint/dialeto sempre é "alto impacto" (exige STAGED + aprovação).
- Credenciais/certificados TLS de conexão com adquirente **não** ficam no pacote: apenas referências a segredos no Vault (Svalinn emite os certs `ACQUIRER_CLIENT`).
- LGPD/PCI: o pacote não contém dado pessoal nem de cartão.

## 11. Observabilidade

- Métricas: `vanir_acquirer_config_versions_total{acquirer, status}`, `huginn_acquirer_config_version{acquirer}` (gauge com versão aplicada — divergência entre pods > 5 min → alerta P1), `huginn_acquirer_config_reject_total{reason}` (assinatura/schema — sempre P1), `huginn_acquirer_pool_reload_total{acquirer, result}`, `huginn_acquirer_pool_reload_duration_seconds`.
- Logs de auditoria do Vanir com diff estruturado; trace da propagação (approve → Kafka → aplicação) correlacionado por `content_hash`.
- Dashboard "Catálogo de Adquirentes": versão ativa por Cell, drift, últimas alterações e aprovadores.

## 12. Critérios de Aceite

```gherkin
Cenário: Nova adquirente sem deploy
  Dado o catálogo sem a adquirente "NOVA_ADQ"
  Quando cadastro "NOVA_ADQ" com dialeto "simulador-1993", endpoints e parâmetros de pool
  E a versão é staged, aprovada por um segundo operador e assinada pelo Svalinn
  Então o Huginn cria e aquece o pool da nova adquirente em todas as Cells
  E uma Routing Rule apontando para "NOVA_ADQ" passa a rotear transações com sucesso
  E nenhum deploy do Huginn ocorreu

Cenário: Troca de dialeto em runtime validada no simulador
  Dado o adquirente SIMULADOR ativo com dialeto ISO 1993
  Quando publico uma versão com dialeto ISO 1987 e ela é aprovada
  Então após a invalidação via MasterDataChanged o Huginn passa a enviar 0200 em vez de 1200
  E a suíte da SPEC-040 permanece verde na variante 1987

Cenário: Pacote com assinatura inválida é rejeitado
  Dado uma versão de configuração cujo conteúdo foi adulterado após a assinatura
  Quando o Huginn tenta carregar o pacote
  Então o pacote é rejeitado e a versão anterior permanece ativa
  E a métrica huginn_acquirer_config_reject_total{reason="signature"} é incrementada com alerta P1

Cenário: Rollback de parâmetros
  Dado a versão 1.4.0 ativa causando esgotamento de pool (max_active mal dimensionado)
  Quando executo POST /api/v1/acquirers/CIELO/rollback para a versão 1.3.0
  Então uma nova versão com o conteúdo de 1.3.0 é assinada e propagada
  E todas as Cells reportam a versão de rollback aplicada em menos de 60 segundos

Cenário: Comportamento sem X202 configurado por adquirente
  Dado um adquirente com on_missing_x202 = AUTO_REVERSAL
  Quando uma X202 excede o x202_deadline_seconds após esgotar os retries
  Então o evento ConfirmationFailed é publicado classificado como "auto_reversal_expected"
  E a reconciliação trata a transação como desfeita pela adquirente

Cenário: Hot reload sem derrubar transações em voo
  Dado 50 transações em andamento na adquirente SIMULADOR
  Quando uma versão com novos parâmetros de pool é aplicada
  Então as transações em voo completam no pool antigo
  E as novas transações usam o pool novo já aquecido via X800
  E nenhuma transação falha por causa da troca
```

## 13. Plano de Entrega

- **Fatia 1:** modelo de dados + API CRUD/versões no Vanir + trilha de auditoria (sem distribuição).
- **Fatia 2:** assinatura via Svalinn + evento `MasterDataChanged` + carga/verificação no Huginn (cache L2, fail-safe).
- **Fatia 3:** hot reload de pool/circuit breaker (estrutural vs operacional) + telemetria de versão por Cell.
- **Fatia 4:** ciclo STAGED/approve com segregação de funções + rollback + `on_missing_x202` integrado à reconciliação.
- **Fatia 5:** prova e2e com o simulador (troca de dialeto 1993↔1987 em runtime) integrada ao pipeline da SPEC-040; migração da configuração estática atual do Huginn para o catálogo.
- **DoR:** SPEC-012 (dialetos por id) e SPEC-032 (assinatura) entregues; SPEC-040 no CI; schema do pacote de configuração revisado com o time do Huginn.
- **DoD:** cenários da seção 12 verdes; configuração estática de adquirente removida do Huginn; runbook de onboarding de adquirente publicado; docs Vanir/Huginn atualizados.

## 14. Referências

- Fontes legadas transformadas: [`v1/Mimir/docs/ARCHITECTURE-OVERVIEW.md`](../../v1/Mimir/docs/ARCHITECTURE-OVERVIEW.md) (ciclo de mandates STAGED→APPROVED→APPLIED, auditoria, distribuição assinada, matriz de autorização), [`v1/Mimir/docs/components/mimir-core.md`](../../v1/Mimir/docs/components/mimir-core.md) (herança de configuração e versionamento), [`v1/Mimir/docs/components/mimir-api.md`](../../v1/Mimir/docs/components/mimir-api.md) (distribuição por versão/delta), [`v1/Mimir/docs/components/mimir-controller.md`](../../v1/Mimir/docs/components/mimir-controller.md) (idempotência de ingestão, segredos no Vault).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (§2.1 nota sobre ausência de X202, §3.1 timeout override, §3.10 pool, §3.11 circuit breaker, §3.12 cache L2), [`v2/services/vanir.md`](../../v2/services/vanir.md) (padrão de master data + `MasterDataChanged`), [`v2/services/svalinn.md`](../../v2/services/svalinn.md) (assinatura de artefatos ES256), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Referências v3: [`v3/referencias/dialeto-cielo/`](../referencias/dialeto-cielo/) (primeiro dialeto real candidato), [`v3/referencias/iso8583/`](../referencias/iso8583/).
