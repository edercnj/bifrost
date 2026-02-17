# ADR-BIF-008 — Go 1.22+ como Linguagem Primária (Exceção Python para Mimir ETL)

## Status
**Aceito** (2026-02-17)

## Context

A plataforma Bifrost engloba 11 módulos principais (Huginn, Yggdrasil, Muninn, Vanir, Svalinn, Heimdall, Sindri, Brokkr, Mimir, Forseti e um CLI global) que precisam de uma linguagem de programação primária.

### Requisitos Arquiteturais

1. **Performance e Footprint de Memória**
   - Aplicações devem rodar em containers nativos com < 100MB RSS idle
   - Build nativo obrigatório para produção
   - Startup time < 100ms (target Quarkus native, mas generalizado para plataforma)

2. **Concorrência e Escalabilidade**
   - Suporte nativo a paralelismo (goroutines vs threads)
   - Baixo overhead de contexto de execução
   - Ideal para microsserviços com I/O-bound workloads

3. **Ecossistema Kubernetes**
   - Client-go (SDK oficial de K8s em Go)
   - controller-runtime (operadores K8s)
   - Integração nativa com CQRS + Event Sourcing

4. **Deployment Simplificado**
   - Single binary executável
   - Sem runtime externo necessário (puro nativo)
   - Containerização straightforward

### Exceção: Mimir ETL

O módulo **Mimir** (Payment Protocol Center) requer processamento massivo de dados de arquivos de bandeiras (Visa, Mastercard, Elo):
- Ingestão de tabelas BIN de centenas de MB
- Parsing de múltiplos formatos (CSV, Excel, XML proprietário)
- Transformação e validação complexas via Pandas/Numpy
- Agendamento de jobs (Apache Airflow, Dagster)

**Por quê Python?**
- Ecossistema Data Science superior: `pandas`, `numpy`, `polars`, `dask`
- Tratamento de arquivos heterogêneos (xlrd, openpyxl, lxml)
- Integração com Airflow/Dagster já consolidada
- Time de dados (data engineers) já familiarizado com Python

**Escopo Python em Mimir:**
- **Controllers/Workers ETL** apenas (pipelines de ingestão)
- **API REST de Mimir** permanece em Java/Quarkus (hoje) ou será migrada para Go posteriormente
- **Storage** (YugabyteDB) continua centralizado

## Decision

### 1. Go 1.22+ como Linguagem Primária de Bifrost

**Todos os 11 módulos serão desenvolvidos em Go 1.22+**, exceto Mimir ETL.

**Justificativas:**

#### Performance
- Compila para binário nativo sem overhead de VM
- Goroutines: M:N threading com scheduler eficiente
- Memory footprint: típicamente 10-30MB RSS para microsserviço (vs 128MB+ Java)
- Latência: p99 < 150ms típico (vs Java que requer warm-up)

#### Cloud-Native
- `client-go` é SDK oficial mantido pela CNCF para Kubernetes
- `controller-runtime` é padrão para Operators (Brokkr, Sindri)
- Integração nativa com GRPC (Protobuf no Bifrost)
- Observabilidade via OpenTelemetry SDK nativo em Go

#### Simpleza de Deployment
- Single binary: não requer JVM, runtime Python ou container complexo
- Docker: simples multi-stage, distroless final (10-50MB final image)
- Não requer recursos Kubernetes sofisticados (sem Virtual Threads complexos)

#### Concorrência no Bifrost
- **Huginn**: múltiplos goroutines para transações concorrentes
- **Yggdrasil Sidecar**: goroutines para cache L1 + SiP buffering
- **Heimdall Publisher**: goroutines para múltiplos Seed Nodes
- **Brokkr Operator**: watch de CRDs com reconcile loop (padrão Go controller)
- **Sindri**: provisioning paralelo de Stamps via goroutines

#### Hiring
- Go é linguagem padrão em infraestrutura/platform engineering
- Ecossistema Kubernetes, DevOps amplamente adotam Go
- Menos competição por talent Java vs Go em infraestrutura

### 2. Python 3.12+ para Mimir ETL (Exceção Controlada)

**Apenas controllers/workers de ingestão de mandates serão desenvolvidos em Python 3.12+.**

**Estrutura:**
```
Mimir/
├── api/                    # Java/Quarkus (REST API REST)
├── core/                   # Java/Quarkus (domínio)
└── controller/             # Python 3.12+ (ETL workers)
    ├── src/
    │   └── mimir_controller/
    │       ├── ingestor.py         # Main ingestion engine
    │       ├── parsers/
    │       │   ├── csv_parser.py
    │       │   ├── excel_parser.py
    │       │   └── xml_parser.py
    │       ├── validators/
    │       │   └── mandate_validator.py
    │       └── diffs/
    │           └── bin_differ.py
    └── requirements.txt            # pandas, numpy, polars, sqlalchemy
```

**Isolamento:**
- Python controller é serviço separado (StatefulSet/Deployment K8s)
- Expõe API REST interna para disparar ingestões
- Persiste em YugabyteDB global (mesma instância que Mimir API)
- Orquestrado por Airflow/Dagster externo (fora de Bifrost)

**Risco Mitigado:**
- Proibição explícita de expandir Python para outros módulos
- Code review rigoroso para Python (mesmas regras Clean Code)
- Biblioteca compartilhada para mappers e validadores (Python + Java)

## Consequences

### Positivos

1. **Performance**
   - Startup: < 100ms nativo (vs JVM warm-up)
   - Memory: 20-50MB RSS para Huginn (vs 256MB+ Quarkus/Java)
   - Throughput: goroutines scaled horizontally sem bloqueio

2. **Operacional**
   - Single binary simplifica deployment, CI/CD, observabilidade
   - Sem dependências de runtime externo (JVM, Python full)
   - Dockerfile simples (golang:latest → distroless)
   - Rollback instantâneo (substituir binário)

3. **Arquitetura Kubernetes**
   - Operadores (Brokkr, Sindri) em Go é padrão industrial
   - client-go familiaridade com SREs
   - Integração OpenTelemetry SDK nativa

4. **Hiring**
   - Ecossistema Go está em alta (especialmente infra/platform)
   - Menos conflito com Java hiring (que concentra em domínio de negócio)

### Negativos

1. **Linguagem**
   - Go é menos expressiva que Java (sem genéricos completos até Go 1.18+)
   - Verbosidade em error handling (`if err != nil`)
   - Menos bibliotecas para business logic complexa (vs Java)

2. **Python Exception**
   - Fragmentação de linguagem na plataforma
   - Adiciona complexidade operacional (múltiplos runtimes)
   - Requer expertise Python em on-call

3. **Aprendizado**
   - Team acostumada com Java/Quarkus terá curva de aprendizado em Go
   - Padrões CQRS/Hexagonal menos diretos em Go (vs DDD em Java)

4. **Bibliotecas**
   - Go é menos rico em bibliotecas de Data Science vs Python
   - Mimir ETL em Python é overhead, não simplificação

### Riscos

1. **Expansão de Python**
   - Risk: Pressão para usar Python em Forseti (financial settlement) → **Proibido**
   - Risk: Usar Python para workers Huginn → **Proibido**
   - Mitigação: Revisão arquitetural rigorosa, bloqueio em PR

2. **Debt Técnico Go**
   - Risk: Proliferação de patterns não-idiomatic Go → Mitigação: Style guide + linting rigoroso
   - Risk: Genéricos em Go 1.22+ podem ser mal-usados → Mitigação: Code review arquitetural

3. **Python Mimir**
   - Risk: Versão Python diverge da API Java → Mitigação: Testes de contrato (Pact/OpenAPI)
   - Risk: Airflow scheduling fora do Bifrost → Mitigação: API REST bem-documentada

## Alternatives Considered

### 1. Java 21 + Quarkus (Rejeitado)

**Prós:**
- Quarkus Native oferece 100ms startup, 128MB RSS
- Ecossistema Java completo (CQRS, Event Sourcing, DDD)
- Virtual Threads (Java 21) simplificam async

**Contras:**
- Footprint ainda 2-3x maior que Go nativo
- Startup ainda lento vs Go (100ms vs < 50ms Go)
- Kubernetes controllers (Brokkr, Sindri) em Java não é padrão
- Hiring: menos pool de talent em platform/infrastructure

**Decisão:** Go oferece melhor custo-benefício para infraestrutura cloud-native.

### 2. Rust (Rejeitado)

**Prós:**
- Máxima performance e memória
- Segurança em tempo de compilação
- Single binary perfeito

**Contras:**
- Curva de aprendizado severa (ownership, lifetimes)
- Compile time longo
- Ecossistema Kubernetes ainda emergente (vs client-go maduro)
- Hiring: pool mínimo no mercado
- CQRS/Event Sourcing patterns menos estabelecidos

**Decisão:** Go oferece melhor trade-off entre performance e produtividade.

### 3. TypeScript/Node.js (Rejeitado)

**Prós:**
- JavaScript ecosystem rico
- Desenvolvimento rápido

**Contras:**
- Runtime Node.js: 80-150MB RSS (vs Go 20MB)
- Baixa performance para payment processing
- Kubernetes controllers em TypeScript não é padrão
- Async/await patterns complexos vs goroutines Go

**Decisão:** Não viável para infraestrutura crítica de pagamentos.

### 4. Python Everywhere (Rejeitado)

**Prós:**
- Unified language (exceto Muninn SDK multi-linguagem)
- Rich data science (mesmo onde não é necessário)

**Contras:**
- 100-300MB RSS para Huginn (vs 30MB Go)
- Startup > 1s (vs < 100ms Go)
- GIL limita concorrência
- Kubernetes controllers em Python não é padrão

**Decisão:** Python viável apenas para ETL/data-heavy workloads.

## Implementation Plan

### Phase 1: Define Go Coding Standards (ADR-BIFROST-017)
- Golden Template Go (similar ao golden-template-go.md que já existe para outros projetos)
- DDD + Hexagonal + CQRS patterns em Go
- OpenTelemetry SDK Go defaults
- PostgreSQL + sqlc standards

### Phase 2: Migrate/Rewrite Core Modules (Huginn, Yggdrasil)
- Huginn: Payment orchestration em Go
- Yggdrasil Sidecar: Cache L1 + SiP em Go
- Timeline: Q2 2026

### Phase 3: Build Operators (Brokkr, Sindri)
- Brokkr: K8s Operator para Cell management (controller-runtime)
- Sindri: Infrastructure provisioning (Crossplane extensions)
- Timeline: Q3 2026

### Phase 4: Mimir ETL in Python (Controlled)
- Controller separado em Python 3.12
- Orquestração via Airflow (managed externally)
- API REST interna para disparar jobs
- Timeline: Q2 2026 (paralelo com Huginn)

### Phase 5: Document and Enforce
- Proibição explícita de Python fora de Mimir ETL
- Arquitetura review gates (ArchCheck)
- Metrics de linguagem (% Go vs Python vs Java)

## Related Decisions

- **ADR-BIFROST-001**: YugabyteDB como banco distribuído padrão
- **ADR-BIFROST-003**: Everything on Kubernetes (suporta Go single-binary deployment)
- **ADR-BIFROST-005**: Inteligência na Borda (Muninn SDK múltiplas linguagens, Heimdall em Go)
- **ADR-BIFROST-006**: Matriz de Autenticação Zero-Trust (mTLS com SPIFFE/SPIRE, nativo em Go)
- **ADR-BIFROST-016**: OpenTelemetry SDK Go como padrão

## References

- Go 1.22 Release Notes: https://go.dev/blog/go1.22
- Kubernetes client-go: https://github.com/kubernetes/client-go
- controller-runtime: https://github.com/kubernetes-sigs/controller-runtime
- gRPC Go: https://grpc.io/docs/languages/go/
- sqlc: https://sqlc.dev/ (Go SQL compiler)
- OpenTelemetry SDK Go: https://pkg.go.dev/go.opentelemetry.io
- Bifrost Golden Template Go: `/.templates/golden-template-go.md`
- Mimir Architecture: `/Mimir/docs/ARCHITECTURE-OVERVIEW.md` (seção 2, Tech Stack)

## Decision Makers

- **Architecture Team** (Bifrost)
- **Platform Engineering Team**
- **DevOps/SRE Team**
- **Data Engineering Team** (aprovação Python Mimir)

## Approval Log

| Date | Role | Status | Signature |
|------|------|--------|-----------|
| 2026-02-17 | Architecture Lead | Accepted | Bifrost Architecture Team |
| 2026-02-17 | Platform Lead | Accepted | Platform Engineering |
| 2026-02-17 | DevOps Lead | Accepted | DevOps/SRE |
| 2026-02-17 | Data Lead | Accepted (Python exception) | Data Engineering |

---

**Version:** 1.0
**Author:** Architecture Team (Bifrost)
**Date:** 2026-02-17
**Status:** Accepted
