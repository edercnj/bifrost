# Forge × Bifrost v3 — Análise de Lacunas de Arquitetura e Plano de Habilitação

> **Pergunta respondida:** cada spec do `v3/` declara elementos de arquitetura de software. Quais
> deles o **Forge** (`edercnj/forge`, branch `develop`) **ainda não sabe representar, escolher,
> gerar, testar ou barrar** — e o que precisa ser acrescentado ao Forge para que ele consiga
> desenvolver o Bifrost.
>
> **Escopo:** este documento **não altera nenhuma spec**. É um documento de ferramental: entrada
> para o backlog do repositório `forge`.
>
> **Baseline analisada:** Bifrost `v3` em `22a68ce` (23 specs, 22 `ready` + SPEC-043 `future`) ×
> Forge `develop` em `53fb54ca9` (monólito modular hexagonal, 16 módulos no reator + `forge-ui`).

---

## 1. Método

1. Extraiu-se de cada uma das 23 specs o conteúdo das seções **6 (Arquitetura e Design)**,
   **7 (Contratos)**, **8 (Modelo de Dados)**, **9 (RNF)**, **10 (Segurança)**, **11
   (Observabilidade)** e **13 (Plano de Entrega)** — o conjunto de elementos de arquitetura
   efetivamente declarados.
2. Cada elemento foi confrontado com a capacidade correspondente do Forge, buscando **evidência
   executável** (enum, schema, adapter, catálogo de asset, comando da CLI) — não prosa de
   documentação.
3. Cada divergência virou uma lacuna `G-nn` com evidência, severidade e specs bloqueadas.

**Critério de severidade:**

| Severidade | Significado |
| :-- | :-- |
| **Bloqueante** | O Forge não consegue sequer *nomear* o artefato; a spec não entra na cadeia. |
| **Grave** | O Forge nomeia, mas gera/valida errado ou não valida nada — produz dívida silenciosa. |
| **Moderada** | Existe caminho manual aceitável; o Forge não automatiza nem barra. |

---

## 2. Veredito executivo

O Forge já tem **a espinha certa** para o Bifrost: cadeia Product-First com gate humano,
plano de arquitetura com **mapa multi-repo**, jornada de feature S1–S7, loop TDD com RED/GREEN
estrito, merge train topológico, review workers, threat model como envelope tipado, política e
auditoria com hash chain, telemetria/FinOps. Nada disso precisa ser reinventado.

O que falta é **vocabulário e ferramental de execução**: o Forge hoje sabe, na prática, criar e
governar **uma aplicação backend Java/Maven/Spring** (mais frontend React/Angular no acervo de
patterns). O Bifrost é uma **plataforma poliglota de 11+ repositórios** — 7 serviços Java 21/Quarkus,
2 Operators K8s em Go, uma biblioteca de protocolo binário, um simulador TCP, um portal
Next.js, módulos Terraform/Crossplane/Helm e migrations PostgreSQL — governada por uma matriz de
gates de segurança que o Forge não consegue executar.

Os três pontos que mais doem, em ordem:

1. **O Forge só sabe *criar* repositório `java-maven`.** O enum `stack` do plano de arquitetura tem
   exatamente um valor. Operator Go, módulo Terraform, chart Helm e migrations não nascem.
2. **O acervo de conhecimento é da stack errada.** `backing-services-messaging-sqs-*` para uma
   plataforma cujo backbone é Kafka; `standards-language-java21-spring3` para uma plataforma
   Quarkus; `backing-services-secret-aws` para uma plataforma Vault; nada de Go, IaC, K8s
   operator, ISO 8583.
3. **As 23 specs já existem, refinadas, `ready`, e o Forge não tem porta de entrada para elas.**
   A cadeia começa em `project create` e produz conteúdo com worker; não há `import`. Sem isso,
   ou o conteúdo normativo é reescrito por IA (inaceitável — matriz de bits Cielo, DDL, RTO) ou o
   Forge é contornado.

**Total:** 16 lacunas — **7 bloqueantes**, 6 graves, 3 moderadas.

---

## 3. Inventário: o que cada spec declara × cobertura do Forge

Legenda: ✅ coberto · ⚠️ parcial · ❌ ausente.

### Fase 0 — Fundação

| Spec | Elementos de arquitetura declarados | Forge |
| :-- | :-- | :-- |
| **SPEC-001** Ambiente dev local | k3d + docker-compose (Kafka KRaft, Dragonfly, Vault, Keycloak, LocalStack), CloudNativePG via CRD, bootstrap de 8 tópicos canônicos + `.dlt`, `dev-env.sh up\|down\|status\|nuke`, smoke script | ❌ `k3d`/`docker`/`helm`/`kubectl`/`kcat` fora do `ToolId`; `setup env` não modela ambiente efêmero de infra (G-03) |
| **SPEC-002** Golden templates | Hexagonal + CQRS obrigatório em **Go e Java**, envelope REST `{data,error,meta}`, `Idempotency-Key`, paginação `limit+cursor`, `api/openapi/<svc>.yaml` + `api/asyncapi/<svc>.yaml` normativos, catálogo canônico de tópicos, proibição de log de PAN/CVV | ⚠️ boundaries ArchUnit só para Java (G-02); ✅ validadores OpenAPI/AsyncAPI existem, mas orientados a *drift contra código*, não spec-first (G-08); ❌ catálogo canônico de tópicos não é gate (G-08) |
| **SPEC-003** IaC multi-cloud | Terraform-first (VPC/EKS/GKE/AKS/IAM/KMS/state backend), Crossplane (XStamp, XRDs), CAPI, Helm/ArgoCD, ordem de bootstrap em 7 fases, tfsec/tflint, 2 aprovadores em prod | ❌ Terraform/Crossplane/Helm/ArgoCD não são stack, nem tool, nem pattern (G-02, G-03, G-05) |
| **SPEC-004** Baseline de segurança | Risk register R-01…R-18, matriz MITRE ATT&CK por serviço, **matriz de gate de CI bloqueante** (Gatekeeper, ZAP baseline, Semgrep, Trivy, tfsec, DLP lint de log, Luhn sobre golden files), exceção formal com dono e expiração ≤ 30 dias | ⚠️ threat model existe como envelope tipado; ❌ nenhum adapter de scanner, nenhum registro de exceção com expiração (G-09) |

### Fase 1 — Núcleo ISO 8583 (`b8583`)

| Spec | Elementos declarados | Forge |
| :-- | :-- | :-- |
| **SPEC-010** Engine core | **Biblioteca** Java sem framework, sem I/O; `IsoPacker`/`IsoUnpacker`/`IsoCursor`, bitmap MSB-first, registry imutável, buffer pré-calculado, exceções que citam bit/posição e nunca valor | ❌ escopo `library` não existe (`ApplicationScope` = backend\|frontend\|mobile\|cli) (G-01); ❌ zero conhecimento ISO 8583 no acervo (G-15) |
| **SPEC-011** Dialetos | Herança de dialetos, schema JSON de dialeto, compat XML jPOS, `MaskProfile` PCI-DSS obrigatório no dump, MTI multi-versão | ❌ (G-01, G-08 — JSON Schema como artefato de contrato, G-15) |
| **SPEC-012** Dialeto Cielo | TLLV proprietário, matriz de obrigatoriedade por fluxo como **dado declarativo**, **24 golden files** hex com assert pack/unpack/roundtrip byte-a-byte, verificação Luhn no CI contra PAN real | ❌ tipo de teste "golden/conformance" não existe no motor TDD (G-10); ❌ scanner Luhn/PAN (G-09) |

### Fase 2 — Simulador

| Spec | Elementos declarados | Forge |
| :-- | :-- | :-- |
| **SPEC-020** Socket/Echo | Servidor **NIO TCP**, framing de 2 bytes big-endian, keep-alive, slowloris/read-timeout, `max-connections`, 100 conexões simultâneas, p99 < 1s | ❌ escopo de aplicação "serviço de protocolo binário" e teste de socket/concorrência (G-01, G-10) |
| **SPEC-021** Vendas 1200 | Regra dos Centavos determinística, RRN/Auth Code, idempotência por `ON CONFLICT`, 500 TPS | ⚠️ determinismo é forte no Forge; ❌ teste de carga 500 TPS (G-10) |
| **SPEC-022** Cancelamento/Pré-auth | Matching por DE 90, janela 24h, `SELECT ... FOR UPDATE`, máquina de estados PENDING→CAPTURED/EXPIRED/REVERSED, job `@Scheduled`, eventos append-only | ⚠️ máquinas de estado são nativas do Forge (Spine), mas para *seus* artefatos — não há gerador/validador de state machine de domínio (G-11) |
| **SPEC-023** Cadastro MID/TID | API Quarkus REST + SmallRye OpenAPI, `X-API-Key`, RFC 7807, cache in-memory TTL 5s, RULE-002 (precedência TID > MID) | ⚠️ Quarkus só como knowledge pack, não como framework da taxonomia (G-05) |
| **SPEC-024** Produtos especiais | Gramática TLV do DE 48, estratégias por perfil de MID, fórmula de recovery parcial, matriz PAT | ❌ (G-15) |

### Fase 3 — Control Plane

| Spec | Elementos declarados | Forge |
| :-- | :-- | :-- |
| **SPEC-030** Svalinn PKI | RA pattern (Core nunca detém chave), Vault PKI, CRL Base/Delta/Emergency push, OCSP, cert-manager ExternalIssuer, SPIFFE IDs, rotação por `kid`, TTL por role, retenção hot/cold, 11 métricas + 6 alertas nomeados | ❌ Vault/cert-manager/SPIFFE ausentes do acervo (G-05); ❌ métricas/alertas/dashboards como DoD verificável (G-11) |
| **SPEC-031** Vanir onboarding | Command pattern com `202 Accepted`, worker com `FOR UPDATE SKIP LOCKED`, backoff 1m→32m, `kafka_fallback` + drainer, `idempotency_key` sha256, job de reconciliação, LGPD sobre dados de sócios | ❌ padrões Kafka outbox/fallback/at-least-once/dedup não existem no acervo (só SQS) (G-05) |
| **SPEC-032** Cargas EMV/BIN/MCC | Versionamento por hash + época, escrita transacional (dado + versão + audit na mesma TX), invalidação atômica de cache L2 por evento, ETag/`If-None-Match`, ciclo de vida da CAPK | ❌ (G-05, G-13) |
| **SPEC-033** Sindri/Brokkr CRDs | **2 Operators Go**, CRDs `Stamp` e `Cell` com spec/status/conditions/finalizers, reconcile level-triggered idempotente, **Server-Side Apply** com field ownership, admission webhooks validating+mutating `failurePolicy: Fail`, leader election por Lease + lock em PG, Crossplane + CAPI, quotas derivadas por tier | ❌ **a maior lacuna isolada**: Go não é linguagem da taxonomia, operator não é escopo, CRD não é contrato, envtest/kuttl não é tipo de teste (G-01, G-02, G-05, G-10) |
| **SPEC-034** BFF + Portal | BFF Quarkus stateless, scatter-gather com falha parcial (timeout 2s), cache Caffeine, RBAC hierárquico por realm role, **Portal React/Next.js**, OIDC code flow + PKCE, CSP/CSRF/cookies | ⚠️ frontend React coberto no acervo; ❌ Next.js/SSR e Keycloak/OIDC não (G-05); ⚠️ repo poliglota backend+frontend (G-12) |
| **SPEC-035** Evacuação/ReHome | Soft Rehome, Watchdog com sinais Thanos, guardrails anti-cascata, two-person rule, **runbook numerado com RTO ≤ 10 min**, game day trimestral | ❌ runbook/DR/game-day como artefato com gate (G-11); ❌ teste de caos/DR (G-10) |

### Fase 4 — Gateway e Valor

| Spec | Elementos declarados | Forge |
| :-- | :-- | :-- |
| **SPEC-040** Homologação | Suíte e2e **matriz dialeto × caso**, < 10 min no CI, **flakiness < 1% em janela de 100 execuções**, asserts assíncronos com polling+deadline (nunca sleep), asserts em 3 planos (REST, `payment_events`, banco do simulador) | ❌ tipo de teste "e2e matricial com orçamento de flakiness" (G-10); ⚠️ o Forge proíbe `sleep()` nos *seus* testes — a regra precisa virar política exportável |
| **SPEC-041** Pré-auth/Captura | Extensão de máquina de estados sem alterar transições existentes, lock otimista, scheduler com lock distribuído por Cell, reuso de `pending_confirmations` | ⚠️ preservação de comportamento é doutrina do Forge; ❌ diff de máquina de estados como gate (G-11) |
| **SPEC-042** Transporte/Voucher/Sub-adquirência | Vertical derivada nunca enviada, `PARTIALLY_APPROVED` não-terminal, montagem de campos privados por dialeto | ❌ (G-15) |
| **SPEC-043** Liquidação (`future`) | Reporting plane, **CNAB 240/400 e ISO 20022 (`camt.053`/`camt.052`/`pain.002`)**, matching determinístico em 3 níveis, offset commit pós-persistência | ❌ parsers de arquivo posicional/ISO 20022 sem cobertura (G-15) |
| **SPEC-044** Dialetos/Parâmetros | Ciclo `DRAFT → STAGED → APPROVED` com 2º aprovador, assinatura JCS+ES256 do pacote, hot reload com warmup antes de drenar pool, `x-category` no JSON Schema separando estrutural × operacional, fail-safe | ⚠️ ciclo com aprovação humana é nativo do Forge; ❌ JSON Schema como artefato governado e assinatura de pacote (G-08) |

---

## 4. Catálogo de lacunas

### G-01 · Vocabulário de escopo de aplicação incompleto — **Bloqueante**

O Forge só sabe nomear cinco tipos de aplicação.

- **Evidência:** `forge-lifecycle/.../project/domain/ApplicationScope.java` → `BACKEND, FRONTEND, MOBILE_ANDROID, MOBILE_IOS, CLI`; `assets/patterns/taxonomy.yaml` → `platforms` com apenas `backend` e `frontend` `active`; `assets/schemas/envelopes/SCHEMA-Forge-ARCHITECTURE-PLAN-v1.json` → `repositories[].scope` com o mesmo enum de cinco valores.
- **O Bifrost precisa de:** `library` (b8583), `k8s-operator` (Sindri, Brokkr), `infra-iac` (Terraform/Crossplane/Helm), `test-harness` (simulador), e `backend` para os 7 serviços.
- **Specs bloqueadas:** 003, 010, 011, 012, 020, 021, 022, 023, 024, 033.

### G-02 · O Forge só consegue *criar* repositório `java-maven` — **Bloqueante**

- **Evidência:** `SCHEMA-Forge-ARCHITECTURE-PLAN-v1.json` → `repositories[].stack` é `enum: ["java-maven"]`, com a justificativa explícita no próprio schema ("StackBuildFileCatalog moulds java-maven and nothing else today"); `forge-cli/.../wiring/StackBuildFileCatalog.java` → `MOULDED_STACK = Stack.JAVA_MAVEN`; `forge-platform/.../bootstrap/domain/stack/Stack.java` → `JAVA_MAVEN, JAVA_GRADLE, NODE, GO, PYTHON, RUST` (sem Terraform, Helm, SQL).
- **Consequência:** dos 11+ repositórios do Bifrost, o Forge nasce corretamente 7 (serviços Quarkus) e **zero** dos operators Go, módulos Terraform, charts Helm e do portal Next.js.
- **Nota:** o *build/test/lint* de Go, Node, Python e Rust **já existe** (`forge-toolchain/adapter/out/{golang,node,python,cargo}`). A lacuna é só de **scaffolding** e de vocabulário do plano.
- **Specs bloqueadas:** 001, 003, 033, 034.

### G-03 · Toolchain sem as ferramentas de infra e segurança — **Bloqueante**

- **Evidência:** `forge-kernel/.../process/ToolId.java` conhece 17 binários: `git, gh, jq, claude, java, mvn, gradle, npm, python, pytest, black, ruff, go, gofmt, golangci-lint, cargo, buf`. `forge-toolchain/.../catalog/domain/ToolRole.java` tem 4 papéis: `BUILD, TEST, FORMAT, LINT`.
- **Faltam (citados nominalmente nas specs):** `terraform`, `tflint`, `tfsec`, `kubectl`, `helm`, `k3d`, `docker`/`docker compose`, `controller-gen`/`kubebuilder`, `flyway`, `psql`, `kcat`, `trivy`, `semgrep`, `zap`, `k6`, `cosign`, `syft`.
- **Faltam papéis:** `COVERAGE`, `MUTATION`, `SECURITY_SCAN`, `IAC_PLAN`, `CONTAINER`, `MIGRATION`, `PERF`.
- **Specs bloqueadas:** 001, 003, 004, 033 — e todas as demais no gate de CI.

### G-04 · Mutação só existe em Java — **Moderada**

- **Evidência:** `forge-toolchain/adapter/out/mutation/` contém apenas `PitMutationAdapter`. Cobertura Go existe (`GoCoverageParser`), mutação não.
- **Impacto:** operators Go (SPEC-033) ficariam sem o gate de mutação que o Forge exige de Java.

### G-05 · O acervo de patterns é da stack errada — **Grave**

`assets/patterns/backend-java-spring/` (47 catálogos / 303 sub-patterns) é o corpo principal, e cada eixo aponta para a tecnologia **que o Bifrost não usa**:

| Dimensão | Acervo Forge hoje | Bifrost declara |
| :-- | :-- | :-- |
| Linguagem/framework | `standards-language-java21-spring3` | **Quarkus 3.x** (Java 21) e **Go 1.22** |
| Mensageria | `backing-services-messaging-sqs-{consumer,producer}` | **Kafka 3.7 KRaft** (169 menções), outbox `kafka_fallback`, at-least-once, dedup por `event_id`, chave de partição, `.dlt`, ACLs por serviço |
| Storage | `backing-services-database-{aurora,h2}` | **PostgreSQL 16 / CloudNativePG**, particionamento, RBAC append-only, Flyway |
| Cache | `backing-services-cache-redis-{read,write}` | **Dragonfly L2** (protocolo Redis — reaproveitável), namespacing por Cell, invalidação por evento |
| Segredos | `backing-services-secret-aws` | **HashiCorp Vault** (PKI, transit, CSI, auto-unseal via KMS) |
| Observabilidade | `backing-services-observability-dynatrace` | **OTel + Prometheus + Grafana + Loki + Tempo + Thanos** |
| AuthN/Z | `security-authn-{jwt,oauth2}` | **Keycloak OIDC + PKCE**, **mTLS/SPIFFE/SPIRE**, cert-manager |
| Infra | `deployment-environment-{local,dev,hml,prod}` | **Terraform + Crossplane + CAPI + Helm + ArgoCD + Gatekeeper/OPA** |

Além disso, `taxonomy.yaml` declara `languages: java, typescript, javascript, html-css` e
`frameworks: spring, react, angular` — **`go` e `quarkus` não são termos válidos**, então nenhum
catálogo pode declará-los sem antes promover o termo (o `assetlint` reprova).

- **Nota:** existe `assets/knowledge/stack-patterns/quarkus` como *knowledge pack*, o que ajuda no
  prompt mas **não participa** do seletor dimensional `dimension`/`mechanism` do `arch derive`.
- **Specs afetadas:** praticamente todas; criticamente 002, 030, 031, 032, 033, 034, 044.

### G-06 · Não há porta de entrada para spec já escrita — **Bloqueante**

- **Evidência:** `FeatureCreateCliCommand` aceita apenas `<id>`, `--level`, `--repo`. A cadeia é `project → product → capability → feature (S1–S7) → stories`, com conteúdo **produzido por worker**. Nenhum comando aceita arquivo de entrada.
- **O Bifrost tem:** 23 specs `ready`, com frontmatter (`id`, `phase`, `services`, `depends_on`, `status`, `sources`, `v2_refs`), critérios de aceite em Gherkin, DoR/DoD e plano de entrega em fatias S1..Sn com tamanho P/M/G. **É material normativo** (matriz de bits Cielo, DDL, RTO, fórmulas) — não pode ser reescrito por IA.
- **Necessário:** `forge import spec <arquivo.md>` que materialize Feature + Stories **derivando** do markdown, mantendo o arquivo da spec como fonte da verdade e falhando quando a derivação divergir.

### G-07 · Grafo de dependências entre specs não é cidadão de primeira classe — **Moderada**

- **Evidência:** existe *wave plan* (`SCHEMA-Forge-backlog-wave-plan-v1.json`, `orchestration/gates/domain/wave/`) e *merge train* topológico, mas ambos operam **dentro** de um backlog/fila de PRs. O gate de predecessor (P1.C1.F4) é hierárquico (pai→filho), não lateral (`SPEC-021 depends_on SPEC-020`).
- **O Bifrost declara:** DAG explícito via `depends_on` + 5 fases + paralelismos nomeados (F1/F2 ∥ F3; 021 ∥ 023; 031 ∥ 033).
- **Necessário:** elevar o wave plan ao nível de feature/spec, alimentado pelo `depends_on`.

### G-08 · Contratos não são artefatos governados (contract-first) — **Grave**

- **Evidência:** os adapters `doc/adapter/out/{openapi,asyncapi,proto}` **validam estrutura e drift contra o código**. Não há `artifact_kind` de contrato, nem geração a partir do contrato, nem gate de catálogo.
- **O Bifrost exige:** `api/openapi/<svc>.yaml` e `api/asyncapi/<svc>.yaml` como **normativos** (SPEC-002); JSON Schema de dialeto com `x-category` (SPEC-011, SPEC-044); OpenAPI de CRD (SPEC-033); **catálogo canônico de tópicos** com regra "tópico criado fora do módulo IaC ou fora do catálogo ⇒ falha" (SPEC-004 §6.4); pacote de adquirente assinado JCS+ES256 (SPEC-044).
- **Necessário:** `artifact_kind` de contrato + gate de catálogo de tópicos + verificação de assinatura de pacote.

### G-09 · A matriz de gate de segurança da SPEC-004 não é executável — **Bloqueante**

A SPEC-004 §6.4 define 7 grupos de verificação **bloqueantes de merge**. Confronto:

| Verificação exigida | Ferramenta citada | Forge |
| :-- | :-- | :-- |
| Policy check de CRD/PSS/NetworkPolicy | Gatekeeper/OPA | ❌ |
| Baseline scan de API | OWASP ZAP | ❌ |
| SAST com ruleset próprio | Semgrep | ❌ |
| CVE em imagem | Trivy | ❌ |
| IaC | tfsec + tflint | ❌ |
| DLP de log (denylist `pan`, `cvv`, `secret`, `token`) | lint da common lib | ⚠️ existe `assets/policies/secure-logging` e `no-hardcoded-secrets` (política declarativa, sem scanner) |
| PAN válido por Luhn fora da faixa de teste | job de CI | ❌ |
| **Exceção formal** com R-xx, dono, prazo ≤ 30 dias e re-bloqueio automático na expiração | — | ❌ conceito inexistente |

- **Necessário:** `ToolRole.SECURITY_SCAN` + adapters + **registro de exceção com expiração** (o
  re-bloqueio automático é o requisito mais distintivo e não tem análogo no Forge).

### G-10 · Taxonomia de tipos de teste insuficiente para o motor TDD — **Grave**

O loop TDD do Forge é RED/GREEN sobre teste unitário. O Bifrost declara **nove** tipos:

| Tipo | Onde | Forge |
| :-- | :-- | :-- |
| Golden file / vetor de conformidade (pack, unpack, roundtrip byte-a-byte) | SPEC-012 (24 vetores) | ❌ |
| Protocolo/socket (framing, 100 conexões, slowloris) | SPEC-020 | ❌ |
| Integração com Testcontainers (PG + Kafka) | 021–024, 030–035 | ⚠️ `Testcontainers` aparece em 11 assets, sem adapter |
| Contrato consumer-driven (Pact) | SPEC-002 | ✅ `testing-contract-consumer-driven` |
| e2e matricial (dialeto × caso, < 10 min, flakiness < 1%/100 runs) | SPEC-040 | ❌ |
| Carga (500 TPS sustentados, p99 < 1s) | 020–024 | ⚠️ `performance/` tem baseline JSON + probe `nanoTime`; sem k6/Gatling |
| Caos / DR / game day com RTO medido | SPEC-035 | ❌ |
| Reconciliação de operator (envtest/kuttl) | SPEC-033 | ❌ |
| Migration + asserção de RBAC ("`UPDATE payment_events` negado para `app_rw`") | SPEC-001 §S3, SPEC-032 | ❌ |

### G-11 · Artefatos de operação não têm template nem gate — **Grave**

As specs declaram, por serviço, **nomes exatos** de métricas (11 no Svalinn, 8 no Vanir, 10 no
Sindri/Brokkr, 7 no BFF), alertas com severidade P1/P2 e limiar, dashboards obrigatórios e
runbooks numerados com RTO. `assets/templates/` (49 templates) **não tem** template de runbook,
de painel, de catálogo de alertas nem de state machine de domínio.

- **Consequência:** nada impede uma story ser dada como `done` sem a métrica que a spec exige.

### G-12 · Repositório poliglota / monorepo — **Moderada**

`repositories[]` amarra **um** `scope` e **um** `stack` por repositório. O Bifrost tem repositórios
mistos (serviço Java + charts + migrations; portal Next.js + BFF Quarkus). A feature
`P2.C4.F3 polyglot-monorepos` está documentada e `forge stack use --module <path>` existe — falta
confirmar o nível de suporte e refletir isso no plano de arquitetura.

### G-13 · Migrations e DDL não são cidadãos de primeira classe — **Grave**

Flyway aparece em 13 assets como *menção*; não há stack `sql`, nem adapter de migration, nem gate.
O Bifrost declara DDL com particionamento por mês, índices parciais, retenção hot/cold, e a regra
"migration com `GRANT UPDATE/DELETE` em tabela append-only reprova" (SPEC-004 §6.4).

### G-14 · O gerador de CI produz um workflow de brinquedo — **Grave**

- **Evidência:** `forge-cli/.../adapter/in/CiWorkflowGenerator.java` gera um job, um runner, um
  `setup-<stack>` e `forge verify ci`. Sem matriz, sem service containers, sem jobs de segurança,
  sem publicação de artefato, sem workflow reusável.
- **O Bifrost precisa:** matriz `dialect: [iso1993, iso1987]` (SPEC-040), containers de PG/Kafka,
  os 7 grupos de gate da SPEC-004, artifact do relatório de homologação, 2 aprovadores em prod.

### G-15 · Domínio de pagamentos ausente do acervo — **Grave**

Busca em todo o repositório `forge`: **0 ocorrências** de `ISO 8583`, `ISO8583`, `jPOS`, `EMV`,
`Dragonfly`, `SPIFFE`, `Crossplane`, `ArgoCD`. As specs 010, 011, 012, 020–024, 040–044 são
**inteiramente** sobre esse domínio (matrizes de bits, TLLV, TLV, BCD, CAPK/AID, DUKPT, CNAB,
ISO 20022). Sem knowledge pack, os workers alucinam com alta confiança em cima de material
normativo — o pior modo de falha possível para esse projeto.

### G-16 · Não há acervo de patterns por projeto — **Bloqueante**

- **Evidência:** `assets/patterns/backend-java-spring/README.md` diz textualmente: *"O destino
  final do conteúdo é o control repo do projeto dono, **quando o registry suportar acervos de
  patterns por projeto (multi-tenant)**. Até lá permanece em `assets/patterns/` como acervo
  compartilhado do core."*
- **Consequência:** hoje, ensinar o Forge sobre dialeto Cielo, topologia Stamp/Cell e envelope
  Bifrost significa **commitar conhecimento do Bifrost dentro do core do Forge** — acoplamento
  inaceitável para um produto que se vende como genérico.
- **É a lacuna de maior alcance:** resolvê-la reduz o custo de G-05 e G-15 de "escrever no core"
  para "escrever no control repo do Bifrost".

---

## 5. Plano — o que acrescentar ao Forge

Cinco ondas. Cada onda entrega valor verificável e destrava um conjunto nomeado de specs.
Tamanho na convenção do próprio Bifrost: **P** (dias) · **M** (1–2 semanas) · **G** (> 2 semanas).

### Onda 0 — Habilitar o Bifrost como projeto do Forge

> Sem esta onda, nenhuma spec entra na cadeia. É pré-requisito de tudo.

| # | Entrega | Lacuna | Tam. | Critério de aceite |
| :-- | :-- | :-- | :-- | :-- |
| 0.1 | `forge import spec <arquivo.md>` — deriva Feature + Stories do frontmatter e das fatias S1..Sn; o `.md` continua sendo a fonte da verdade; divergência entre artefato e spec reprova | G-06 | **M** | As 23 specs do `v3/` importam sem edição; reimportar é idempotente; alterar a spec marca os artefatos derivados como `STALE` |
| 0.2 | Ampliar `ApplicationScope`, `taxonomy.platforms` e `repositories[].scope` com `library`, `k8s-operator`, `infra-iac`, `test-harness` (um só vocabulário, três consumidores) | G-01 | **P** | Plano de arquitetura do Bifrost valida contra o schema com os 11 repositórios; termo novo sem catálogo permanece `open`, não `active` |
| 0.3 | **Acervo de patterns/knowledge por projeto** (multi-tenant): o Forge resolve catálogos do control repo do projeto antes dos do core; `lint asset` roda igual nos dois | G-16 | **G** | Um catálogo `iso8583-*` vivendo no repo Bifrost é selecionado pelo `arch derive` sem nenhum arquivo novo no repo `forge` |
| 0.4 | Wave plan no nível de feature, alimentado por `depends_on`; `forge list feature --waves` mostra o DAG e o paralelismo permitido | G-07 | **M** | O grafo das 23 specs reproduz as 5 fases e os paralelismos declarados no `v3/README.md §4` |

### Onda 1 — Stacks e toolchain

> Destrava Fase 0 e Fase 1 do Bifrost (SPEC-001..004, 010..012).

| # | Entrega | Lacuna | Tam. | Critério de aceite |
| :-- | :-- | :-- | :-- | :-- |
| 1.1 | `ToolId` + `ToolRole` extensíveis: `terraform, tflint, tfsec, kubectl, helm, k3d, docker, controller-gen, flyway, psql, kcat, trivy, semgrep, zap, k6, cosign, syft`; papéis `COVERAGE, MUTATION, SECURITY_SCAN, IAC_PLAN, CONTAINER, MIGRATION, PERF` | G-03 | **M** | `forge diagnose` lista disponibilidade e versão de cada ferramenta; ausência é declarada, nunca fabricada (D-BUILD-03) |
| 1.2 | Scaffolding além do Maven: `go-mod` (com layout de operator), `node-npm`, `terraform-module`, `helm-chart`, `sql-flyway`; `repositories[].stack` deixa de ser enum de um valor | G-02 | **G** | Cada `create` nasce com arquivo de build detectável pelo próprio gate de teste do Forge; um plano com os 11 repositórios do Bifrost cria todos |
| 1.3 | `quarkus` como framework da taxonomia (linguagem `java`) e `go` como linguagem; promover `assets/knowledge/stack-patterns/quarkus` a família de catálogos com `dimension`/`mechanism` | G-05 | **M** | `arch derive` de um serviço Bifrost seleciona catálogos Quarkus, não Spring |
| 1.4 | Mutação em Go (`gremlins` ou equivalente) atrás de `ToolRole.MUTATION` | G-04 | **P** | Gate de mutação escopado ao diff roda igual em Java e Go |
| 1.5 | `forge setup env` com ambiente efêmero de infra (compose + k3d + CRDs + tópicos), idempotente, com `status` e `nuke` | G-03 | **M** | A SPEC-001 é implementável pelo Forge de ponta a ponta |

### Onda 2 — Acervo de conhecimento da stack Bifrost

> Escrito **no control repo do Bifrost** (habilitado pela entrega 0.3), não no core do Forge.
> Destrava Fase 3 (SPEC-030..035) com qualidade de conteúdo.

| # | Família de catálogos | Lacuna | Tam. |
| :-- | :-- | :-- | :-- |
| 2.1 | `messaging-kafka-*`: producer/consumer, outbox + `kafka_fallback` + drainer, at-least-once com dedup por `event_id`, chave de partição, `.dlt`, ACL por serviço, envelope com correlação | G-05 | **M** |
| 2.2 | `storage-postgres-cnpg-*`: CloudNativePG, particionamento por mês, índice parcial, RBAC append-only, retenção hot/cold, `FOR UPDATE SKIP LOCKED` | G-05, G-13 | **M** |
| 2.3 | `security-*`: Vault (PKI/transit/CSI/auto-unseal), Keycloak OIDC+PKCE, mTLS/SPIFFE/SPIRE, cert-manager, política de mascaramento PCI-DSS em log e dump | G-05 | **M** |
| 2.4 | `observability-otel-*`: OTel Collector, Prometheus/Thanos, Loki, Tempo, propagação W3C, convenção de nome de métrica e de alerta P1/P2 | G-05 | **P** |
| 2.5 | `infra-*`: módulo Terraform, Crossplane XRD/claim, CAPI, Helm/ArgoCD, Gatekeeper/OPA, e a **fronteira decisória** Terraform × Crossplane × Helm da SPEC-003 §6.1 como pattern de decisão | G-05 | **M** |
| 2.6 | `k8s-operator-*`: controller-runtime, reconcile level-triggered idempotente, Server-Side Apply e field ownership, finalizers, `conditions`, admission webhook validating/mutating, leader election | G-05 | **M** |
| 2.7 | **Knowledge pack `payments-iso8583`**: MTI multi-versão, bitmap, tipos de campo/BCD/TLV/BER-TLV, EMV (AID/CAPK/ARQC/ARPC), DUKPT, mascaramento PCI-DSS, CNAB 240/400, ISO 20022 — ancorado em `v3/referencias/` | G-15 | **G** |
| 2.8 | Personas `payments-domain-engineer` e `platform-operator` | G-15 | **P** |

### Onda 3 — Motor de qualidade e gates

> Destrava Fase 2 e Fase 4 (SPEC-020..024, 040..044) e a SPEC-004.

| # | Entrega | Lacuna | Tam. | Critério de aceite |
| :-- | :-- | :-- | :-- | :-- |
| 3.1 | Taxonomia de **tipo de teste** no plano de story + adapter por tipo: `golden-conformance`, `protocol-socket`, `integration-testcontainers`, `e2e-matrix`, `load`, `chaos-dr`, `operator-envtest`, `migration` | G-10 | **G** | O loop TDD reconhece RED/GREEN em cada tipo; SPEC-012 (24 golden files) e SPEC-040 (matriz dialeto × caso) rodam pelo Forge |
| 3.2 | Orçamento de **flakiness** como gate (janela móvel de N execuções) e proibição exportável de `sleep` fixo em assert assíncrono | G-10 | **M** | SPEC-040 falha o gate se flakiness > 1% em 100 execuções |
| 3.3 | Adapters de segurança sob `ToolRole.SECURITY_SCAN`: Trivy, tfsec/tflint, Semgrep, ZAP baseline, Gatekeeper policy check, scanner Luhn/PAN, DLP de log | G-09 | **G** | Os 7 grupos da SPEC-004 §6.4 rodam como gate real; indisponibilidade de ferramenta é **fail-closed** |
| 3.4 | **Registro de exceção formal**: R-xx associado, justificativa, dono, prazo ≤ 30 dias, aprovador; expiração **re-bloqueia automaticamente** | G-09 | **M** | Exceção expirada volta a reprovar o merge sem intervenção; toda exceção aparece no audit chain |
| 3.5 | Gerador de CI v2: matriz, service containers, jobs de segurança, artefato de relatório, workflow reusável por escopo de aplicação | G-14 | **M** | Um `generate ci` num repo Bifrost produz o pipeline que a spec do repo exige, sem edição manual |
| 3.6 | Gate de migration: DDL revisada, `GRANT UPDATE/DELETE` em tabela append-only reprova, rollback declarado | G-13 | **M** | Cenário S3 da SPEC-001 (`UPDATE payment_events` negado para `app_rw`) é verificado pelo Forge |

### Onda 4 — Contratos e operação

| # | Entrega | Lacuna | Tam. | Critério de aceite |
| :-- | :-- | :-- | :-- | :-- |
| 4.1 | `artifact_kind` de **contrato** (OpenAPI, AsyncAPI, JSON Schema, CRD) com ciclo de vida e aprovação; geração *a partir do* contrato, não só validação contra código | G-08 | **G** | SPEC-002 exige `api/openapi/` + `api/asyncapi/` por serviço — o Forge cria, versiona e barra drift |
| 4.2 | Gate de **catálogo canônico de tópicos**: tópico fora do catálogo ou criado fora do módulo IaC reprova | G-08 | **P** | `bifrost.topology.*` (fora do catálogo) reprova; os 8 canônicos passam |
| 4.3 | Verificação de **pacote assinado** (JCS canônico → SHA-256 → ES256) como artefato governado | G-08 | **M** | Ciclo `DRAFT → STAGED → APPROVED` da SPEC-044 é executado pelo Forge, com 2º aprovador |
| 4.4 | Templates + gate de DoD para **operação**: catálogo de métricas, catálogo de alertas (P1/P2 + limiar), dashboard como código, runbook numerado com RTO, máquina de estados de domínio | G-11 | **M** | Story não fecha sem as métricas nomeadas na seção 11 da sua spec |
| 4.5 | Suporte declarado a repositório poliglota (múltiplos `scope`/`stack` por repo) no plano de arquitetura | G-12 | **M** | O repo do portal (Next.js + BFF Quarkus) é planejável sem workaround |

---

## 6. Matriz spec × onda bloqueadora

| Spec | O0 | O1 | O2 | O3 | O4 |
| :-- | :--: | :--: | :--: | :--: | :--: |
| SPEC-001 Ambiente dev | ● | ● | | | |
| SPEC-002 Golden templates | ● | ● | ● | | ● |
| SPEC-003 IaC multi-cloud | ● | ● | ● | ● | |
| SPEC-004 Baseline segurança | ● | ● | | ● | |
| SPEC-010/011/012 b8583 | ● | ● | ● | ● | |
| SPEC-020..024 Simulador | ● | ● | ● | ● | |
| SPEC-030 Svalinn | ● | | ● | | ● |
| SPEC-031/032 Vanir | ● | | ● | ● | ● |
| SPEC-033 Sindri/Brokkr | ● | ● | ● | ● | ● |
| SPEC-034 BFF/Portal | ● | ● | ● | | ● |
| SPEC-035 Evacuação | ● | | ● | ● | ● |
| SPEC-040..042 Huginn | ● | | ● | ● | ● |
| SPEC-043 Liquidação (`future`) | ● | | ● | ● | ● |
| SPEC-044 Dialetos/Parâmetros | ● | | ● | | ● |

**Caminho crítico mínimo para começar:** Onda 0 completa + entregas 1.1, 1.2 e 1.3. Com isso a
Fase 0 e a Fase 1 do Bifrost (SPEC-001..004, 010..012) tornam-se executáveis pelo Forge, e as
Ondas 2–4 podem correr em paralelo com a implementação.

---

## 7. O que **não** precisa ser construído

Registrado para evitar retrabalho — o Forge já cobre, e bem:

- **Cadeia de decisão com gate humano** (Project → Product → Capability → Feature → Story → Task),
  com gate de predecessor, imutabilidade pós-aprovação e propagação de staleness — casa
  diretamente com o ciclo `proposed → ready → in-progress → done` do `v3/README.md §6`.
- **Plano de arquitetura com C4 + decision log + alternativas rejeitadas + mapa multi-repo** —
  cobre as seções 6 das specs, inclusive o mini-ADR da SPEC-003.
- **Loop TDD RED/GREEN estrito, determinístico, sem `sleep`, com `Clock`/`IdGenerator` injetados** —
  é exatamente a disciplina que SPEC-021 (determinismo de RC) e SPEC-040 (asserts assíncronos)
  exigem.
- **Fronteiras hexagonais scaffoldadas com ArchUnit** — atende a regra 1 da SPEC-002 (domain sem
  framework/DB/HTTP/Kafka) para os serviços Java.
- **Merge train topológico, PR lifecycle, worktrees, review workers por especialista.**
- **Threat model como envelope tipado + personas de segurança/compliance/pentest + políticas
  declarativas** (crypto-standards, data-classification, secure-logging, sql-injection, ssrf,
  path-traversal, safe-deserialization) — base sólida para a SPEC-004; falta só a execução (G-09).
- **Auditoria com hash chain e telemetria NDJSON append-only fail-open** — atende a exigência de
  trilha auditável das specs 030/031/033/035.
- **Validadores OpenAPI/AsyncAPI/proto** — reaproveitáveis integralmente na entrega 4.1.
- **Build/test/lint/coverage de Go, Node, Python e Rust** — já existem; a lacuna G-02 é só de
  scaffolding.
- **Gherkin** como formato de critério de aceite (29 assets já o usam) — casa com a seção 12 de
  todas as specs.

---

## 8. Decisões humanas necessárias antes de executar o plano

1. **Onde mora o conhecimento do Bifrost?** A entrega 0.3 (acervo por projeto) é a resposta
   preferida. Se ela for adiada, é preciso decidir conscientemente por commitar catálogos de
   pagamentos no core do Forge — com a dívida de acoplamento registrada.
2. **Ordem de suporte às stacks.** A proposta acima é Quarkus → Go → Terraform/Helm → SQL, seguindo
   o caminho crítico das fases. Uma priorização diferente muda a Onda 1.
3. **Muninn (SDK mobile) está fora do `v3/`.** `MOBILE_ANDROID`/`MOBILE_IOS` existem no enum mas
   estão `open` na taxonomia (sem acervo). Quando o SDK entrar no backlog, abre-se uma lacuna
   equivalente à G-05 para mobile.
4. **SPEC-043 é `future`.** CNAB 240/400 e ISO 20022 estão no plano (2.7) por completude; se a spec
   não for priorizada, essa parte do knowledge pack pode ser adiada sem impacto no caminho crítico.
5. **Perfil de gates do Bifrost.** O Forge exige de si 100% de cobertura e ≥ 95% de mutação. O
   `QualityProfile` é por projeto (`coverageThreshold`, `mutationThreshold`) — é preciso decidir os
   valores do Bifrost por escopo de aplicação (biblioteca b8583 provavelmente mais estrito que
   módulo Terraform).

---

## 9. Referências

**Bifrost:** [`v3/README.md`](README.md) · as 23 specs em `fase-0-fundacao/`,
`fase-1-nucleo-iso8583/`, `fase-2-simulador/`, `fase-3-control-plane/`, `fase-4-gateway-valor/` ·
[`v3/referencias/`](referencias/) (ISO 8583:2023 + dialeto Cielo).

**Forge (`develop`, `53fb54ca9`)** — evidências citadas:

| Evidência | Caminho |
| :-- | :-- |
| Escopo de aplicação | `forge-lifecycle/src/main/java/dev/forge/lifecycle/project/domain/ApplicationScope.java` |
| Stacks conhecidas | `forge-platform/src/main/java/dev/forge/platform/bootstrap/domain/stack/Stack.java` |
| Catálogo de stack | `forge-toolchain/src/main/java/dev/forge/toolchain/catalog/application/StackCatalogEntries.java` |
| Scaffolding de build | `forge-cli/src/main/java/dev/forge/cli/wiring/StackBuildFileCatalog.java` |
| Ferramentas externas | `forge-kernel/src/main/java/dev/forge/kernel/domain/process/ToolId.java` |
| Papéis de ferramenta | `forge-toolchain/src/main/java/dev/forge/toolchain/catalog/domain/ToolRole.java` |
| Adapters de toolchain | `forge-toolchain/src/main/java/dev/forge/toolchain/adapter/out/` |
| Gerador de CI | `forge-cli/src/main/java/dev/forge/cli/adapter/in/CiWorkflowGenerator.java` |
| Plano de arquitetura (envelope) | `assets/schemas/envelopes/SCHEMA-Forge-ARCHITECTURE-PLAN-v1.json` |
| Taxonomia de patterns | `assets/patterns/taxonomy.yaml` |
| Acervo Java | `assets/patterns/backend-java-spring/` |
| Nota de multi-tenancy do acervo | `assets/patterns/backend-java-spring/README.md` |
| Políticas | `assets/policies/` |
| Doc de produto | `docs/product/README.md` e `docs/product/p{-1..9}/` |
