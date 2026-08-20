---
id: SPEC-002
title: Golden Templates e Padrões de Engenharia
phase: 0
services: [transversal]
depends_on: []
status: ready
sources:
  - v1/.templates/golden-template-go.md
  - v1/.templates/golden-template-api-contracts.md
  - v1/.templates/golden-template-messaging-rabbitmq.md
  - v1/.templates/golden-template-k8s.md
  - v1/.templates/golden-template-terraform.md
  - v1/.templates/golden-template-iac.md
  - v1/.templates/golden-template-observability-otel.md
  - v1/Bifrost/docs/components/bifrost-core.md
  - v1/.patterns/components.md
v2_refs:
  - v2/02-padroes-globais.md
  - v2/README.md
---

# SPEC-002 — Golden Templates e Padrões de Engenharia

## 1. Objetivo

Consolidar os golden templates de engenharia do Bifrost, atualizados do legado v1 para a arquitetura v2: template **Go 1.22+** para os Operators (Sindri, Brokkr), template **Java 21/Quarkus 3.x** (novo — o legado só cobria Go) para os serviços core (Huginn, Vanir, Svalinn, Heimdall), contratos **OpenAPI 3.0 + AsyncAPI/Kafka** (reescrevendo o template RabbitMQ para Kafka), templates **K8s/Helm, Terraform e OTel** harmonizados com `v2/02-padroes-globais.md`, e a **common lib** (shared kernel) inspirada no `bifrost-core`. gRPC foi **excluído** (removido no SAD v4.0.0/v6.0.0).

## 2. Valor de Negócio

- **Problema:** sem templates canônicos, cada serviço novo diverge em estrutura, contratos, telemetria e segurança; o legado referencia tecnologias removidas (gRPC, RabbitMQ, YugabyteDB, MinIO) e induz agentes de IA a gerar código incompatível com a v2.
- **Beneficiários:** desenvolvedores (scaffolding pronto), revisores (padrão único de review), SRE (serviços homogêneos para operar), agentes de IA (fonte de verdade para geração de código).
- **Métrica de sucesso:** um serviço-esqueleto gerado a partir dos templates passa o pipeline de CI completo (build, testes, lint, imagem, chart) sem intervenção manual.

## 3. Escopo

1. **Golden Template Go 1.22+** (Sindri/Brokkr) — herdado de `golden-template-go.md` com remoção de gRPC:
   - Arquitetura fixa DDD + Hexagonal (Ports & Adapters) + CQRS: `internal/domain` (sem imports externos), `internal/app/{command,query}`, `internal/adapter/{http,db,messaging,cache,k8s}`, `internal/platform/{config,logging,metrics,tracing}`;
   - `pgx v5 + sqlc` para PostgreSQL; controller-runtime para Operators; config por ENV; Dockerfile multi-stage distroless non-root; probes `/health/live` e `/health/ready`;
   - Política de testes: unitário obrigatório em `domain` e `app` (≥ 90%), integração com testcontainers-go nos adapters, cobertura global ≥ 80%;
   - Estrutura de diretórios gerada pelo scaffold (evolução do legado, diretórios `grpc/` e `api/proto/` **eliminados**):

   ```text
   bifrost-<service>/
   ├── cmd/{api,worker}/main.go        # wiring only
   ├── internal/
   │   ├── domain/<aggregate>/         # model.go, events.go, repository.go, service.go
   │   ├── app/{command,query}/
   │   ├── adapter/{http,db/sqlc,messaging,cache,k8s}/
   │   └── platform/{config,logging,metrics,tracing}/
   ├── api/{openapi,asyncapi}/<service>.yaml
   ├── db/migrations/                  # golang-migrate
   ├── build/Dockerfile                # multi-stage distroless non-root
   ├── infra/helm/bifrost-<service>/   # chart do §3.5
   ├── .github/workflows/ci.yml        # pipeline de referência (§3.10)
   ├── go.mod / go.sum
   └── Makefile                        # build, lint, test, coverage, image
   ```
2. **Golden Template Java 21 / Quarkus 3.17.x** (Huginn/Vanir/Svalinn/Heimdall) — **novo**, equivalente estrutural ao template Go:
   - Pacotes `domain` / `application` (commands/queries) / `adapter` (REST via JAX-RS + SmallRye OpenAPI, persistence via Panache/JDBC, messaging via SmallRye Reactive Messaging Kafka, cache Dragonfly) / `platform`;
   - `quarkus-logging-json`, Micrometer + OTel, health via SmallRye Health;
   - Testes: JUnit 5 + Mockito + AssertJ, `@QuarkusTest` + Testcontainers (PostgreSQL, Kafka, Dragonfly), Pact para contratos REST — mesmos alvos de cobertura da estratégia de testes v2 §2.9 (domínio ≥ 80%, global ≥ 80%, todos os adapters com teste de integração);
   - Estrutura de diretórios gerada pelo scaffold (paridade 1:1 com o Go):

   ```text
   bifrost-<service>/
   ├── src/main/java/io/bifrost/<service>/
   │   ├── domain/<aggregate>/         # entidades, eventos, interfaces de repositório
   │   ├── application/{command,query}/
   │   ├── adapter/{rest,persistence,messaging,cache}/
   │   └── platform/{config,logging,metrics,tracing}/
   ├── src/main/resources/{application.yaml,db/migration/}   # Flyway
   ├── src/test/java/                  # unit + @QuarkusTest/Testcontainers + pact/
   ├── api/{openapi,asyncapi}/<service>.yaml
   ├── src/main/docker/Dockerfile.jvm  # UBI-minimal non-root
   ├── infra/helm/bifrost-<service>/
   ├── .github/workflows/ci.yml
   └── pom.xml                         # BOM Quarkus 3.17.x pinado
   ```
3. **Contratos de API (REST + eventos)** — evolução de `golden-template-api-contracts.md`:
   - REST: path `/api/v1/<recurso>`, envelope `{data, error, meta}`, paginação `limit + cursor`, header `Idempotency-Key` obrigatório em criações sensíveis, arquivos em `api/openapi/<service>.yaml`;
   - Eventos: contratos **AsyncAPI** em `api/asyncapi/<service>.yaml`; tópicos **exclusivamente do catálogo canônico** (§3.4 — nomes `bifrost.<contexto>.<agregado>`, ex.: `bifrost.payments.transactions`); o nome do evento vai no campo `event_type` do envelope (PascalCase, ex.: `TransactionAuthorized`, `MerchantCreated`), nunca no nome do tópico; campo `version` obrigatório, consumidores tolerantes a campos extras;
   - **gRPC excluído**: a seção gRPC do template legado é descartada; comunicação síncrona é exclusivamente REST/JSON (ADRs v2).
4. **Golden Template Mensageria Kafka** — reescrita do `golden-template-messaging-rabbitmq.md` (regras boas preservadas, transporte trocado):

   | Conceito legado (RabbitMQ) | Padrão v2 (Kafka 3.7 KRaft) |
   | :-- | :-- |
   | Exchange `bifrost.<bc>.<service>.exchange` | Tópico do **catálogo canônico** `bifrost.<contexto>.<agregado>` (lista fechada abaixo) |
   | Queue por propósito | Consumer group `bifrost.<bc>.<service>.<propósito>` |
   | `<queue>.dlq` | Dead-letter topic `<tópico>.dlt` |
   | Fila de retry com TTL | Tópicos de retry escalonados `<tópico>.retry.5s`, `.retry.1m`, `.retry.10m` (backoff sem bloquear a partição) |
   | Headers `x-retry-count`, `x-first-failure-timestamp` | Mantidos como headers Kafka |
   | Headers de correlação | Mantidos: `x-correlation-id`, `x-causation-id`, `x-tenant-id`, `x-stamp-id`, `traceparent` (nunca inventar nomes alternativos) |
   | Criação de filas em runtime proibida | Tópicos declarados apenas via Terraform/Helm; código valida existência e falha claro |

   - **Catálogo canônico de tópicos** (lista fechada; criar tópico fora dela exige atualizar este catálogo por PR):

   | Tópico | Eventos (`event_type`) | Chave de partição |
   | :-- | :-- | :-- |
   | `bifrost.masterdata.changes` | `MasterDataChanged`, `MerchantCreated`, `HomeAssigned` | `merchant_id` |
   | `bifrost.security.certs` | `CertificateIssued`, `CertificateRevoked` | `device_id` |
   | `bifrost.security.crl` | `CRLPublished`, `EmergencyCertRevoked` | `ca_id` |
   | `bifrost.security.artifacts` | `ArtifactSigned`, `ArtifactRevoked` | `artifact_type` |
   | `bifrost.infra.stamps` | `StampReady` | `stamp_id` |
   | `bifrost.infra.cells` | `CellUp` | `cell_id` |
   | `bifrost.payments.transactions` | `TransactionAuthorized`, `TransactionConfirmed`, `TransactionReversed`... (stream transacional → Reporting) | `merchant_id` |
   | `bifrost.reconciliation` | `ReconciliationBatchClosed`, `ReconciliationDivergenceFound` | `merchant_id` |

   Variantes como `bifrost.topology.*`, `bifrost.recon.*` ou `bifrost.payments.transaction.authorized` são **proibidas** (verificado no gate do §3.10). Sufixos operacionais permitidos por tópico: `.dlt`, `.retry.5s`, `.retry.1m`, `.retry.10m`.
   - **Chave de partição:** obrigatória, fixada por tópico na tabela acima e declarada no AsyncAPI — garante ordenação por agregado;
   - **Envelope de mensagem** (herdado e versionado; `event_type` em PascalCase):

   ```json
   {
     "event_id": "uuid",
     "event_type": "TransactionAuthorized",
     "version": 1,
     "occurred_at": "2026-01-01T12:34:56Z",
     "data": { "payment_id": "pay_123", "merchant_id": "mer_0001", "amount": 1000, "currency": "BRL" },
     "metadata": {
       "tenant_id": "tenant-1",
       "stamp_id": "br-south-1",
       "correlation_id": "corr-123",
       "causation_id": "evt-999"
     }
   }
   ```

   - Consumers: idempotentes (dedup por `event_id`), commit manual após processamento, worker pool sem bloquear o poll loop, logs sem dados sensíveis sempre com `correlation_id`/`event_id`/`trace_id`.
5. **Golden Template K8s/Helm** — herdado de `golden-template-k8s.md`: chart em `infra/helm/bifrost-<service>/`, labels `bifrost.io/{bounded-context,service,stamp,tenant-mode}`, Pod Security Standard `restricted` (non-root UID 1000, `readOnlyRootFilesystem`, seccomp `RuntimeDefault`, capabilities drop ALL), NetworkPolicy default-deny, HPA + PDB, External Secrets, ServiceMonitor; porta gRPC removida do `values.yaml`. Estrutura do chart:

   ```text
   infra/helm/bifrost-<service>/
   ├── Chart.yaml                      # version/appVersion SemVer
   ├── values.yaml                     # image, resources, HPA, probes (sem porta gRPC)
   ├── values-{dev,staging,prod}.yaml
   └── templates/
       ├── deployment.yaml             # securityContext restricted
       ├── service.yaml
       ├── ingress.yaml
       ├── hpa.yaml / pdb.yaml
       ├── networkpolicy.yaml          # default-deny + allows explícitos
       ├── externalsecret.yaml
       └── servicemonitor.yaml
   ```
6. **Golden Template Terraform** — herdado de `golden-template-terraform.md` com módulos de dados atualizados: `modules/yugabyte` → `modules/postgres-cnpg` (CRDs CloudNativePG), `modules/rabbitmq` → `modules/kafka` (Strimzi/StatefulSet KRaft + tópicos declarativos), `modules/object-storage` (MinIO) **removido**; demais regras preservadas (backend remoto com locking, ambientes por diretório e não por workspace, variáveis padrão `environment/bounded_context/service_name/stamp/owner/cost_center/data_classification`, `common_tags`). Detalhamento da estrutura IaC na **SPEC-003**.
7. **Golden Template Observabilidade OTel** — herdado de `golden-template-observability-otel.md`, harmonizado com v2 §2.4: `service.name = bifrost-<bc>-<service>`, métricas `bifrost_<bc>_<service>_<métrica>` com método RED, atributos obrigatórios (`bifrost.stamp`, `bifrost.tenant_id`, etc.), propagação W3C `traceparent` do Muninn até conectores ISO 8583, export OTLP → Collector → Prometheus/Thanos + Tempo/Jaeger + Loki; atributos `rpc.*` (gRPC) removidos.
8. **Common libs (shared kernel)** — `bifrost-common` em Go e Java, inspirada no legado `bifrost-core` (sem Protobuf/interceptors gRPC):
   - Envelope REST e fábrica de erros (catálogo `code/message/details`, mapeado de RFC 7807);
   - Idempotência com Dragonfly: hash `(client_id, idempotency_key)` → `SETNX lock "PROCESSING" EX 30s`; em duplicata durante processamento retorna `409 Conflict`; resultado cacheado com TTL 24h;
   - Utilitários criptográficos ECDSA NIST P-256, assinatura ASN.1 DER, SHA-256 (usados por Heimdall, Svalinn, Muninn);
   - Config padrão por ENV: `LOG_LEVEL`, `BIFROST_REGION`, `BIFROST_ENV`, `OTEL_EXPORTER_OTLP_ENDPOINT`, `VAULT_ADDR`;
   - Filtros/middlewares HTTP: correlação, logging, métricas (chain Context → Log → Metrics → Auth → Trace).
8b. **Common lib — layout dos repositórios** `bifrost-common-go` e `bifrost-common-java`: módulos `envelope/` (REST + eventos), `errors/` (catálogo), `idempotency/` (Dragonfly), `crypto/` (ECDSA P-256, ASN.1 DER, SHA-256), `config/`, `middleware/` (chain Context → Log → Metrics → Auth → Trace); versionamento SemVer com tag Git e publicação em registry interno.
9. **Scaffold CLI** (`bifrost new service --lang go|java --name <nome>`) que gera o serviço-esqueleto a partir dos templates, com pipeline CI incluso; flags: `--lang` (obrigatória), `--name` (obrigatória, kebab-case), `--bounded-context`, `--with-consumer` (adapter Kafka consumer). Saída: repositório completo que passa o CI sem edição manual.
10. **Checklist de conformidade verificável em CI** (gate bloqueante do pipeline de referência, incluído em todo serviço gerado):

   | # | Verificação | Ferramenta | Bloqueante |
   | :-- | :-- | :-- | :-- |
   | C1 | `domain` sem imports de framework/adapter; `app` só depende de `domain`; sem dependência cíclica | `go-arch-lint` (Go) / ArchUnit (Java) | Sim |
   | C2 | Cobertura: `domain`+`app` ≥ 90% (Go) / domínio ≥ 80% (Java); global ≥ 80% | `go test -cover` / JaCoCo | Sim |
   | C3 | Contrato OpenAPI presente, válido e lintado (envelope `{data,error,meta}`, paginação `limit+cursor`) | Spectral (ruleset Bifrost) | Sim |
   | C4 | Contrato AsyncAPI presente; tópicos ∈ catálogo canônico §3.4; chave de partição declarada | AsyncAPI CLI + script `check-topics` | Sim |
   | C5 | Denylist de stack removida: sem dependências/importes/strings de gRPC, Protobuf transporte, RabbitMQ, YugabyteDB, MinIO | script `check-forbidden-stack` (grep de manifests + `go.mod`/`pom.xml`) | Sim |
   | C6 | Dockerfile multi-stage, non-root, distroless/UBI-minimal; imagem ≤ 250 MB (Java) / ≤ 30 MB (Go) | hadolint + inspeção de imagem | Sim |
   | C7 | Imagem sem CVE crítico/alto | Trivy | Sim (crítico) / warning (alto) |
   | C8 | Chart Helm instala com PSS `restricted` e NetworkPolicy default-deny | `helm lint` + `kubeconform` + Gatekeeper dry-run | Sim |
   | C9 | Logs JSON com `trace_id`/`correlation_id`; denylist de campos sensíveis (PAN, CVV, tokens) | lint de logging da common lib (SAST — regra da SPEC-004) | Sim |
   | C10 | Headers Kafka obrigatórios (`x-correlation-id`, `x-causation-id`, `x-tenant-id`, `x-stamp-id`, `traceparent`) presentes na produção de eventos | teste de integração do template | Sim |

## 4. Fora de Escopo

- Estrutura completa de IaC multi-cloud, camadas e bootstrapping → **SPEC-003**.
- Checklist de segurança como gate de CI/PR → **SPEC-004**.
- Templates de dialeto ISO 8583 e SDK Muninn → Fases 1 e 4.
- Migração de código legado existente para os novos templates (só serviços novos nesta fase).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Serviço/Infra v2 | Stack declarada no SAD v6.0.0 (Java 21, Quarkus 3.17.x, Go 1.22, Kafka 3.7, PostgreSQL 16, Dragonfly) | Versões fixadas nos templates |
| Spec | SPEC-001 (recomendada, não bloqueante) | Ambiente local para validar o serviço-esqueleto |

## 6. Arquitetura e Design

Estrutura hexagonal comum às duas linguagens:

```mermaid
graph LR
    subgraph Servico ["Serviço Bifrost (Go ou Java)"]
        direction LR
        HTTP["adapter/http<br/>REST + OpenAPI"] --> APP["app<br/>commands / queries"]
        MSG["adapter/messaging<br/>Kafka producer/consumer"] --> APP
        APP --> DOM["domain<br/>entidades, eventos,<br/>interfaces de repositório"]
        APP --> DB["adapter/db<br/>pgx+sqlc / Panache"]
        APP --> CACHE["adapter/cache<br/>Dragonfly L2"]
        PLAT["platform<br/>config, logging,<br/>metrics, tracing"] -.cross-cutting.-> HTTP & APP & DB & MSG
    end
    DB --> PG[("PostgreSQL 16<br/>CloudNativePG")]
    MSG --> KAFKA[["Kafka 3.7 KRaft"]]
    CACHE --> DF[("Dragonfly")]
    PLAT --> OTEL["OTel Collector"]
```

Regras fundamentais (válidas para Go e Java):

1. `domain` não importa framework, DB, HTTP nem Kafka; `app` depende só de `domain`; adapters implementam os ports.
2. CQRS obrigatório — commands e queries em pacotes separados.
3. Todo I/O externo com `context.Context` (Go) / timeouts declarados (Java).
4. Proibido dependência cíclica; proibido logar PAN, CVV, chaves ou tokens.
5. Runtime por serviço segue v2 §2.1: Java 21/Quarkus para serviços core; Go 1.22 **apenas** para Operators K8s.

## 7. Contratos

- **REST:** todos os serviços expõem `api/openapi/<service>.yaml` (OpenAPI 3.0) com envelope `{data, error, meta}`, paginação `limit+cursor` e `Idempotency-Key`. Formato normativo do envelope:

  Sucesso (`200`/`201`):

  ```json
  {
    "data": { "payment_id": "pay_123", "status": "authorized" },
    "error": null,
    "meta": { "correlation_id": "corr-123", "next_cursor": null }
  }
  ```

  Erro (`4xx`/`5xx`, mapeado de RFC 7807 pelo catálogo da common lib):

  ```json
  {
    "data": null,
    "error": {
      "code": "VALIDATION_ERROR",
      "message": "amount must be a positive integer",
      "details": [{ "field": "amount", "reason": "negative_value" }]
    },
    "meta": { "correlation_id": "corr-123" }
  }
  ```

  Catálogo mínimo de códigos HTTP do template: `200` consulta, `201` criação, `400 VALIDATION_ERROR`, `401 UNAUTHENTICATED`, `403 FORBIDDEN`, `404 NOT_FOUND`, `409 IDEMPOTENCY_CONFLICT`, `422 BUSINESS_RULE_VIOLATION`, `429 RATE_LIMITED`, `500 INTERNAL_ERROR`, `503 DEPENDENCY_UNAVAILABLE`.

- **Eventos Kafka:** todos os produtores/consumidores declaram `api/asyncapi/<service>.yaml` (AsyncAPI 2.x): tópico do catálogo canônico, chave de partição, headers obrigatórios e schema do envelope (§3.4). Trecho de referência:

  ```yaml
  channels:
    bifrost.payments.transactions:
      publish:
        bindings:
          kafka: { key: { type: string, description: "merchant_id" } }
        message:
          name: TransactionAuthorized
          payload:
            $ref: "#/components/schemas/BifrostEnvelope"   # event_id, event_type, version, occurred_at, data, metadata
  ```

- **ISO 8583:** N/A nesta spec — contratos ISO ficam na Fase 1 ([`v3/referencias/iso8583/`](../referencias/iso8583/)).

## 8. Modelo de Dados

N/A como feature (templates não possuem dados próprios — justificativa: esta spec entrega padrões, não um serviço com estado). O template de persistência padroniza e o scaffold gera a migration de referência `V001__baseline.sql` (Flyway no Java, golang-migrate no Go) em `db/migrations/`, que materializa o modelo append-only de v2 §2.2:

```sql
CREATE TABLE <aggregate>_events (
    id              UUID PRIMARY KEY,
    idempotency_key TEXT UNIQUE NOT NULL,
    event_type      TEXT NOT NULL,
    payload         JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_<aggregate>_events_created_at ON <aggregate>_events (created_at);
REVOKE UPDATE, DELETE ON <aggregate>_events FROM app_rw;  -- imutabilidade via RBAC
```

Regras fixas: PK `UUID`; `idempotency_key UNIQUE`; `created_at TIMESTAMPTZ`; proibição de UPDATE/DELETE via RBAC; todo índice novo justificado no PR da migration.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- Scaffold gera serviço que sobe em < 10s (JVM) / < 1s (Go) no ambiente da SPEC-001.
- Imagens: distroless/UBI-minimal, non-root, < 250 MB (Java JVM) / < 30 MB (Go).
- Pipeline CI do esqueleto completo em < 10 min.

## 10. Segurança

- Dockerfiles non-root + `readOnlyRootFilesystem`; scan Trivy/Snyk no CI do template.
- Segredos exclusivamente via External Secrets/Vault — nunca em `values.yaml`, ENV commitada ou código.
- Common lib impõe sanitização de logs (denylist de campos sensíveis) e headers de correlação.
- mTLS de workload (SPIFFE/SPIRE + cert-manager) pré-configurado nos charts; ameaças e gates detalhados na **SPEC-004**.

## 11. Observabilidade

- Todo serviço gerado nasce com: métricas RED em `/metrics` (`/q/metrics` no Quarkus) + ServiceMonitor; logs JSON com `trace_id`, `merchant_id`, `device_id`, `stamp_id`; traces OTLP com propagação `traceparent`; dashboards mínimos (latência p50/p95/p99, taxa de erro, consumer lag) provisionados pelo chart.
- Alertas mínimos incluídos no template (PrometheusRule provisionada pelo chart): taxa de 5xx > 1% por 5 min; p95 acima do SLO declarado do serviço por 10 min; mensagens em `.dlt` > 0 por 5 min; consumer lag > 5 s por 5 min (SLO v2 §2.8); pod em CrashLoopBackOff > 3 restarts em 10 min.

## 12. Critérios de Aceite

```gherkin
Cenário: Serviço-esqueleto Go passa o CI
  Dado o scaffold "bifrost new service --lang go --name forge-worker"
  Quando o pipeline de CI é executado no serviço gerado
  Então build, lint, testes unitários e de integração passam sem alteração manual
  E a imagem distroless non-root é gerada e o chart Helm instala no cluster da SPEC-001

Cenário: Serviço-esqueleto Java/Quarkus passa o CI
  Dado o scaffold "bifrost new service --lang java --name sample-core"
  Quando o pipeline de CI é executado no serviço gerado
  Então os testes @QuarkusTest com Testcontainers (PostgreSQL, Kafka, Dragonfly) passam
  E o endpoint /api/v1 responde com envelope {data, error, meta} e OpenAPI publicado

Cenário: Mensageria Kafka conforme o template
  Dado o serviço-esqueleto publicando um evento de domínio
  Quando o evento TransactionAuthorized é produzido no tópico "bifrost.payments.transactions"
  Então a mensagem contém o envelope com event_id, event_type, version, occurred_at, data e metadata
  E os headers x-correlation-id, x-causation-id, x-tenant-id, x-stamp-id e traceparent estão presentes
  E a chave de partição é o merchant_id declarado no AsyncAPI

Cenário: Retry e DLT sem bloqueio de partição
  Dado um consumer do esqueleto que falha ao processar uma mensagem
  Quando as tentativas nos tópicos de retry escalonados se esgotam
  Então a mensagem é publicada no tópico ".dlt" com x-retry-count preenchido
  E o consumo das demais mensagens da partição original não é bloqueado

Cenário: Idempotência via common lib
  Dado duas requisições POST idênticas com o mesmo Idempotency-Key
  Quando a segunda chega enquanto a primeira ainda está em processamento
  Então a segunda recebe 409 Conflict
  E após a conclusão, repetições retornam a mesma resposta armazenada por 24 horas

Cenário: gRPC ausente do stack-alvo
  Dado qualquer serviço gerado pelos templates
  Quando o código e os contratos são inspecionados no CI (verificação C5)
  Então não existe dependência, porta ou contrato gRPC/Protobuf de transporte

Cenário: Violação de arquitetura bloqueia o CI
  Dado um serviço gerado em que um arquivo de domain importa o driver pgx (ou JPA)
  Quando o pipeline executa a verificação C1 (lint de arquitetura)
  Então o pipeline falha apontando o arquivo e a dependência ilegal
  E o merge permanece bloqueado até a correção

Cenário: Tópico fora do catálogo canônico é rejeitado
  Dado um AsyncAPI declarando o tópico "bifrost.payments.transaction.authorized"
  Quando o pipeline executa a verificação C4 (check-topics)
  Então o pipeline falha listando o tópico inválido e o nome canônico esperado (bifrost.payments.transactions)

Cenário: Cobertura abaixo do alvo falha o CI
  Dado um serviço gerado cuja cobertura de domain cai para 85% (alvo Go: 90%)
  Quando o pipeline executa a verificação C2
  Então o pipeline falha reportando a cobertura medida e o alvo exigido
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1** | Template Go (porte do legado, remoção de gRPC, adapter Kafka, árvore §3.1) | **M** | ADRs v2 de remoção de gRPC/RabbitMQ confirmados Final | Esqueleto Go compila, testes passam, imagem ≤ 30 MB non-root |
| **S2** | Template Java/Quarkus 3.17.x (novo) com paridade estrutural (árvore §3.2) | **G** | S1 mesclada (paridade validável) | Esqueleto Java com `@QuarkusTest` + Testcontainers verde; imagem ≤ 250 MB |
| **S3** | Golden template Kafka (catálogo canônico, retry/DLT, envelope) + contratos OpenAPI/AsyncAPI + ruleset Spectral/`check-topics` | **M** | Catálogo de tópicos §3.4 aprovado pelo time de plataforma | Cenários "Mensageria", "Retry e DLT" e "Tópico fora do catálogo" do §12 verdes |
| **S4** | Common lib `bifrost-common` (Go e Java): envelope, erros, idempotência, crypto, config, middlewares | **G** | S1 e S2 mescladas (interfaces estáveis) | Cenário "Idempotência" do §12 verde; libs publicadas com SemVer no registry interno |
| **S5** | Templates K8s/Helm e OTel harmonizados + verificações C6–C10 no pipeline de referência | **M** | S1–S2 mescladas; policies da SPEC-004 disponíveis em draft | `helm lint`/kubeconform/Gatekeeper dry-run verdes; alertas do §11 provisionados |
| **S6** | Scaffold CLI `bifrost new service` + pipeline CI de referência completo (C1–C10) | **M** | S1–S5 mescladas | Cenários "Serviço-esqueleto Go/Java passam o CI", "Violação de arquitetura" e "Cobertura abaixo do alvo" do §12 verdes sem intervenção manual |

- **DoR global:** versões da stack congeladas (Java 21, Quarkus 3.17.x, Go 1.22, Kafka 3.7, PostgreSQL 16, Dragonfly 1.21.1); ADRs v2 (remoção de gRPC/RabbitMQ) confirmados como Final.
- **DoD global:** todos os cenários do §12 verdes no CI; SPEC-001 executa o fluxo mockado usando o serviço-esqueleto; documentação dos templates publicada em `v3/fase-0-fundacao/` e referenciada pelo scaffold.

## 14. Referências

- Fontes legadas transformadas: [`v1/.templates/golden-template-go.md`](../../v1/.templates/golden-template-go.md), [`v1/.templates/golden-template-api-contracts.md`](../../v1/.templates/golden-template-api-contracts.md), [`v1/.templates/golden-template-messaging-rabbitmq.md`](../../v1/.templates/golden-template-messaging-rabbitmq.md) (reescrito para Kafka), [`v1/.templates/golden-template-k8s.md`](../../v1/.templates/golden-template-k8s.md), [`v1/.templates/golden-template-terraform.md`](../../v1/.templates/golden-template-terraform.md), [`v1/.templates/golden-template-iac.md`](../../v1/.templates/golden-template-iac.md), [`v1/.templates/golden-template-observability-otel.md`](../../v1/.templates/golden-template-observability-otel.md), [`v1/Bifrost/docs/components/bifrost-core.md`](../../v1/Bifrost/docs/components/bifrost-core.md), [`v1/.patterns/components.md`](../../v1/.patterns/components.md)
- Documentos v2 relacionados: [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md), [`v2/README.md`](../../v2/README.md), [`v2/adrs/decisoes-arquiteturais.md`](../../v2/adrs/decisoes-arquiteturais.md)
