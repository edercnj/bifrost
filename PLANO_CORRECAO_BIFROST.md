# Plano de Correcao da Documentacao Bifrost

**Versao:** 2.0.0
**Data:** 17 de Fevereiro de 2026
**Status:** Em Revisao
**Escopo:** Exclusivamente documentacao — sem codigo-fonte
**Base:** `.claude/` do authorizer-simulator como estrutura canonica

---

## Indice

1. [Contexto e Principios](#1-contexto-e-principios)
2. [Inventario de Artefatos a Criar](#2-inventario-de-artefatos-a-criar)
3. [ONDA 0 — Correcoes Imediatas (Quick Fixes)](#3-onda-0--correcoes-imediatas-quick-fixes)
4. [ONDA 1 — ADRs Fundacionais](#4-onda-1--adrs-fundacionais)
5. [ONDA 2 — Specs de API (Contratos)](#5-onda-2--specs-de-api-contratos)
6. [ONDA 3 — Historias de Fundacao por Modulo](#6-onda-3--historias-de-fundacao-por-modulo)
7. [ONDA 4 — Evolucao do .claude (Rules, Skills, Agents)](#7-onda-4--evolucao-do-claude-rules-skills-agents)
8. [ONDA 5 — Consistencia Cross-Cutting](#8-onda-5--consistencia-cross-cutting)
9. [ONDA 6 — Validacao Final](#9-onda-6--validacao-final)
10. [Mapa de Dependencias entre Ondas](#10-mapa-de-dependencias-entre-ondas)
11. [Checklist Master](#11-checklist-master)

---

## 1. Contexto e Principios

### 1.1 O que este plano NAO e

Este projeto e exclusivamente de documentacao. Nao ha codigo para escrever. Os entregaveis sao: ADRs, Historias (Epicos + Stories), especificacoes de API (OpenAPI/AsyncAPI/Protobuf), Rules, Skills e Agents. Tudo em Markdown, YAML ou JSON.

### 1.2 A Pasta `.claude/` como Base Canonica

O projeto ja possui uma pasta `.claude/` madura, herdada do projeto `authorizer-simulator` (Java 21 + Quarkus + ISO 8583). Esta pasta contem:

- **16 Rules** em `.claude/rules/` (01-project ate 23-kubernetes)
- **17 Skills** em `.claude/skills/` (feature-lifecycle, java-impl, iso8583-domain, etc.)
- **13 Agents** em `.claude/agents/` (architect, java-developer, tech-lead, etc.)
- **`settings.local.json`** com permissoes de CLI

Alem disso, existem 3 outras pastas com conteudo complementar:

- **`.agents/`** — Estrutura antiga com 7 personas e 16 skills (menos madura)
- **`.prompts/`** — 10 prompts JSON para validacao arquitetural
- **`.templates/`** — 7 Golden Templates (Go, K8s, Terraform, API, Messaging, Observability, IaC)

**Decisão: `.claude/` é a base canônica.** Todo o conteúdo de `.agents/`, `.prompts/` e `.templates/` será avaliado para incorporação, migração ou deprecação em favor da estrutura `.claude/`. **A stack Java 21 + Quarkus será mantida como padrão para todos os serviços, exceto K8s Operators.**

### 1.3 Principios do Plano

- **`.claude/` como single source of truth para tooling de IA**: Rules, Skills, Agents, Settings vivem em `.claude/`.
- **ADRs como decisoes formais**: Toda decisao arquitetural que resolve uma ambiguidade ou inconsistencia DEVE virar ADR. Formato: `ADR-<COMPONENTE>-<NN>.md`.
- **Historias como especificacao tecnica**: As historias de fundacao contam a arquitetura. Formato: Epico (Source of Truth) + N Stories com Gherkin, Data Contracts e diagramas Mermaid.
- **Rules como guardrails de IA**: Regras que os agentes devem seguir ao gerar/validar documentacao ou codigo futuro. Ficam em `.claude/rules/`.
- **Skills como automacoes**: Slash-commands para tarefas recorrentes. Ficam em `.claude/skills/`.
- **Agents como especialistas**: Personas com instrucoes de modelo e foco. Ficam em `.claude/agents/`.
- **Prompts mantidos em `.prompts/`**: Prompts JSON para validacao arquitetural continuam nessa pasta (sao inputs, nao tooling).
- **Templates mantidos em `.templates/`**: Golden Templates sao referencia, nao tooling ativo.

### 1.4 Convencoes de Nomeacao

| Artefato        | Padrao                       | Local                                       |
| :-------------- | :--------------------------- | :------------------------------------------ |
| ADR             | `ADR-<COMPONENTE>-<NN>.md`   | `<Componente>/docs/adrs/`                   |
| Epico           | `<PREFIX>-<NNN>.md`          | `<Componente>/docs/stories/<PREFIX>-<NNN>/` |
| Historia        | `STORY-<NNN>.md`             | `<Componente>/docs/stories/<PREFIX>-<NNN>/` |
| Rule            | `<NN>-<nome-kebab>.md`       | `.claude/rules/`                            |
| Skill           | `<nome-kebab>/SKILL.md`      | `.claude/skills/`                           |
| Agent           | `<nome-kebab>.md`            | `.claude/agents/`                           |
| Prompt          | `<categoria>-<funcao>.json`  | `.prompts/<categoria>/`                     |
| Golden Template | `golden-template-<nome>.md`  | `.templates/`                               |
| OpenAPI         | `<componente>-openapi.yaml`  | `<Componente>/docs/spec/api/Rest/`          |
| AsyncAPI        | `<componente>-asyncapi.yaml` | `<Componente>/docs/spec/api/RabbitMQ/`      |
| Protobuf        | `<componente>.proto`         | `<Componente>/docs/spec/api/gRPC/`          |

### 1.5 Reconciliação `.claude/` vs `.agents/`

| Elemento `.agents/`                 | Ação                                             | Destino `.claude/`                                                                   |
| :---------------------------------- | :----------------------------------------------- | :----------------------------------------------------------------------------------- |
| `personas/architect-bifrost.md`     | MIGRAR e enriquecer                              | `.claude/agents/architect.md` (manter Java/Quarkus, adicionar Cellular Arch)         |
| `personas/backend-go-bifrost.md`    | MIGRAR (Domínio)                                 | `.claude/agents/java-developer.md` (extrair conhecimento de domínio Bifrost)         |
| `personas/backend-go-bifrost.md`    | MIGRAR (K8s Patterns)                            | `.claude/agents/k8s-operator-developer.md` (novo agent Go específico para Operators) |
| `personas/database-bifrost.md`      | MIGRAR                                           | `.claude/agents/database-engineer.md` (enriquecer com YugabyteDB/immuDB)             |
| `personas/devops-bifrost.md`        | MIGRAR                                           | `.claude/agents/devops-engineer.md` (enriquecer com Kustomize)                       |
| `personas/observability-bifrost.md` | MIGRAR                                           | `.claude/agents/observability-engineer.md` (enriquecer)                              |
| `personas/security-bifrost.md`      | MIGRAR                                           | `.claude/agents/security-reviewer.md` (enriquecer com mTLS/Vault)                    |
| `personas/tests-bifrost.md`         | MIGRAR                                           | `.claude/agents/qa-reviewer.md` (enriquecer)                                         |
| `skills/feature_lifecycle.md`       | JÁ EXISTE em `.claude/skills/feature-lifecycle/` | Manter e Enriquecer em `.claude/`                                                    |
| `skills/code-review.md`             | ABSORVER no feature-lifecycle                    | Não criar separado                                                                   |
| `skills/implement-feature.md`       | JÁ EXISTE em `.claude/skills/java-impl/`         | Manter e Enriquecer em `.claude/`                                                    |
| `skills/design-database.md`         | JÁ EXISTE em `.claude/skills/database/`          | Manter e Enriquecer em `.claude/`                                                    |
| `skills/execute-tests.md`           | JÁ EXISTE em `.claude/skills/java-test/`         | Manter e Enriquecer em `.claude/`                                                    |
| `skills/setup-monitoring.md`        | JÁ EXISTE em `.claude/skills/observability/`     | Manter e Enriquecer em `.claude/`                                                    |
| `skills/deploy-feature.md`          | NOVO, útil                                       | Criar em `.claude/skills/deploy-feature/`                                            |
| `skills/debug-bug.md`               | JÁ EXISTE em `.claude/skills/java-debug/`        | Manter em `.claude/`                                                                 |
| Demais skills `.agents/`            | AVALIAR individualmente                          | Migrar ou deprecar                                                                   |

**Após migração completa:** A pasta `.agents/` será mantida temporariamente com um `DEPRECATED.md` apontando para `.claude/`. Remoção final quando todos os prompts e workflows forem atualizados.

---

## 2. Inventario de Artefatos a Criar

### 2.1 Resumo Quantitativo

| Tipo                                 | Quantidade                          | Prioridade |
| :----------------------------------- | :---------------------------------- | :--------- |
| ADRs Fundacionais                    | 22                                  | CRITICA    |
| Specs de API (OpenAPI)               | 11                                  | CRITICA    |
| Specs de API (AsyncAPI)              | 11                                  | CRITICA    |
| Specs de API (Protobuf)              | 6                                   | ALTA       |
| Epicos de Fundacao                   | 11                                  | CRITICA    |
| Historias de Fundacao                | ~66-88 (6-8 por modulo)             | ALTA       |
| Rules (adaptar existentes)           | 16 → 21 (5 novas)                   | ALTA       |
| Rules (remover/deprecar)             | **0** (Java mantido)                | N/A        |
| Skills (expandir existentes)         | 17 → 20+ (Java mantido e expandido) | ALTA       |
| Skills (novas)                       | 5 (K8s Operator, etc.)              | ALTA       |
| Agents (enriquecer existentes)       | 13 → 15 (Java mantido)              | ALTA       |
| Agents (novos)                       | 4 + `k8s-operator-developer`        | ALTA       |
| Correções de docs existentes         | ~30                                 | CRÍTICA    |
| Migrações de `.agents/` → `.claude/` | ~20                                 | MÉDIA      |
| settings.local.json atualizado       | 1                                   | ALTA       |

### 2.2 ADRs Necessárias (Lista Completa)

Cada ADR segue o formato: Contexto, Decisão, Consequências, Status, Referências.

#### ADRs Transversais (Bifrost Global)

| ID            | Título                                                           | Motivo                                                             |
| :------------ | :--------------------------------------------------------------- | :----------------------------------------------------------------- |
| `ADR-BIF-001` | Arquitetura Celular como modelo de isolamento                    | Decisão fundacional não formalizada como ADR                       |
| `ADR-BIF-002` | Edge-First com CSLB no SDK (Muninn)                              | Decisão de eliminar balanceadores centrais                         |
| `ADR-BIF-003` | mTLS Universal via Svalinn como única identidade                 | Decisão de PKI única para todo o ecossistema                       |
| `ADR-BIF-004` | Yggdrasil Sidecar como único ponto de acesso a dados             | Decisão de Data Mesh via sidecar injection                         |
| `ADR-BIF-005` | Event Sourcing + immuDB para auditoria imutável                  | Decisão de journal append-only                                     |
| `ADR-BIF-006` | Stand-in Processing (SiP) como modo de sobrevivência             | Definir semântica única de SiP (hoje há 3 definições conflitantes) |
| `ADR-BIF-007` | RabbitMQ como backbone de mensageria inter-componentes           | Decisão de messaging não formalizada                               |
| `ADR-BIF-008` | Java 21 + Quarkus como linguagem principal (Exceções: Go/Python) | Justificar Java para serviços, Go para Operators, Python para ETL  |
| `ADR-BIF-009` | MinIO como object storage para topology maps e CRLs              | Decisão de storage não formalizada; inclui mitigação de SPOF       |
| `ADR-BIF-010` | Padrão de timeouts end-to-end da plataforma                      | Resolver contradições (Muninn 3s vs 10s, etc.)                     |

#### ADRs por Componente

| ID            | Titulo                                                         | Motivo                                          |
| :------------ | :------------------------------------------------------------- | :---------------------------------------------- |
| `ADR-SVA-001` | CAs intermediarias por regiao vs CA unica global               | Resolver SPOT de Svalinn                        |
| `ADR-SVA-002` | CRL Distribution: Controller vs Distributor (unificacao)       | Resolver ambiguidade de nomes/responsabilidades |
| `ADR-SVA-003` | OPA como Policy Engine: modo de falha e deployment             | OPA port/timeout/fail-mode indefinidos          |
| `ADR-YGG-001` | Write Path: Sidecar -> YugabyteDB vs Sidecar -> immuDB         | Resolver contradicao sobre rota de escrita      |
| `ADR-YGG-002` | Streamer: promover de Draft para Final ou remover              | Sidecar (Final) depende de Streamer (Draft)     |
| `ADR-YGG-003` | Nomenclatura Block vs MicroBlock                               | Padronizar terminologia                         |
| `ADR-HEI-001` | Heimdall: TTL de CDN vs Freshness SLO (60s vs 5min)            | Resolver inconsistencia                         |
| `ADR-HEI-002` | P2P Gossip: incluir ou remover do state machine                | Marcado como "Futuro" mas esta no diagrama      |
| `ADR-MUN-001` | Panic Mode: recovery automatico vs reinstalacao                | Definir estrategia de recovery                  |
| `ADR-MUN-002` | Blind Reversal: assinatura digital vs hash simples             | Resolver risco de falsificacao                  |
| `ADR-SIN-001` | Sindri CRDs: dominio canonico (sindri.bifrost.io vs sindri.io) | Resolver inconsistencia de dominio              |
| `ADR-VAN-001` | Vanir: SPOF em writes — aceitar ou implementar failover        | Decisao explicita sobre trade-off               |

---

## 3. ONDA 0 — Correcoes Imediatas (Quick Fixes)

**Duracao estimada:** 1-2 dias
**Pre-requisito:** Nenhum
**Executor:** Qualquer pessoa com acesso ao repo

Estas sao correcoes triviais que devem ser feitas ANTES de qualquer outra onda.

### TASK-000-01: Atualizar README.md

**Arquivo:** `/README.md`
**Acao:** Incluir Forseti e Mimir na tabela de componentes (linhas 26-36).

Adicionar:

```markdown
| `Forseti/` | Settlement | Motor de liquidacao financeira (clearing, settlement, antecipacao). |
| `Mimir/` | Protocol | Centro de protocolo de pagamento (tabelas EMV, BIN, parametros de bandeira). |
```

### TASK-000-02: Corrigir versao do Sindri

**Arquivo:** `Sindri/docs/ARCHITECTURE-OVERVIEW.md`
**Acao:** Alinhar versao do cabecalho YAML com historico de versoes. Se a versao atual e v3.0.0, documentar a evolucao desde v2.3.0.

### TASK-000-03: Padronizar nomes de specs vazias

**Arquivos afetados:** Todos os modulos com `default-openapi.yaml` e `default-asyncapi.yaml`
**Acao:** Renomear para `<componente>-openapi.yaml` e `<componente>-asyncapi.yaml`.

Modulos a renomear:

- `Bifrost/docs/spec/api/Rest/default-openapi.yaml` -> `bifrost-openapi.yaml`
- `Bifrost/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `bifrost-asyncapi.yaml`
- `Brokkr/docs/spec/api/Rest/default-openapi.yaml` -> `brokkr-openapi.yaml`
- `Brokkr/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `brokkr-asyncapi.yaml`
- `Forseti/docs/spec/api/Rest/default-openapi.yaml` -> `forseti-openapi.yaml`
- `Forseti/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `forseti-asyncapi.yaml`
- `Heimdall/docs/spec/api/Rest/default-openapi.yaml` -> `heimdall-openapi.yaml`
- `Heimdall/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `heimdall-asyncapi.yaml`
- `Huginn/docs/spec/api/Rest/default-openapi.yaml` -> `huginn-openapi.yaml`
- `Huginn/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `huginn-asyncapi.yaml`
- `Mimir/docs/spec/api/Rest/default-openapi.yaml` -> `mimir-openapi.yaml`
- `Mimir/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `mimir-asyncapi.yaml`
- `Muninn/docs/spec/api/Rest/default-openapi.yaml` -> `muninn-openapi.yaml`
- `Muninn/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `muninn-asyncapi.yaml`
- `Sindri/docs/spec/api/Rest/default-openapi.yaml` -> `sindri-openapi.yaml`
- `Sindri/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `sindri-asyncapi.yaml`
- `Yggdrasil/docs/spec/api/Rest/default-openapi.yaml` -> `yggdrasil-openapi.yaml`
- `Yggdrasil/docs/spec/api/RabbitMQ/default-asyncapi.yaml` -> `yggdrasil-asyncapi.yaml`

### TASK-000-04: Criar diretorios de ADRs

**Acao:** Criar `docs/adrs/` em cada componente que ainda nao tem:

```
Bifrost/docs/adrs/
Brokkr/docs/adrs/
Forseti/docs/adrs/
Heimdall/docs/adrs/
Huginn/docs/adrs/
Mimir/docs/adrs/
Muninn/docs/adrs/
Sindri/docs/adrs/
Svalinn/docs/adrs/
Vanir/docs/adrs/
Yggdrasil/docs/adrs/
```

### TASK-000-05: Criar diretorio de stories por modulo

**Acao:** Criar `docs/stories/` em cada componente que ainda nao tem:

```
Brokkr/docs/stories/
Forseti/docs/stories/
Heimdall/docs/stories/
Huginn/docs/stories/
Mimir/docs/stories/
Muninn/docs/stories/
Sindri/docs/stories/
Svalinn/docs/stories/
Vanir/docs/stories/
Yggdrasil/docs/stories/
```

### TASK-000-06: Marcar `.agents/` como DEPRECATED

**Acao:** Criar `.agents/DEPRECATED.md` com conteudo:

```markdown
# DEPRECATED

Esta pasta foi substituida por `.claude/` como estrutura canonica para tooling de IA.

- **Rules** → `.claude/rules/`
- **Skills** → `.claude/skills/`
- **Agents** → `.claude/agents/`

Personas desta pasta foram migradas para `.claude/agents/`.
Skills desta pasta foram absorvidas pelas skills em `.claude/skills/`.

Esta pasta sera removida apos migracao completa.
```

---

## 4. ONDA 1 — ADRs Fundacionais

**Duracao estimada:** 1-2 semanas
**Pre-requisito:** ONDA 0 completa
**Executor:** Agent `architect.md` + validacao humana

### Estrategia

As ADRs devem ser escritas na seguinte ordem, pois algumas dependem de decisoes anteriores:

**Lote 1 (sem dependencias):**

- `ADR-BIF-001` (Arquitetura Celular)
- `ADR-BIF-003` (mTLS Universal via Svalinn)
- `ADR-BIF-007` (RabbitMQ como backbone)
- `ADR-BIF-008` (Go como linguagem principal)
- `ADR-BIF-009` (MinIO como object storage)

**Lote 2 (depende do Lote 1):**

- `ADR-BIF-002` (Edge-First CSLB) — depende de ADR-BIF-001
- `ADR-BIF-004` (Yggdrasil Sidecar) — depende de ADR-BIF-001
- `ADR-BIF-005` (Event Sourcing + immuDB) — depende de ADR-BIF-004
- `ADR-BIF-006` (SiP semantica unica) — depende de ADR-BIF-001 e ADR-BIF-004
- `ADR-BIF-010` (Timeouts end-to-end) — depende de ADR-BIF-002

**Lote 3 (ADRs de componente, dependem dos Lotes 1-2):**

- `ADR-SVA-001`, `ADR-SVA-002`, `ADR-SVA-003` — dependem de ADR-BIF-003
- `ADR-YGG-001`, `ADR-YGG-002`, `ADR-YGG-003` — dependem de ADR-BIF-004 e ADR-BIF-005
- `ADR-HEI-001`, `ADR-HEI-002` — dependem de ADR-BIF-002 e ADR-BIF-009
- `ADR-MUN-001`, `ADR-MUN-002` — dependem de ADR-BIF-002 e ADR-BIF-006
- `ADR-SIN-001` — independente (naming)
- `ADR-VAN-001` — independente (trade-off)

### Formato de cada ADR

Seguir exatamente o padrao do prompt `architecture-adr-validator.json`:

```markdown
# ADR-<COMPONENTE>-<NN>: <Titulo>

**Status:** Accepted | Proposed | Deprecated | Superseded
**Data:** YYYY-MM-DD
**Autor:** <Nome>
**Deciders:** <Lista>

## Contexto

[Descricao do problema ou situacao que requer decisao]

## Decisao

[O que foi decidido e por que]

## Consequencias

### Positivas

- [Consequencia positiva 1]

### Negativas

- [Consequencia negativa 1]

### Riscos

- [Risco residual 1]

## Alternativas Consideradas

### Alternativa 1: [Nome]

- Pros: ...
- Contras: ...

## Referencias

- [Link para doc de arquitetura relevante]
- [Link para outra ADR relacionada]
```

### Detalhamento de cada ADR

#### ADR-BIF-001: Arquitetura Celular como modelo de isolamento

**Contexto a documentar:** O ARCHITECTURE-OVERVIEW.md descreve Cells, Stamps e Regions mas a decisao de usar arquitetura celular (vs microservices tradicionais, vs service mesh padrao) nunca foi formalizada. Documentar: por que Cells? Por que isolamento por tenant? Por que nao usar apenas namespaces K8s?

**Decisao esperada:** Cada Cell e uma unidade autonoma de compute+data com blast radius limitado. Stamps sao clusters fisicos. Regions sao dominios de compliance.

**Alternativas a documentar:** Namespace-per-tenant, Cluster-per-tenant, Shared-nothing puro.

**Fonte de dados:** `Bifrost/docs/ARCHITECTURE-OVERVIEW.md` (secoes sobre Cell, Stamp, Region), `Brokkr/docs/ARCHITECTURE-OVERVIEW.md` (como Cells sao criadas).

---

#### ADR-BIF-006: Stand-in Processing (SiP) — semantica unica

**Contexto a documentar:** SiP e usado com 3 significados diferentes nos docs: (1) modo offline do Muninn SDK, (2) modo de sobrevivencia do Yggdrasil Sidecar quando perde conectividade com o Store, (3) modo de operacao autonoma de uma Cell inteira quando perde conectividade com a Region. Esses 3 significados precisam ser unificados ou diferenciados explicitamente.

**Decisao esperada:** Definir 3 niveis de SiP: SiP-Edge (Muninn), SiP-Sidecar (Yggdrasil), SiP-Cell (Brokkr/Huginn). Ou unificar em um unico conceito com escopos.

**Alternativas a documentar:** Renomear cada nivel com nome proprio; manter SiP como conceito unico com escopos numerados.

**Fonte de dados:** `Muninn/docs/ARCHITECTURE-OVERVIEW.md`, `Yggdrasil/docs/components/yggdrasil-sidecar.md`, `Bifrost/docs/ARCHITECTURE-OVERVIEW.md`.

---

#### ADR-YGG-001: Write Path — Sidecar -> YugabyteDB vs Sidecar -> immuDB

**Contexto a documentar:** Em `yggdrasil-sidecar.md`, o write path sugere que escritas vao para YugabyteDB. Em `yggdrasil-store.md`, ha mencao de immuDB como destino de escritas para o journal. No ARCHITECTURE-OVERVIEW, ambos sao mencionados sem clareza sobre qual recebe o que.

**Decisao esperada:** YugabyteDB e o operational store (CRUD). immuDB e o append-only journal (auditoria). Sidecar roteia: commands -> YugabyteDB, events/journal -> immuDB.

**Alternativas:** Tudo para YugabyteDB (simplicidade, perde imutabilidade). Tudo para immuDB (complexidade, ganha imutabilidade total).

**Fonte de dados:** `Yggdrasil/docs/components/yggdrasil-sidecar.md`, `Yggdrasil/docs/components/yggdrasil-store.md`, `Yggdrasil/docs/ARCHITECTURE-OVERVIEW.md`.

---

**(As demais ADRs seguem o mesmo padrao de detalhamento. Para cada uma, ao executar, usar o prompt `architecture-adr-validator.json` como guia e o agent `architect.md` como executor.)**

---

## 5. ONDA 2 — Specs de API (Contratos)

**Duracao estimada:** 2-3 semanas
**Pre-requisito:** ONDA 0 (diretorios criados, arquivos renomeados) + ONDA 1 Lotes 1-2 (decisoes fundacionais tomadas)
**Executor:** Agents `architect.md` + `api-designer.md`

### Estrategia

Todos os 11 modulos tem specs de API vazias (0 bytes). O preenchimento deve seguir:

1. **Golden Template de referencia:** `.templates/golden-template-api-contracts.md`
2. **Fonte de dados:** Os `ARCHITECTURE-OVERVIEW.md` e `docs/components/*.md` de cada modulo ja descrevem endpoints, eventos e gRPC em texto livre. O trabalho e converter texto livre -> spec formal.
3. **Validacao:** Usar `spectral` para OpenAPI, `asyncapi-validator` para AsyncAPI, `protoc` para Protobuf.

### Por Modulo

#### TASK-API-01: Svalinn (Prioridade 1 — e pre-requisito de tudo)

**OpenAPI (`svalinn-openapi.yaml`):**
Extrair de `svalinn-api.md` e `svalinn-core.md`:

- `POST /api/v1/certificates/sign` — SignIdentity
- `POST /api/v1/certificates/rotate` — RotateIdentity
- `POST /api/v1/certificates/revoke` — RevokeCertificate
- `GET /api/v1/certificates/{id}` — GetCertificate
- `GET /api/v1/crl` — GetCRL
- `GET /health/live`, `GET /health/ready`

**AsyncAPI (`svalinn-asyncapi.yaml`):**

- Exchange: `bifrost.svalinn.pki.exchange`
- Eventos: `pki.certificate.issued`, `pki.certificate.rotated`, `pki.certificate.revoked`, `pki.crl.published`

**Protobuf:** Issuer gRPC contract (mencionado em `svalinn-issuer.md` mas nunca definido):

- `service SvalinnIssuer { rpc SignIdentity(...); rpc RotateIdentity(...); rpc RevokeCertificate(...); }`

#### TASK-API-02: Yggdrasil (Prioridade 1)

**OpenAPI:** Extrair de `yggdrasil-api.md`:

- Endpoints de query (Read Path)
- Health checks

**AsyncAPI:** Extrair de `yggdrasil-streamer.md` e `yggdrasil-controller.md`:

- Eventos de bloco selado, checkpoint, SiP transitions

**Protobuf:** Sidecar -> Store communication (mencionado como gRPC mas sem contrato)

#### TASK-API-03: Vanir (Prioridade 1)

**OpenAPI:** Extrair de `vanir-api.md` — ja tem `vanir-openapi.yaml` mas verificar se esta preenchido:

- CRUD Merchants, Devices, Placement Rules
- **GAP:** Faltam endpoints GET (so tem escrita)

**AsyncAPI:** Extrair de `vanir-controller.md`:

- Eventos CDC: `masterdata.merchant.created`, `masterdata.merchant.suspended`, `masterdata.device.provisioned`, `masterdata.placement.assigned`

#### TASK-API-04 a TASK-API-11: Demais modulos

Para cada modulo (Huginn, Muninn, Heimdall, Sindri, Brokkr, Forseti, Mimir, Bifrost Core), seguir o mesmo padrao:

1. Ler `ARCHITECTURE-OVERVIEW.md` e `docs/components/*.md`
2. Extrair endpoints, eventos e gRPC mencionados
3. Converter para spec formal seguindo `.templates/golden-template-api-contracts.md`
4. Validar com tooling

---

## 6. ONDA 3 — Historias de Fundacao por Modulo

**Duracao estimada:** 3-4 semanas
**Pre-requisito:** ONDA 1 (ADRs resolvem ambiguidades) + ONDA 2 (specs definem contratos)
**Executor:** Prompt `.prompts/stories/user-history-creator-basic.json` + agents relevantes

### Estrategia

Cada modulo recebe 1 Epico de Fundacao + 6-8 Historias de Fundacao. Estas historias NAO sao sobre implementar codigo — sao sobre especificar completamente a arquitetura de cada componente, com Data Contracts, diagramas Mermaid, Gherkin e sub-tarefas de documentacao.

### Formato do Epico

```
<PREFIX>-000/
  <PREFIX>-000.md          (Epico)
  STORY-001.md             (Historia 1)
  STORY-002.md             (Historia 2)
  ...
```

Onde `<PREFIX>` e o codigo do modulo:

- `SVA` para Svalinn
- `YGG` para Yggdrasil
- `VAN` para Vanir
- `SIN` para Sindri
- `BRK` para Brokkr
- `HEI` para Heimdall
- `MIM` para Mimir
- `HUG` para Huginn
- `MUN` para Muninn
- `FOR` para Forseti

### Epicos e Historias por Modulo

#### SVA-000: Fundacao Svalinn — PKI Global

| ID        | Titulo                   | Blocked By           | Descricao                                                                                                                                                                                       |
| :-------- | :----------------------- | :------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| STORY-001 | Trust Broker Core        | —                    | Especificar Vault Transit/PKI Engine, inicializacao, unseal ceremony. Incluir diagrama C4, data contract de Certificate, state machine de cert lifecycle. Referenciar ADR-BIF-003, ADR-SVA-001. |
| STORY-002 | API gRPC de Certificados | STORY-001            | Especificar SignIdentity, RotateIdentity, RevokeCertificate. Data contracts Protobuf. Diagramas de sequencia. Gherkin para emissao, rotacao, revogacao. Referenciar spec `svalinn.proto`.       |
| STORY-003 | CRL Distribution         | STORY-001            | Especificar worker cron, publicacao MinIO, TTL, threshold de staleness. Resolver ADR-SVA-002 (Controller vs Distributor). Gherkin para publicacao e consumo de CRL.                             |
| STORY-004 | OPA Policy Engine        | STORY-001            | Especificar deployment de OPA, bundle format, fail-mode, timeout. Resolver ADR-SVA-003. Gherkin para policy evaluation.                                                                         |
| STORY-005 | Sidecar Injection Spec   | STORY-001, STORY-004 | Especificar webhook de injection, certificados injetados, renovacao automatica. Diagramas de deployment.                                                                                        |
| STORY-006 | Observabilidade Svalinn  | STORY-001            | Metricas, logs, traces. Seguir `.templates/golden-template-observability-otel.md`. Dashboard layout. SLIs/SLOs.                                                                                 |

**Regras Transversais do Epico SVA-000:**

- `RULE-SVA-01`: Todo certificado DEVE ter TTL maximo de 72h para workloads, 1 ano para CAs intermediarias
- `RULE-SVA-02`: Rotacao DEVE iniciar quando restam 33% do TTL
- `RULE-SVA-03`: Revogacao DEVE propagar para CRL em < 60 segundos
- `RULE-SVA-04`: Unseal ceremony DEVE requerer minimo 3 de 5 shares Shamir

---

#### YGG-000: Fundacao Yggdrasil — Data Mesh

| ID        | Titulo                         | Blocked By | Descricao                                                                                                                  |
| :-------- | :----------------------------- | :--------- | :------------------------------------------------------------------------------------------------------------------------- |
| STORY-001 | Store (YugabyteDB + immuDB)    | —          | Especificar schemas, particoes, replicacao. Resolver ADR-YGG-001 (write path). Data contracts de tabelas core.             |
| STORY-002 | Sidecar Core                   | STORY-001  | Cache L1 (in-process) / L2 (Dragonfly), Merkle verifier, circuit breaker. Diagrama C4 Container. State machine do sidecar. |
| STORY-003 | SiP Engine                     | STORY-002  | Modo Stand-in Processing do sidecar. Referenciar ADR-BIF-006. Buffer overflow handling (507). Encryption key rotation.     |
| STORY-004 | Controller (Selagem de Blocos) | STORY-001  | Consenso, Merkle tree, SignedCheckpoint (adicionar campo de algoritmo). Resolver ADR-YGG-003 (Block vs MicroBlock).        |
| STORY-005 | Streamer                       | STORY-004  | Promover de Draft para Final ou remover. Resolver ADR-YGG-002. Se mantido: CDC, replicacao cross-cell.                     |
| STORY-006 | Topology Manager               | STORY-002  | Roteamento de sidecars, discovery de stores, failover.                                                                     |
| STORY-007 | Observabilidade Yggdrasil      | STORY-002  | Metricas de cache hit/miss, latencia de Merkle proof, SiP buffer usage. SLIs/SLOs.                                         |

**Regras Transversais do Epico YGG-000:**

- `RULE-YGG-01`: Toda escrita DEVE gerar entrada no journal imutavel (immuDB)
- `RULE-YGG-02`: Cache L1 TTL maximo 30s, L2 TTL maximo 300s
- `RULE-YGG-03`: SiP buffer DEVE ter limite configuravel (default 10.000 entries)
- `RULE-YGG-04`: Merkle proof DEVE ser verificavel em < 5ms P99

---

#### VAN-000: Fundacao Vanir — Master Data Hub

| ID        | Titulo                                       | Blocked By | Descricao                                                                                                                                   |
| :-------- | :------------------------------------------- | :--------- | :------------------------------------------------------------------------------------------------------------------------------------------ |
| STORY-001 | Domain Model (Merchants, Devices, Placement) | —          | Entidades, value objects, aggregates. State machine de Merchant (incluir Pending->Suspended que esta indefinida). Data contracts completos. |
| STORY-002 | API REST (CRUD + Read)                       | STORY-001  | Completar OpenAPI com GETs que faltam. Envelope padrao. Paginacao cursor. Idempotencia.                                                     |
| STORY-003 | Controller CDC (Debezium + Outbox)           | STORY-001  | Eventos de saida. AsyncAPI com todos os eventos. Referenciar `.templates/golden-template-messaging-rabbitmq.md`.                            |
| STORY-004 | Risk Engine + KYB Broker                     | STORY-001  | Especificar contratos (hoje indefinidos). Integracao com servicos externos de compliance.                                                   |
| STORY-005 | HSM Integration                              | STORY-001  | Especificar protocolo de HSM (hoje indefinido). Assinatura de certificados de terminal.                                                     |
| STORY-006 | Revogacao de Certificados (fluxo completo)   | STORY-001  | Resolver gap de revogacao incompleta. Status REVOCATION_IN_PROGRESS. Retry deterministico. Integracao com Svalinn. Referenciar ADR-VAN-001. |
| STORY-007 | Observabilidade Vanir                        | STORY-002  | Metricas, PII redaction em logs, SLIs/SLOs.                                                                                                 |

---

#### HEI-000: Fundacao Heimdall — Discovery

| ID        | Titulo                       | Blocked By | Descricao                                                                                            |
| :-------- | :--------------------------- | :--------- | :--------------------------------------------------------------------------------------------------- |
| STORY-001 | Publisher (Gerador de Mapas) | —          | Consumer RabbitMQ (CellUp, HomeAssigned). Vault signer. Formato do mapa. Resolver ADR-HEI-001 (TTL). |
| STORY-002 | Seed Server                  | STORY-001  | Go/Nginx endpoint. GeoDNS. SSD cache. Capacity planning para thundering herd.                        |
| STORY-003 | CDN Integration              | STORY-001  | Publicacao em CDN. TTL. Invalidacao. Resolver ADR-HEI-002 (P2P Gossip).                              |
| STORY-004 | MinIO Replication            | STORY-001  | Cross-region replication. RTO/RPO. Backup automatico. Resolver SPOF.                                 |
| STORY-005 | State Machine do Mapa        | STORY-001  | Ciclo de vida completo: Draft -> Published -> Stale -> Expired.                                      |
| STORY-006 | Observabilidade Heimdall     | STORY-002  | Metricas de map freshness, CDN hit rate, seed node latency.                                          |

---

#### MIM-000: Fundacao Mimir — Protocol Center

| ID        | Titulo                              | Blocked By | Descricao                                                                                                 |
| :-------- | :---------------------------------- | :--------- | :-------------------------------------------------------------------------------------------------------- |
| STORY-001 | EMV Tables (AID, CAPK, TAC, Limits) | —          | Schemas completos. Campos faltando: AIDs sem risk_level, CAPKs sem issuer_id, BIN sem velocity_check.     |
| STORY-002 | BIN Service                         | STORY-001  | Definir: microservico separado ou parte da API? Resolver gap. Lookup < 5ms P99.                           |
| STORY-003 | Parameter Load (Download para SDK)  | STORY-001  | Formato de download. Versionamento. Delta updates. Assinatura.                                            |
| STORY-004 | Controller ETL (Python)             | STORY-001  | Ingestao de mandatos de bandeiras. Referenciar ADR-BIF-008 (justificativa Python). HMAC-SHA256 (nao MD5). |
| STORY-005 | CAPK Security                       | STORY-001  | HSM para storage. Rotacao. Staged rollout para atualizacoes criticas.                                     |
| STORY-006 | Observabilidade Mimir               | STORY-002  | Cache hit/miss em Dragonfly. Latencia de BIN lookup. SLIs/SLOs.                                           |

---

#### SIN-000: Fundacao Sindri — Grand Forge

| ID        | Titulo                               | Blocked By | Descricao                                                                                                                         |
| :-------- | :----------------------------------- | :--------- | :-------------------------------------------------------------------------------------------------------------------------------- |
| STORY-001 | Controller (Go + controller-runtime) | —          | CRDs com domínio canônico (resolver ADR-SIN-001). **Nota: Único componente Go no Sindri.** API e demais componentes Java/Quarkus. |
| STORY-002 | API (Job Queue)                      | STORY-001  | Two-Person Rule. Redis job queue. Approval flow.                                                                                  |
| STORY-003 | Emergency Halt                       | STORY-001  | Procedimento de halt. Rollback. Comunicacao.                                                                                      |
| STORY-004 | Cost/FinOps Integration              | STORY-001  | Cost model por T-shirt/regiao. Alertas de custo.                                                                                  |
| STORY-005 | Multi-Cloud Provisioning             | STORY-001  | AWS, Azure, GCP. Abstraction layer.                                                                                               |
| STORY-006 | Observabilidade Sindri               | STORY-002  | Metricas de provisioning time, failure rate. SLIs/SLOs.                                                                           |

---

#### BRK-000: Fundacao Brokkr — Local Forge

| ID        | Titulo                                  | Blocked By | Descricao                                                                                                                                    |
| :-------- | :-------------------------------------- | :--------- | :------------------------------------------------------------------------------------------------------------------------------------------- |
| STORY-001 | Operator CRDs (Go + controller-runtime) | —          | Definição de CRDs. Reconciler loop. Finalizer com timeout. **Nota: Único componente Go no Brokkr.** Forge e demais componentes Java/Quarkus. |
| STORY-002 | Forge (Provisioning Pipeline)           | STORY-001  | Atomicidade com rollback. Transactional provisioning.                                                                                        |
| STORY-003 | Cell Splitting (Mitose)                 | STORY-001  | Fluxo completo de split. Hoje incompleto.                                                                                                    |
| STORY-004 | Metricas Server                         | STORY-001  | Prometheus. Resolver SPOF de Prometheus. Federation ou Thanos.                                                                               |
| STORY-005 | Integracao com Sindri                   | STORY-001  | Eventos StampReady, CellUp. Assinatura de imagens (Sigstore).                                                                                |
| STORY-006 | Observabilidade Brokkr                  | STORY-002  | TPS metricas com unidade clara. SLIs/SLOs.                                                                                                   |

---

#### HUG-000: Fundacao Huginn — Transaction Orchestrator

| ID        | Titulo                                      | Blocked By | Descricao                                                           |
| :-------- | :------------------------------------------ | :--------- | :------------------------------------------------------------------ |
| STORY-001 | Core Engine (Motor Stateless)               | —          | Pipeline de transacao. State machine de Tx. Integracao com Sidecar. |
| STORY-002 | API REST (Authorization, Capture, Reversal) | STORY-001  | Endpoints completos. Envelope padrao. Idempotencia.                 |
| STORY-003 | Integracao com Mimir (BIN Lookup)           | STORY-001  | Contract entre Huginn e Mimir. Fallback se Mimir indisponivel.      |
| STORY-004 | Integracao com OPA (Autorizacao)            | STORY-001  | Policies de OPA para transacoes. Fail-mode.                         |
| STORY-005 | Circuit Breaker para Sidecar                | STORY-001  | Definir circuit breaker explicito. Fallback behavior.               |
| STORY-006 | Observabilidade Huginn                      | STORY-002  | Metricas de TPS, latencia, approval rate. SLIs/SLOs.                |

---

#### MUN-000: Fundacao Muninn — Edge SDK

| ID        | Titulo                       | Blocked By | Descricao                                                                      |
| :-------- | :--------------------------- | :--------- | :----------------------------------------------------------------------------- |
| STORY-001 | Runtime + Router (CSLB)      | —          | Algoritmo de roteamento. Jitter. Backoff. Failover.                            |
| STORY-002 | Security Layer (mTLS + SPKI) | STORY-001  | Handshake. Certificate pinning. Rotacao com grace period. Atestacao de device. |
| STORY-003 | Journal (Store & Forward)    | STORY-001  | Persistencia offline. Idempotencia. Merkle proofs. Politica de expiracao.      |
| STORY-004 | Panic Mode + Recovery        | STORY-001  | Resolver ADR-MUN-001. Grace period 72h. Retry continuo. Alertas push.          |
| STORY-005 | Blind Reversal (Seguro)      | STORY-003  | Resolver ADR-MUN-002. Incluir merchant_id no hash. Assinatura mTLS. TTL 24h.   |
| STORY-006 | Topology Map Consumer        | STORY-001  | Consumo de mapas Heimdall. Validacao de assinatura. Cache local.               |
| STORY-007 | SDKs Multi-Plataforma        | STORY-001  | Kotlin (Android), Swift (iOS), C++17 (PoA Linux). Atestacao por plataforma.    |
| STORY-008 | Observabilidade Muninn       | STORY-001  | Metricas de CSLB, failover rate, SiP entries. SLIs/SLOs.                       |

---

#### FOR-000: Fundacao Forseti — Financial Settlement

| ID        | Titulo                                              | Blocked By | Descricao                                                                 |
| :-------- | :-------------------------------------------------- | :--------- | :------------------------------------------------------------------------ |
| STORY-001 | Domain Model (Clearing, Settlement, Reconciliation) | —          | Entidades, aggregates, state machines. Ledger imutavel.                   |
| STORY-002 | Clearing Engine                                     | STORY-001  | Regras de clearing. Netting. Agrupamento.                                 |
| STORY-003 | Settlement Engine                                   | STORY-002  | Calculo de liquidacao. Antecipacao. Fee calculation.                      |
| STORY-004 | Reconciliation                                      | STORY-002  | Comparacao bandeira vs interno. Divergencia handling.                     |
| STORY-005 | API REST                                            | STORY-001  | Endpoints de consulta, trigger de settlement, exportacao.                 |
| STORY-006 | Data Retention + LGPD                               | STORY-001  | Politica de retencao. Anonimizacao. Direito ao esquecimento vs auditoria. |
| STORY-007 | Observabilidade Forseti                             | STORY-005  | Metricas de settlement time, reconciliation accuracy. SLIs/SLOs.          |

---

## 7. ONDA 4 — Evolucao do .claude (Rules, Skills, Agents)

**Duracao estimada:** 2-3 semanas
**Pre-requisito:** ONDA 3 parcialmente completa (pelo menos 3 epicos escritos para validar padroes)
**Executor:** Equipe de platform engineering + agent `architect.md`

### 7.0 Visão Geral da Evolução

A pasta `.claude/` foi criada para o projeto `authorizer-simulator` (Java 21 + Quarkus + ISO 8583). O Bifrost é uma plataforma **Java/Quarkus-first** com 11 módulos (exceção: K8s Operators em Go). A evolução envolve:

1. **MANTER**: Padrões estruturais maduros (feature-lifecycle de 7 fases, parallel reviews, numeração de rules)
2. **ENRIQUECER**: Expandir conteúdo Java/Quarkus de single-service → multi-module platform
3. **ADICIONAR**: Rules, Skills e Agents para gaps da plataforma (K8s Operators, documentação, cross-module)
4. **ADAPTAR ESCOPO**: Conteúdo ISO 8583 specific → mover para Huginn/docs (protocolo relevante apenas para Huginn)
5. **MIGRAR**: Conteúdo valioso de `.agents/` para `.claude/`

### 7.1 Rules — Evolução Detalhada

#### 7.1.1 Rules a MANTER (adaptar conteúdo)

| Rule Atual              | Nova Numeração          | Ação                    | Detalhamento                                                                                                                                                                                                                                        |
| :---------------------- | :---------------------- | :---------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `01-project.md`         | `01-project.md`         | **ENRIQUECER**          | Expandir identidade de `authorizer-simulator` para `Bifrost Platform`. **Manter** stack Java 21 + Quarkus. Adicionar seção dos 11 módulos com responsabilidades. Manter coordenadas Maven. Expandir para multi-module Maven (parent POM + módulos). |
| `02-java-coding.md`     | `02-java-coding.md`     | **MANTER + EXPANDIR**   | Já é a rule mais madura (27KB!). Expandir para padrões multi-módulo. Adicionar seção de Quarkus Reactive Messaging para RabbitMQ. Adicionar gRPC patterns com Quarkus gRPC.                                                                         |
| `03-testing.md`         | `03-testing.md`         | **MANTER + EXPANDIR**   | Manter JUnit 5 + AssertJ + Testcontainers. Expandir Testcontainers para YugabyteDB e immuDB. Adicionar patterns de cross-module integration tests.                                                                                                  |
| `04-iso8583-domain.md`  | `Huginn/docs/rules/`    | **MOVER**               | ISO 8583 é domínio específico do Huginn, não da plataforma inteira. Criar link simbólico ou referência.                                                                                                                                             |
| `05-architecture.md`    | `05-architecture.md`    | **ENRIQUECER**          | **Manter** Hexagonal. Expandir de single-service para visão Cellular Architecture. Cada módulo segue Hex internamente. Adicionar diagrama global Cell/Stamp/Region. Referenciar ADR-BIF-001.                                                        |
| `06-git-workflow.md`    | `06-git-workflow.md`    | **EXPANDIR**            | Manter Conventional Commits. Expandir scopes para 11 módulos. Manter formato de branch `feat/STORY-NNN-description`. Adicionar regra de PR com scope de módulo.                                                                                     |
| `07-infrastructure.md`  | `07-infrastructure.md`  | **EXPANDIR**            | **Manter** Quarkus Docker (jvm + native). Expandir para multi-módulo (cada módulo tem seu Dockerfile). Adicionar seção Go apenas para Operators.                                                                                                    |
| `08-configuration.md`   | `08-configuration.md`   | **EXPANDIR**            | **Manter** Quarkus `@ConfigMapping`. Expandir para multi-profile (dev/test/staging/prod). Adicionar Vault integration para secrets.                                                                                                                 |
| `16-database-design.md` | `10-database-design.md` | **EXPANDIR**, renumerar | **Manter** Panache. Adicionar YugabyteDB (Yggdrasil) e immuDB. Manter PostgreSQL para módulos que usam (Vanir, Forseti). Expandir naming para multi-schema (um schema por módulo).                                                                  |
| `17-api-design.md`      | `11-api-design.md`      | **EXPANDIR**, renumerar | **Manter** JAX-RS / RESTEasy Reactive. Adicionar Quarkus gRPC patterns. Manter RFC 7807 problem details.                                                                                                                                            |
| `18-observability.md`   | `12-observability.md`   | **EXPANDIR**, renumerar | **Manter** OTel Java SDK. Expandir métricas para 11 módulos. Manter regras de dados sensíveis.                                                                                                                                                      |
| `19-devops.md`          | `13-devops.md`          | **EXPANDIR**, renumerar | **Manter** Maven. Expandir para parent POM + multi-módulo. Adicionar seção Makefile apenas para Operators Go.                                                                                                                                       |
| `20-tcp-connections.md` | `Huginn/docs/rules/`    | **MOVER**               | TCP connections são específicas do engine transacional (Huginn).                                                                                                                                                                                    |
| `21-security.md`        | `14-security.md`        | **EXPANDIR**, renumerar | Manter tudo. Expandir para mTLS (Svalinn), OPA, Vault. Referenciar ADR-BIF-003.                                                                                                                                                                     |
| `22-smoke-tests.md`     | `22-smoke-tests.md`     | **ADAPTAR**             | Manter Newman. Remover socket tests (mover para Huginn). Generalizar para health check + CRUD.                                                                                                                                                      |
| `23-kubernetes.md`      | `15-kubernetes.md`      | **EXPANDIR**, renumerar | Manter tudo. Expandir para CRDs (Sindri/Brokkr). Adicionar seção de StatefulSet para YugabyteDB, immuDB.                                                                                                                                            |

#### 7.1.2 Rules NOVAS a criar

| Nova Rule                     | Numeração | Descrição Detalhada                                                                                                                                                                                                                                                     |
| :---------------------------- | :-------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `09-cross-module.md`          | 09        | **Comunicação Cross-Module.** REST para queries (sync). Quarkus gRPC para comandos inter-módulo (sync, low-latency). Quarkus Reactive Messaging + RabbitMQ para eventos (async). Circuit breaker com SmallRye Fault Tolerance obrigatório em toda chamada cross-module. |
| `16-documentation.md`         | 16        | **Padrões de Documentação.** ADR format obrigatório. Story format obrigatório. Diagramas em Mermaid (C4, sequence, state). Data contracts em tabelas Markdown.                                                                                                          |
| `17-cellular-architecture.md` | 17        | **Arquitetura Celular — Regras.** Definição canônica de Cell, Stamp, Region. SiP nivelado: SiP-Edge, SiP-Sidecar, SiP-Cell (conforme ADR-BIF-006). Blast radius limitado.                                                                                               |
| `18-compliance.md`            | 18        | **Compliance e Regulatório.** PCI-DSS: classificação de dados, masking de PAN. LGPD/GDPR: data residency por Region. Auditoria: journal imutável (immuDB) para todas as transações.                                                                                     |
| `19-release-process.md`       | 19        | **Processo de Release.** Semantic versioning (MAJOR.MINOR.PATCH). Release per-module. Changelog automático via Conventional Commits. Pre-release: `-rc.N`.                                                                                                              |
| `20-k8s-operators.md`         | 20        | **K8s Operators em Go.** Regras específicas para Sindri Controller e Brokkr Operator. Padrões de controller-runtime, client-go, kubebuilder. CRD patterns. Apenas para os componentes Go.                                                                               |

#### 7.1.3 Mapa Completo de Rules (Estado Final)

| #   | Arquivo                       | Status      | Origem                                |
| :-- | :---------------------------- | :---------- | :------------------------------------ |
| 01  | `01-project.md`               | ENRIQUECIDO | Adaptar de authorizer                 |
| 02  | `02-java-coding.md`           | EXPANDIDO   | Manter original + RabbitMQ/gRPC       |
| 03  | `03-testing.md`               | EXPANDIDO   | Manter original + testes distribuídos |
| 04  | _(movido para Huginn)_        | —           | —                                     |
| 05  | `05-architecture.md`          | ENRIQUECIDO | Adaptar para Cellular                 |
| 06  | `06-git-workflow.md`          | EXPANDIDO   | Expandir scopes                       |
| 07  | `07-infrastructure.md`        | EXPANDIDO   | Docker multi-module                   |
| 08  | `08-configuration.md`         | EXPANDIDO   | Vault, security                       |
| 09  | `09-cross-module.md`          | NOVO        | —                                     |
| 10  | `10-database-design.md`       | EXPANDIDO   | De 16-database-design                 |
| 11  | `11-api-design.md`            | EXPANDIDO   | De 17-api-design                      |
| 12  | `12-observability.md`         | EXPANDIDO   | De 18-observability                   |
| 13  | `13-devops.md`                | EXPANDIDO   | De 19-devops                          |
| 14  | `14-security.md`              | EXPANDIDO   | De 21-security                        |
| 15  | `15-kubernetes.md`            | EXPANDIDO   | De 23-kubernetes                      |
| 16  | `16-documentation.md`         | NOVO        | —                                     |
| 17  | `17-cellular-architecture.md` | NOVO        | —                                     |
| 18  | `18-compliance.md`            | NOVO        | —                                     |
| 19  | `19-release-process.md`       | NOVO        | —                                     |
| 20  | `20-k8s-operators.md`         | NOVO        | Apenas para componentes Go            |

**Total: 20 rules (13 mantidas/expandidas + 6 novas + 1 movida)**

---

### 7.2 Skills — Evolução Detalhada

#### 7.2.1 Skills a MANTER (enriquecer)

| Skill Atual              | Ação                              | Detalhamento                                                                                                                                                                                                                                            |
| :----------------------- | :-------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `feature-lifecycle/`     | **ENRIQUECER**                    | Manter 7 fases intactas (já Java/Quarkus). Expandir Fase 1 para incluir leitura de ARCHITECTURE-OVERVIEW do módulo. Adicionar Fase 0 Doc-Only para projetos de documentação. Adaptar referências de `authorizer-simulator` → módulo Bifrost específico. |
| `java-impl/`             | **MANTER + EXPANDIR**             | Já é Java/Quarkus. Expandir para multi-módulo: domain models distribuídos, shared kernel, anti-corruption layers entre módulos.                                                                                                                         |
| `java-maven/`            | **MANTER + EXPANDIR**             | Expandir para parent POM multi-módulo. Adicionar profiles para cada módulo.                                                                                                                                                                             |
| `java-test/`             | **MANTER + EXPANDIR**             | Expandir Testcontainers para YugabyteDB, immuDB, RabbitMQ. Adicionar contract testing para cross-module.                                                                                                                                                |
| `java-debug/`            | **MANTER**                        | Já funcional.                                                                                                                                                                                                                                           |
| `git-workflow/`          | **EXPANDIR**                      | 11 módulos como scopes.                                                                                                                                                                                                                                 |
| `observability/`         | **EXPANDIR**                      | Métricas por módulo.                                                                                                                                                                                                                                    |
| `api-design/`            | **EXPANDIR**                      | Adicionar gRPC e AsyncAPI patterns.                                                                                                                                                                                                                     |
| `database/`              | **EXPANDIR**                      | YugabyteDB, immuDB.                                                                                                                                                                                                                                     |
| `dev-setup/`             | **EXPANDIR**                      | Multi-módulo, Docker Compose multi-service.                                                                                                                                                                                                             |
| `iso8583-domain/`        | **MOVER**                         | Mover para `Huginn/.claude/skills/` ou manter com nota de escopo.                                                                                                                                                                                       |
| `quarkus-dev/`           | **MANTER + EXPANDIR**             | Expandir para multi-módulo. Adicionar seção de Quarkus Dev Services para testes.                                                                                                                                                                        |
| `smoke-test-api/`        | **ADAPTAR**                       | Generalizar para qualquer módulo REST.                                                                                                                                                                                                                  |
| `smoke-test-socket/`     | **MOVER**                         | Mover para `Huginn/` (específico do engine transacional).                                                                                                                                                                                               |
| `e2e-test/`              | **ADAPTAR** → `integration-test/` | Renomear e generalizar para cross-module integration tests.                                                                                                                                                                                             |
| `performance-test/`      | **ADAPTAR** → `load-test/`        | Manter Gatling (Java), adicionar k6 como alternativa.                                                                                                                                                                                                   |
| `test-scenario-planner/` | **MANTER**                        | Generalizar de ISO 8583 para qualquer domain.                                                                                                                                                                                                           |

#### 7.2.2 Skills NOVAS a criar

| Nova Skill                | Diretório                                | Descrição                                                                                                                    |
| :------------------------ | :--------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------- |
| `write-adr/`              | `.claude/skills/write-adr/`              | Guia para escrita de ADRs. Template + validador.                                                                             |
| `write-foundation-story/` | `.claude/skills/write-foundation-story/` | Guia para escrita de épicos + stories de fundação.                                                                           |
| `audit-consistency/`      | `.claude/skills/audit-consistency/`      | Validação cross-module.                                                                                                      |
| `validate-api-spec/`      | `.claude/skills/validate-api-spec/`      | Validação de OpenAPI/AsyncAPI/Protobuf.                                                                                      |
| `k8s-operator/`           | `.claude/skills/k8s-operator/`           | **NOVA.** Skill Go para development de Operators K8s. controller-runtime, kubebuilder, CRDs. Escopo: Sindri e Brokkr APENAS. |
| `deploy/`                 | `.claude/skills/deploy/`                 | Deploy feature (absorvido do `.agents/skills/deploy-feature.md`).                                                            |

#### 7.2.3 Mapa Completo de Skills (Estado Final)

| Skill                     | Status                                 |
| :------------------------ | :------------------------------------- |
| `feature-lifecycle/`      | ENRIQUECIDA                            |
| `java-impl/`              | EXPANDIDA (multi-módulo Bifrost)       |
| `java-maven/`             | EXPANDIDA (parent POM)                 |
| `java-test/`              | EXPANDIDA (YugabyteDB, contract tests) |
| `java-debug/`             | MANTIDA                                |
| `git-workflow/`           | EXPANDIDA                              |
| `observability/`          | EXPANDIDA                              |
| `api-design/`             | EXPANDIDA (gRPC)                       |
| `database/`               | EXPANDIDA (YugabyteDB/immuDB)          |
| `dev-setup/`              | EXPANDIDA (multi-módulo)               |
| `quarkus-dev/`            | EXPANDIDA                              |
| `smoke-test-api/`         | ADAPTADA (genérica)                    |
| `integration-test/`       | RENOMEADA (de e2e-test)                |
| `load-test/`              | RENOMEADA (de performance-test)        |
| `test-scenario-planner/`  | GENERALIZADA                           |
| `write-adr/`              | **NOVA**                               |
| `write-foundation-story/` | **NOVA**                               |
| `audit-consistency/`      | **NOVA**                               |
| `validate-api-spec/`      | **NOVA**                               |
| `k8s-operator/`           | **NOVA** (Go, escopo limitado)         |
| `deploy/`                 | **NOVA**                               |
| `iso8583-domain/`         | MOVIDA para Huginn                     |
| `smoke-test-socket/`      | MOVIDA para Huginn                     |

**Total: 23 skills (15 existentes/mantidas + 6 novas + 2 movidas)**

---

### 7.3 Agents — Evolução Detalhada

#### 7.3.1 Agents a MANTER (enriquecer)

| Agent Atual                 | Modelo   | Ação                    | Detalhamento                                                                                                                                                                                                                                              |
| :-------------------------- | :------- | :---------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `architect.md`              | Opus 4.6 | **ENRIQUECER**          | Manter Java/Quarkus. Adicionar conhecimento de Arquitetura Celular, 11 módulos. Mesclar domínio de `.agents/personas/architect-bifrost.md`.                                                                                                               |
| `java-developer.md`         | Sonnet   | **MANTER + ENRIQUECER** | **NÃO substituir por go-developer!** Expandir de authorizer → Bifrost platform. Adicionar patterns multi-módulo. Mesclar conteúdo de `.agents/personas/backend-go-bifrost.md` (extrair conhecimento de domínio Bifrost, descartar aspectos Go genéricos). |
| `api-designer.md`           | Haiku    | **EXPANDIR**            | Manter JAX-RS. Adicionar Quarkus gRPC + AsyncAPI + Protobuf review.                                                                                                                                                                                       |
| `database-engineer.md`      | Opus 4.6 | **EXPANDIR**            | Manter Panache. Adicionar YugabyteDB/immuDB. Mesclar `.agents/personas/database-bifrost.md`.                                                                                                                                                              |
| `database-reviewer.md`      | Haiku    | **EXPANDIR**            | Manter Panache review. Adicionar YugabyteDB review.                                                                                                                                                                                                       |
| `devops-engineer.md`        | Haiku    | **EXPANDIR**            | Manter Docker/Quarkus. Adicionar Kustomize, Terraform. Mesclar `.agents/personas/devops-bifrost.md`.                                                                                                                                                      |
| `observability-engineer.md` | Haiku    | **EXPANDIR**            | Manter OTel Java SDK. Mesclar `.agents/personas/observability-bifrost.md`.                                                                                                                                                                                |
| `qa-reviewer.md`            | Haiku    | **EXPANDIR**            | Manter JUnit/AssertJ. Expandir threshold para multi-módulo. Mesclar `.agents/personas/tests-bifrost.md`.                                                                                                                                                  |
| `security-reviewer.md`      | Haiku    | **EXPANDIR**            | Manter tudo. Adicionar mTLS/OPA/Vault review. Mesclar `.agents/personas/security-bifrost.md`.                                                                                                                                                             |
| `tech-lead.md`              | Sonnet   | **EXPANDIR**            | **Manter o checklist de 40 pontos Java/Quarkus** (já perfeito!). Expandir GO/NO-GO para incluir: ADR referenciada? Spec preenchida? Cross-module consistency?                                                                                             |
| `performance-reviewer.md`   | Haiku    | **EXPANDIR**            | Manter Quarkus Native review. Generalizar para multi-módulo.                                                                                                                                                                                              |

#### 7.3.2 Agents NOVOS a criar

| Novo Agent                   | Modelo   | Descrição                                                                                                                                                                                       |
| :--------------------------- | :------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `k8s-operator-developer.md`  | Sonnet   | **Desenvolvedor Go para K8s Operators APENAS.** Conhece: Go 1.22+, controller-runtime, client-go, kubebuilder. Escopo: Sindri Controller e Brokkr Operator. **NÃO é um go-developer genérico.** |
| `documentation-architect.md` | Opus 4.6 | Especialista em ADRs, Stories, Data Contracts, Gherkin.                                                                                                                                         |
| `cross-module-reviewer.md`   | Haiku    | Revisor de interfaces cross-module (gRPC, RabbitMQ, timeouts).                                                                                                                                  |
| `settlement-specialist.md`   | Sonnet   | Domínio Forseti: clearing, settlement, reconciliação.                                                                                                                                           |
| `protocol-specialist.md`     | Sonnet   | Domínio Mimir/Huginn: ISO 8583, EMV, BIN.                                                                                                                                                       |

#### 7.3.3 Mapa Completo de Agents (Estado Final)

| Agent                        | Modelo   | Status                             |
| :--------------------------- | :------- | :--------------------------------- |
| `architect.md`               | Opus 4.6 | ENRIQUECIDO                        |
| `java-developer.md`          | Sonnet   | ENRIQUECIDO (Bifrost multi-módulo) |
| `api-designer.md`            | Haiku    | EXPANDIDO (gRPC + AsyncAPI)        |
| `database-engineer.md`       | Opus 4.6 | EXPANDIDO (YugabyteDB/immuDB)      |
| `database-reviewer.md`       | Haiku    | EXPANDIDO                          |
| `devops-engineer.md`         | Haiku    | EXPANDIDO                          |
| `observability-engineer.md`  | Haiku    | EXPANDIDO                          |
| `qa-reviewer.md`             | Haiku    | EXPANDIDO                          |
| `security-reviewer.md`       | Haiku    | EXPANDIDO                          |
| `tech-lead.md`               | Sonnet   | EXPANDIDO (cross-module checks)    |
| `performance-reviewer.md`    | Haiku    | EXPANDIDO                          |
| `k8s-operator-developer.md`  | Sonnet   | **NOVO** (Go, escopo limitado)     |
| `documentation-architect.md` | Opus 4.6 | **NOVO**                           |
| `cross-module-reviewer.md`   | Haiku    | **NOVO**                           |
| `settlement-specialist.md`   | Sonnet   | **NOVO**                           |
| `protocol-specialist.md`     | Sonnet   | **NOVO**                           |

**Total: 16 agents (11 existentes/mantidos + 5 novos, 2 removidos/deprecados)**

---

### 7.4 settings.local.json — Atualização

O `settings.local.json` deve suportar **AMBOS** os ecossistemas: Java/Quarkus (Principal) e Go (Operators/Tools).

```json
{
  "permissions": {
    "allow": [
      "Bash(git *)",
      "Bash(mvn *)",
      "Bash(java *)",
      "Bash(go build *)",
      "Bash(go test *)",
      "Bash(go mod *)",
      "Bash(go vet *)",
      "Bash(golangci-lint *)",
      "Bash(make *)",
      "Bash(task *)",
      "Bash(gh pr *)",
      "Bash(gh issue *)",
      "Bash(docker build *)",
      "Bash(docker compose *)",
      "Bash(docker run *)",
      "Bash(docker ps *)",
      "Bash(docker logs *)",
      "Bash(kubectl apply *)",
      "Bash(kubectl get *)",
      "Bash(kubectl describe *)",
      "Bash(kubectl logs *)",
      "Bash(kubectl port-forward *)",
      "Bash(kubectl delete *)",
      "Bash(kubectl kustomize *)",
      "Bash(terraform *)",
      "Bash(curl *)",
      "Bash(psql *)",
      "Bash(protoc *)",
      "Bash(python3 *)",
      "Bash(k6 *)",
      "Bash(spectral *)",
      "Bash(asyncapi *)",
      "Bash(ls *)",
      "Bash(chmod *)",
      "WebSearch",
      "WebFetch(domain:github.com)"
    ]
  }
}
```

### 7.5 Reconciliação Final `.agents/` → `.claude/`

#### Passo 1: Migrar conteúdo valioso de `.agents/personas/`

Para cada persona em `.agents/personas/`, extrair conteúdo único (conhecimento de domínio Bifrost) e mesclar no agent correspondente em `.claude/agents/`:

| `.agents/personas/`        | → `.claude/agents/`         | O que extrair                                                                               |
| :------------------------- | :-------------------------- | :------------------------------------------------------------------------------------------ |
| `architect-bifrost.md`     | `architect.md`              | Visão Bifrost, Cellular Architecture, 11 módulos                                            |
| `backend-go-bifrost.md`    | `java-developer.md`         | **Extrair conhecimento de domínio Bifrost** (descartar padrões Go, manter domain knowledge) |
| `backend-go-bifrost.md`    | `k8s-operator-developer.md` | **Extrair padrões Go** relevantes para Operators                                            |
| `database-bifrost.md`      | `database-engineer.md`      | YugabyteDB, immuDB, multi-schema                                                            |
| `devops-bifrost.md`        | `devops-engineer.md`        | Kustomize, Terraform                                                                        |
| `observability-bifrost.md` | `observability-engineer.md` | Métricas por módulo                                                                         |
| `security-bifrost.md`      | `security-reviewer.md`      | mTLS, Vault, OPA, PCI-DSS                                                                   |
| `tests-bifrost.md`         | `qa-reviewer.md`            | Testcontainers, contract testing                                                            |

#### Passo 2: Absorver skills de `.agents/skills/`

A maioria já tem equivalente em `.claude/skills/`. Para os que não tem:

| `.agents/skills/`        | Ação                                                                      |
| :----------------------- | :------------------------------------------------------------------------ |
| `deploy-feature.md`      | Criar `.claude/skills/deploy/SKILL.md` (único sem equivalente relevante)  |
| `validate-deployment.md` | Absorver no `deploy/SKILL.md`                                             |
| `analyze-pr.md`          | Absorver no `feature-lifecycle/` fase de review                           |
| `create-pull-request.md` | Absorver no `git-workflow/`                                               |
| Todos os demais          | Já cobertos por skills `.claude/` existentes (java-impl, java-test, etc.) |

#### Passo 3: Marcar `.agents/` como deprecated

Criar `.agents/DEPRECATED.md` (já previsto em TASK-000-06).

#### Passo 4: Manter `.prompts/` e `.templates/`

Estas pastas NÃO migram para `.claude/`. Continuam como repositórios de referência.
**Templates Go** (`golden-template-go.md`) úteis apenas para Operators.
**Templates K8s** (`golden-template-k8s.md`) úteis para todos.

---

---

## 8. ONDA 5 — Consistencia Cross-Cutting

**Duracao estimada:** 1-2 semanas
**Pre-requisito:** ONDA 3 e ONDA 4 completas
**Executor:** Prompt `.prompts/architecture/architecture-consistency-validator.json` + agent `cross-module-reviewer.md`

### TASK-CC-01: Timeout Registry

Criar `Bifrost/docs/timeout-registry.md` com todos os timeouts da plataforma, organizados por camada:

```markdown
| Camada  | Componente | Timeout         | Valor | Fonte    | ADR         |
| :------ | :--------- | :-------------- | :---- | :------- | :---------- |
| Edge    | Muninn     | Connect timeout | 3s    | MUN-ARCH | ADR-BIF-010 |
| Edge    | Muninn     | Request timeout | 10s   | MUN-ARCH | ADR-BIF-010 |
| Sidecar | Yggdrasil  | Cache L1 TTL    | 30s   | YGG-ARCH | RULE-YGG-02 |
| ...     | ...        | ...             | ...   | ...      | ...         |
```

### TASK-CC-02: Glossario Unificado

Criar `Bifrost/docs/glossary.md` com todos os termos da plataforma. Especialmente:

- Cell, Stamp, Region (definicoes canonicas)
- SiP-Edge, SiP-Sidecar, SiP-Cell (apos ADR-BIF-006)
- Block vs MicroBlock (apos ADR-YGG-003)
- CSLB, PoA, mTLS, OPA, CRL

### TASK-CC-03: Matriz de Compatibilidade

Criar `Bifrost/docs/compatibility-matrix.md`:

```markdown
| Componente | Depende de | Versao Minima | Interface      |
| :--------- | :--------- | :------------ | :------------- |
| Muninn     | Heimdall   | v1.0.0        | CDN + Seed API |
| Muninn     | Svalinn    | v1.0.0        | mTLS certs     |
| Muninn     | Huginn     | v1.0.0        | REST API       |
| Huginn     | Yggdrasil  | v1.0.0        | Sidecar gRPC   |
| ...        | ...        | ...           | ...            |
```

### TASK-CC-04: Diagrama de Dependencias (Mermaid)

Criar `Bifrost/docs/dependency-map.md` com diagrama Mermaid atualizado incluindo Forseti e Mimir.

### TASK-CC-05: Atualizar ARCHITECTURE-OVERVIEW.md de cada modulo

Para cada modulo, garantir que o `ARCHITECTURE-OVERVIEW.md`:

- Referencia todas as ADRs do modulo
- Referencia o epico de fundacao
- Tem link para specs de API
- Segue o Golden Template (usar prompt `.prompts/architecture/architecture-golden-template-validator.json`)
- Inclui Forseti e Mimir nos diagramas de dependencia

### TASK-CC-06: Security Docs Cross-Reference

Verificar que os 5 docs de seguranca de cada modulo (Threat Model, Risk Register, Security Checklist, MITRE Matrix, Threat Matrix) referenciam:

- ADRs relevantes
- Riscos identificados na auditoria
- Mitigacoes propostas

---

## 9. ONDA 6 — Validacao Final

**Duracao estimada:** 1 semana
**Pre-requisito:** Todas as ondas anteriores
**Executor:** Prompts de validacao + agents de review + revisao humana

### TASK-VAL-01: Executar ADR Reference Scanner

Usar prompt `.prompts/architecture/architecture-adr-reference-scanner.json` em cada modulo para garantir que todas ADRs estao referenciadas nos ARCHITECTURE-OVERVIEW.md.

### TASK-VAL-02: Executar ADR Validator

Usar prompt `.prompts/architecture/architecture-adr-validator.json` para auditar rastreabilidade completa de ADRs.

### TASK-VAL-03: Executar Consistency Validator

Usar prompt `.prompts/architecture/architecture-consistency-validator.json` em todos os 11 modulos simultaneamente. Gerar relatorio de inconsistencias residuais. Agent `cross-module-reviewer.md` como executor.

### TASK-VAL-04: Executar Golden Template Validator

Usar prompt `.prompts/architecture/architecture-golden-template-validator.json` em cada ARCHITECTURE-OVERVIEW.md.

### TASK-VAL-05: Executar Service Catalog Creator

Usar prompt `.prompts/architecture/architecture-service-catalog-creator.json` para gerar catalogo final de servicos.

### TASK-VAL-06: Validar Specs de API

Para cada modulo:

```bash
# OpenAPI
npx @stoplight/spectral-cli lint <componente>-openapi.yaml

# AsyncAPI
npx @asyncapi/cli validate <componente>-asyncapi.yaml

# Protobuf
protoc --lint_out=. <componente>.proto
```

### TASK-VAL-07: Validar Coerencia do `.claude/`

Verificar que:

- [ ] Todas as rules numeradas sequencialmente (01-XX, sem gaps)
- [ ] Todas as skills tem `SKILL.md` na raiz do diretorio
- [ ] Todas as skills tem `references/` com pelo menos um arquivo de referencia
- [ ] Todos os agents tem modelo especificado (Opus/Sonnet/Haiku)
- [ ] `settings.local.json` contem permissoes para Java, Go, Docker, K8s, Terraform
- [ ] **Skills Java MANTIDAS e operacionais**
- [ ] **Skills Go (k8s-operator) RESTRITAS aos Operators**
- [ ] `.agents/DEPRECATED.md` existe e aponta para `.claude/`

### TASK-VAL-08: Revisao Humana Final

Checklist para revisao humana:

- [ ] Todas as ADRs tem "Deciders" preenchido?
- [ ] Todas as historias tem Gherkin?
- [ ] Todos os Data Contracts estao completos?
- [ ] Nenhum doc referencia "TODO" ou "TBD" sem issue associada?
- [ ] README.md lista todos os 11 modulos?
- [ ] Forseti e Mimir aparecem em todos os diagramas transversais?
- [ ] `.claude/` suporta Java/Quarkus e Go (Operators)?
- [ ] `.agents/DEPRECATED.md` existe?

---

## 10. Mapa de Dependencias entre Ondas

```
ONDA 0 (Quick Fixes + Deprecar .agents/)
  |
  v
ONDA 1 (ADRs Fundacionais)
  |         \
  v          v
ONDA 2      ONDA 4a (Rules/Skills/Agents que NAO dependem de ADRs)
(Specs)       |
  |           |   <- ONDA 4a pode iniciar em paralelo com ONDA 1
  v           v
ONDA 3 (Historias de Fundacao)
  |
  v
ONDA 4b (restante: Skills que dependem de stories, migracao .agents → .claude)
  |
  v
ONDA 5 (Consistencia Cross-Cutting)
  |
  v
ONDA 6 (Validacao Final)
```

**Paralelismo possivel:**

- ONDA 1 Lote 1 pode rodar em paralelo com ONDA 0
- ONDA 2 (Specs) pode iniciar assim que ONDA 1 Lotes 1-2 estiverem prontos
- ONDA 4a (Rules novas sem dependencia, adaptacao de agents) pode iniciar junto com ONDA 1
- ONDA 3 modulos independentes (Sindri, Vanir) podem iniciar antes de outros

**Estimativa de esforco por ONDA:**

| ONDA | Esforco     | Paralelismo                                         | Dependencias                |
| :--- | :---------- | :-------------------------------------------------- | :-------------------------- |
| 0    | 1-2 dias    | Total                                               | Nenhuma                     |
| 1    | 1-2 semanas | Lotes 1-3 sequenciais, dentro de cada lote paralelo | ONDA 0                      |
| 2    | 2-3 semanas | Paralelo por modulo                                 | ONDA 0 + ONDA 1 (Lotes 1-2) |
| 3    | 3-4 semanas | Parcial (ordem de dependencia entre modulos)        | ONDA 1 + ONDA 2             |
| 4    | 2-3 semanas | 4a em paralelo com ONDA 1-3; 4b apos ONDA 3         | ONDA 0 (4a) / ONDA 3 (4b)   |
| 5    | 1-2 semanas | Parcial                                             | ONDA 3 + ONDA 4             |
| 6    | 1 semana    | Sequencial                                          | Todas                       |

**Timeline total estimada: 8-12 semanas**

---

## 11. Checklist Master

### ONDA 0

- [ ] TASK-000-01: README.md atualizado com Forseti e Mimir
- [ ] TASK-000-02: Versao Sindri corrigida e Módulo Bifrost Operator identificado
- [ ] TASK-000-03: Specs renomeadas (18 arquivos)
- [ ] TASK-000-04: Diretorios `docs/adrs/` criados (11 modulos)
- [ ] TASK-000-05: Diretorios `docs/stories/` criados (10 modulos)
- [ ] TASK-000-06: `.agents/DEPRECATED.md` criado

### ONDA 1

- [ ] ADR-BIF-001 a ADR-BIF-010 escritas (10 ADRs globais)
- [ ] ADR-SVA-001 a ADR-SVA-003 escritas (3 ADRs Svalinn)
- [ ] ADR-YGG-001 a ADR-YGG-003 escritas (3 ADRs Yggdrasil)
- [ ] ADR-HEI-001 a ADR-HEI-002 escritas (2 ADRs Heimdall)
- [ ] ADR-MUN-001 a ADR-MUN-002 escritas (2 ADRs Muninn)
- [ ] ADR-SIN-001 escrita (1 ADR Sindri)
- [ ] ADR-VAN-001 escrita (1 ADR Vanir)

### ONDA 2

- [ ] TASK-API-01: Svalinn specs preenchidas (OpenAPI + AsyncAPI + Protobuf)
- [ ] TASK-API-02: Yggdrasil specs preenchidas
- [ ] TASK-API-03: Vanir specs preenchidas
- [ ] TASK-API-04: Huginn specs preenchidas
- [ ] TASK-API-05: Muninn specs preenchidas
- [ ] TASK-API-06: Heimdall specs preenchidas
- [ ] TASK-API-07: Sindri specs preenchidas (CRDs)
- [ ] TASK-API-08: Brokkr specs preenchidas (CRDs)
- [ ] TASK-API-09: Forseti specs preenchidas
- [ ] TASK-API-10: Mimir specs preenchidas
- [ ] TASK-API-11: Bifrost Core specs preenchidas

### ONDA 3

- [ ] SVA-000: Epico + 6 Stories (Java/Quarkus)
- [ ] YGG-000: Epico + 7 Stories (Java/Quarkus)
- [ ] VAN-000: Epico + 7 Stories (Java/Quarkus)
- [ ] HEI-000: Epico + 6 Stories (Java/Quarkus)
- [ ] MIM-000: Epico + 6 Stories (Python/Spark)
- [ ] SIN-000: Epico + 6 Stories (Go Operator)
- [ ] BRK-000: Epico + 6 Stories (Go Operator)
- [ ] HUG-000: Epico + 6 Stories (Java/Quarkus)
- [ ] MUN-000: Epico + 8 Stories (Java/Quarkus)
- [ ] FOR-000: Epico + 7 Stories (Java/Quarkus)

### ONDA 4 — Rules

- [ ] `01-project.md` — ADAPTADO (Bifrost Platform)
- [ ] `02-java-coding.md` — MANTIDO (+ patterns modernos)
- [ ] `03-testing.md` — MANTIDO (+ Testcontainers)
- [ ] `04-iso8583-domain.md` — MOVIDO (Huginn/docs)
- [ ] `05-architecture.md` — ADAPTADO (Cellular + Hexagonal)
- [ ] `06-git-workflow.md` — ADAPTADO (11 modulos)
- [ ] `07-infrastructure.md` — ADAPTADO (Multi-cloud)
- [ ] `08-configuration.md` — MANTIDO (Quarkus Config)
- [ ] `09-cross-module.md` — NOVO
- [ ] `10-database-design.md` — ADAPTADO (YugabyteDB)
- [ ] `11-api-design.md` — ADAPTADO (gRPC)
- [ ] `12-observability.md` — ADAPTADO
- [ ] `13-devops.md` — ADAPTADO
- [ ] `14-security.md` — ADAPTADO
- [ ] `15-kubernetes.md` — ADAPTADO
- [ ] `16-documentation.md` — NOVO
- [ ] `17-cellular-architecture.md` — NOVO
- [ ] `18-compliance.md` — NOVO
- [ ] `19-release-process.md` — NOVO
- [ ] `20-k8s-operators.md` — NOVO (Regras Go para Operators)

### ONDA 4 — Skills

- [ ] `feature-lifecycle/` — ENRIQUECIDA
- [ ] `java-impl/` — EXPANDIDA (multi-modulo)
- [ ] `java-maven/` — EXPANDIDA
- [ ] `java-test/` — EXPANDIDA
- [ ] `java-debug/` — MANTIDA
- [ ] `git-workflow/` — EXPANDIDA
- [ ] `observability/` — EXPANDIDA
- [ ] `api-design/` — EXPANDIDA
- [ ] `database/` — EXPANDIDA
- [ ] `dev-setup/` — EXPANDIDA
- [ ] `write-adr/` — NOVA
- [ ] `write-foundation-story/` — NOVA
- [ ] `audit-consistency/` — NOVA
- [ ] `validate-api-spec/` — NOVA
- [ ] `k8s-operator/` — NOVA (Sindri/Brokkr)
- [ ] `deploy/` — NOVA

### ONDA 4 — Agents

- [ ] `architect.md` — ENRIQUECIDO
- [ ] `java-developer.md` — ENRIQUECIDO (Bifrost Platform)
- [ ] `k8s-operator-developer.md` — NOVO (Sindri/Brokkr)
- [ ] `api-designer.md` — EXPANDIDO
- [ ] `database-engineer.md` — EXPANDIDO
- [ ] `database-reviewer.md` — EXPANDIDO
- [ ] `devops-engineer.md` — EXPANDIDO
- [ ] `observability-engineer.md` — EXPANDIDO
- [ ] `qa-reviewer.md` — EXPANDIDO
- [ ] `security-reviewer.md` — EXPANDIDO
- [ ] `tech-lead.md` — EXPANDIDO
- [ ] `documentation-architect.md` — NOVO
- [ ] `cross-module-reviewer.md` — NOVO
- [ ] `settlement-specialist.md` — NOVO
- [ ] `protocol-specialist.md` — NOVO

### ONDA 4 — Reconciliacao

- [ ] `.agents/personas/` mescladas em `.claude/agents/`
- [ ] `.agents/skills/` absorvidas em `.claude/skills/`
- [ ] `.agents/DEPRECATED.md` criado
- [ ] `settings.local.json` atualizado para Java + Go/Operators

### ONDA 5

- [ ] TASK-CC-01: Timeout Registry
- [ ] TASK-CC-02: Glossario Unificado
- [ ] TASK-CC-03: Matriz de Compatibilidade
- [ ] TASK-CC-04: Diagrama de Dependencias (Mermaid)
- [ ] TASK-CC-05: ARCHITECTURE-OVERVIEW.md atualizados (11 modulos)
- [ ] TASK-CC-06: Security Docs cross-referenced

### ONDA 6

- [ ] TASK-VAL-01: ADR Reference Scanner executado
- [ ] TASK-VAL-02: ADR Validator executado
- [ ] TASK-VAL-03: Consistency Validator executado
- [ ] TASK-VAL-04: Golden Template Validator executado
- [ ] TASK-VAL-05: Service Catalog gerado
- [ ] TASK-VAL-06: Specs de API validadas
- [ ] TASK-VAL-07: Coerencia do `.claude/` validada
- [ ] TASK-VAL-08: Revisao humana final

---

_Fim do Plano de Correcao v2.0.0 (Java/Quarkus First Edition)_
_Total estimado: 8-12 semanas de trabalho de documentacao_
_~200+ artefatos a criar/adaptar/migrar_
_Base: `.claude/` enriquecida para Bifrost Platform_
