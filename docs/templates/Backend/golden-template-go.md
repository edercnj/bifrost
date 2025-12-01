# 🟦 Bifrost — Golden Template GoLang

Padrão oficial para todos os serviços, sidecars, operadores, workers e microserviços escritos em **Go** no ecossistema Bifrost.

Focado em: **DDD + Hexagonal + CQRS + OTel + REST/gRPC + SQLC + pgx + Docker + K8s + Política de Testes**.

---

## 1. Regras Fundamentais

1. Go **1.22+** obrigatório.
2. Arquitetura fixa: **DDD + Hexagonal (Ports & Adapters)**.
3. Separação rígida:
   - `internal/domain` não importa nada externo.
   - `internal/app` depende apenas de `internal/domain`.
   - `internal/adapter` implementa detalhes (HTTP, gRPC, DB, MQ, cache).
   - `internal/platform` contém cross-cutting (config, logging, metrics, tracing).
4. **CQRS obrigatório**:
   - Commands → `internal/app/command`.
   - Queries → `internal/app/query`.
5. Observabilidade via **OpenTelemetry**: logs, métricas e traces.
6. Configuração via variáveis de ambiente (ENV) com estrutura consistente.
7. Todos I/O externos usam `context.Context` (HTTP, gRPC, DB, MQ, cache).
8. Docker: build multi-stage + runtime **distroless** + usuário não-root.
9. Proibido dependência cíclica entre pacotes.
10. Logs estruturados via OTel (API de logging ou integração com collector).
11. Testes unitários e de integração **obrigatórios** (ver seção 12).

---

## 2. Estrutura de Diretórios

Estrutura mínima para qualquer serviço Go Bifrost:

```text
src/
  backend/
    bifrost-<bounded-context>-<service>/
      cmd/
        api/
          main.go          # HTTP/gRPC server wiring
        worker/
          main.go          # consumers, jobs, schedulers
      internal/
        domain/
          <aggregate>/
            model.go       # entidades, value objects
            events.go      # eventos de domínio
            repository.go  # interfaces de repositório
            service.go     # domain services (opcional)
        app/
          command/
            <usecase>_command.go
          query/
            <usecase>_query.go
        adapter/
          http/
            <resource>_handler.go
            health_handler.go
          grpc/
            <resource>_service.go
          db/
            <aggregate>_repo_pg.go
            sqlc/                   # código gerado pelo sqlc
          messaging/
            <topic>_consumer.go
          cache/
            <aggregate>_cache.go
        platform/
          config/
            config.go
          logging/
            otel_logger.go
          metrics/
            metrics.go
          tracing/
            tracing.go
      api/
        proto/
          <service>.proto
        openapi/
          <service>.yaml
      build/
        Dockerfile
        k8s/
          deployment.yaml
          service.yaml
          hpa.yaml
          pdb.yaml
          networkpolicy.yaml
      go.mod
      go.sum
```

Regras:

- `cmd/*` só faz wiring (construção de dependências e start de servidores/consumers).
- Código reutilizável entre serviços deve ir em `pkg/` ou repositórios separados, nunca em `internal` de outro serviço.

---

## 3. Domínio (DDD)

### 3.1. Entidades e Value Objects

Local: `internal/domain/<aggregate>/model.go`

- Sem dependência de framework.
- Sem acesso direto a DB, HTTP, MQ, cache.

Exemplo simplificado:

```go
type PaymentStatus string

const (
    PaymentStatusPending   PaymentStatus = "pending"
    PaymentStatusAuthorized PaymentStatus = "authorized"
    PaymentStatusDeclined   PaymentStatus = "declined"
)

type Payment struct {
    ID         string
    MerchantID string
    Amount     int64
    Currency   string
    Status     PaymentStatus
}

func (p *Payment) Authorize() error {
    if p.Status != PaymentStatusPending {
        return ErrInvalidStatusTransition
    }
    p.Status = PaymentStatusAuthorized
    return nil
}
```

### 3.2. Eventos de Domínio

Local: `internal/domain/<aggregate>/events.go`

```go
type PaymentAuthorized struct {
    PaymentID string
    Amount    int64
    Currency  string
}
```

### 3.3. Interfaces de Repositório

Local: `internal/domain/<aggregate>/repository.go`

```go
type PaymentRepository interface {
    Create(ctx context.Context, p *Payment) error
    GetByID(ctx context.Context, id string) (*Payment, error)
    Update(ctx context.Context, p *Payment) error
}
```

---

## 4. Application Layer (CQRS)

Local: `internal/app/command` e `internal/app/query`.

### 4.1. Commands

```go
type AuthorizePaymentCommand struct {
    MerchantID string
    Amount     int64
    Currency   string
}

type AuthorizePaymentHandler struct {
    repo domain.PaymentRepository
}

func NewAuthorizePaymentHandler(repo domain.PaymentRepository) *AuthorizePaymentHandler {
    return &AuthorizePaymentHandler{repo: repo}
}

func (h *AuthorizePaymentHandler) Handle(ctx context.Context, cmd AuthorizePaymentCommand) error {
    p := &domain.Payment{
        ID:         generateID(),
        MerchantID: cmd.MerchantID,
        Amount:     cmd.Amount,
        Currency:   cmd.Currency,
        Status:     domain.PaymentStatusPending,
    }

    if err := p.Authorize(); err != nil {
        return err
    }

    return h.repo.Create(ctx, p)
}
```

### 4.2. Queries

```go
type GetPaymentQuery struct {
    PaymentID string
}

type GetPaymentHandler struct {
    repo domain.PaymentRepository
}

func NewGetPaymentHandler(repo domain.PaymentRepository) *GetPaymentHandler {
    return &GetPaymentHandler{repo: repo}
}

func (h *GetPaymentHandler) Handle(ctx context.Context, q GetPaymentQuery) (*domain.Payment, error) {
    return h.repo.GetByID(ctx, q.PaymentID)
}
```

---

## 5. Ports & Adapters (Hexagonal)

### 5.1. HTTP (REST via Chi)

Local: `internal/adapter/http`

```go
type PaymentHandler struct {
    authorize *app.AuthorizePaymentHandler
    get       *app.GetPaymentHandler
}

func (h *PaymentHandler) Routes(r chi.Router) {
    r.Post("/payments", h.Authorize)
    r.Get("/payments/{id}", h.Get)
}
```

Exemplo de bootstrap em `cmd/api/main.go`:

```go
r := chi.NewRouter()

paymentHandler := http.NewPaymentHandler(authorizeHandler, getPaymentHandler)
r.Route("/api/v1", func(r chi.Router) {
    paymentHandler.Routes(r)
})
```

### 5.2. gRPC

- Protos em `api/proto/<service>.proto`.
- Geração de código com **buf**.
- Implementação em `internal/adapter/grpc`.

### 5.3. Database (pgx + sqlc)

Local: `internal/adapter/db`.

- Driver: `github.com/jackc/pgx/v5`.
- Queries geradas com `sqlc` em `internal/adapter/db/sqlc`.

---

## 6. Configuração (ENV)

Local: `internal/platform/config/config.go`.

```go
type Config struct {
    HTTPPort string `env:"HTTP_PORT,default=8080"`
    GRPCPort string `env:"GRPC_PORT,default=9090"`

    DBDSN string `env:"DB_DSN,required"`

    ServiceName string `env:"SERVICE_NAME,required"`
    Environment string `env:"ENVIRONMENT,required"`
}
```

Carregamento:

```go
func Load() (*Config, error) {
    var cfg Config
    if err := envconfig.Process("", &cfg); err != nil {
        return nil, err
    }
    return &cfg, nil
}
```

---

## 7. Logging (OpenTelemetry)

Local: `internal/platform/logging/otel_logger.go`.

- Logs estruturados.
- Sempre incluir:
  - `service.name`
  - `environment`
  - `bifrost.stamp`
  - `bifrost.bounded_context`
  - `trace_id`, `span_id` (se existir span no contexto).

Uso:

```go
logger.Info("payment authorized",
    log.String("payment_id", paymentID),
    log.String("merchant_id", merchantID),
)
```

---

## 8. Tracing (OpenTelemetry)

Local: `internal/platform/tracing/tracing.go`.

- Exporter OTLP → OTel Collector.
- Propagação W3C (`traceparent`).

Uso:

```go
ctx, span := tracer.Start(ctx, "AuthorizePayment")
defer span.End()
```

---

## 9. Métricas (OpenTelemetry Metrics)

Local: `internal/platform/metrics/metrics.go`.

Naming:

- `bifrost_<bounded_context>_<service>_<metric>`

Exemplo:

```go
paymentsCounter, _ := meter.Int64Counter("bifrost_payments_authorized_total")
paymentsCounter.Add(ctx, 1)
```

---

## 10. Dockerfile Oficial

Local: `build/Dockerfile`.

```dockerfile
# Build stage
FROM golang:1.22-bookworm AS builder

WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

COPY . .

RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -o /bin/service ./cmd/api

# Runtime stage
FROM gcr.io/distroless/static:nonroot

COPY --from=builder /bin/service /bin/service

USER nonroot:nonroot

ENTRYPOINT ["/bin/service"]
```

---

## 11. Health Probes

Local: `internal/adapter/http/health_handler.go`.

Endpoints obrigatórios:

- `GET /health/live` → liveness (responde se o processo está vivo).
- `GET /health/ready` → readiness (checa conexões essenciais: DB, MQ, cache etc.).

---

## 12. Política de Testes

### 12.1. Testes Unitários (Obrigatórios)

Cobertura obrigatória para:

- `internal/domain/**`
- `internal/app/command/**`
- `internal/app/query/**`

Regras:

- Toda regra de negócio relevante deve ter teste unitário.
- Toda função/método público nessas camadas deve ter pelo menos um teste.
- Testes devem ser determinísticos.

Bibliotecas:

- `testing` (stdlib)
- `github.com/stretchr/testify/assert`
- `github.com/stretchr/testify/require`

### 12.2. Testes de Integração (Obrigatórios em Fronteiras Externas)

Obrigatórios para:

- `internal/adapter/db/**` (banco real com `testcontainers-go`).
- `internal/adapter/messaging/**` (RabbitMQ/Kafka/etc).
- Endpoints REST/gRPC críticos.

Estrutura sugerida:

```text
test/integration/db/**
test/integration/http/**
test/integration/grpc/**
```

### 12.3. Cobertura de Testes

Comando padrão:

```bash
go test ./... -coverprofile=coverage.out
```

Metas:

- Cobertura global: **≥ 80%**
- Cobertura em `internal/domain/**` e `internal/app/**`: **≥ 90%**

Diretórios excluídos das metas:

- `internal/adapter/db/sqlc/**`
- `api/proto/**`
- `cmd/**`
- mocks gerados.

---

## 13. Convenções Gerais

- Erros: usar `%w` + `errors.Is/As`.
- Validação: `github.com/go-playground/validator/v10`.
- JSON: respostas REST sempre em envelope:

```json
{
  "data": {...},
  "error": null,
  "meta": {...}
}
```

- Nunca logar dados sensíveis (PAN, CVV, chaves, tokens).
- Sempre propagar `context.Context`.
- IDs preferencialmente em UUIDv4 (ou ULID) conforme padrão Bifrost.

---

## 14. Checklist para Serviços Gerados pela IA

Todo serviço Go gerado pela IA deve:

1. Usar esta estrutura de diretórios.
2. Implementar DDD + Hexagonal + CQRS.
3. Seguir padrão de config via ENV.
4. Expor health checks `/health/live` e `/health/ready`.
5. Usar OTel para logs, traces e métricas.
6. Usar `pgx + sqlc` para acesso a dados (quando relacional).
7. Incluir testes unitários e de integração conforme política.
8. Fornecer Dockerfile compatível com K8s (distroless + non-root).
