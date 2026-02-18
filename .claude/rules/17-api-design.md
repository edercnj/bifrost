# Regra 17 — Design de APIs REST

## Princípios
- **RESTEasy Reactive** (JAX-RS) via Quarkus
- **JSON** com Jackson para serialização
- **OpenAPI 3.0** para documentação (auto-gerado pelo Quarkus)
- **Versionamento** na URL: `/api/v1/`

## Estrutura de URLs
```
/api/v1/{resource}              → coleção
/api/v1/{resource}/{id}         → recurso específico
/api/v1/{resource}/{id}/{sub}   → sub-recurso
```

### Endpoints do Projeto
```
# Merchants
GET    /api/v1/merchants                    → Listar merchants
POST   /api/v1/merchants                    → Criar merchant
GET    /api/v1/merchants/{id}               → Buscar merchant por ID
PUT    /api/v1/merchants/{id}               → Atualizar merchant
DELETE /api/v1/merchants/{id}               → Desativar merchant (soft delete)

# Terminals (sub-recurso de Merchant)
GET    /api/v1/merchants/{id}/terminals     → Listar terminais do merchant
POST   /api/v1/merchants/{id}/terminals     → Criar terminal
GET    /api/v1/terminals/{tid}              → Buscar terminal por TID
PUT    /api/v1/terminals/{tid}              → Atualizar terminal

# Transactions (read-only, dashboard)
GET    /api/v1/transactions                 → Listar transações (filtros)
GET    /api/v1/transactions/{id}            → Detalhe da transação
GET    /api/v1/transactions/summary         → Resumo/totalizações

# Health (Quarkus built-in)
GET    /q/health                            → Health geral
GET    /q/health/live                       → Liveness
GET    /q/health/ready                      → Readiness
GET    /q/metrics                           → Métricas OpenTelemetry
```

## Status Codes
| Operação | Sucesso | Erros Comuns |
|----------|---------|-------------|
| GET lista | 200 OK | 400 Bad Request (filtro inválido) |
| GET item | 200 OK | 404 Not Found |
| POST | 201 Created (com Location header) | 400 Validation, 409 Conflict (duplicado) |
| PUT | 200 OK | 400 Validation, 404 Not Found |
| DELETE | 204 No Content | 404 Not Found |

## Request/Response DTOs (Records)
```java
// ✅ Request — com validação
@RegisterForReflection
public record CreateMerchantRequest(
    @NotBlank @Size(max = 15) String mid,
    @NotBlank @Size(max = 100) String name,
    @NotBlank @Size(min = 11, max = 14) String document,
    @NotBlank @Size(min = 4, max = 4) String mcc,
    boolean timeoutEnabled
) {}

// ✅ Response — imutável, sem dados sensíveis
@RegisterForReflection
public record MerchantResponse(
    Long id,
    String mid,
    String name,
    String documentMasked,  // CNPJ mascarado
    String mcc,
    boolean timeoutEnabled,
    String status,
    OffsetDateTime createdAt
) {}
```

## Resposta de Erro Padronizada (RFC 7807)
```java
@RegisterForReflection
public record ProblemDetail(
    String type,        // URI do tipo de erro
    String title,       // Título legível
    int status,         // HTTP status code
    String detail,      // Descrição detalhada
    String instance,    // URI da instância do erro
    Map<String, Object> extensions  // Campos adicionais
) {}
```

Exemplo de resposta de erro:
```json
{
  "type": "/errors/merchant-already-exists",
  "title": "Merchant Already Exists",
  "status": 409,
  "detail": "A merchant with MID '123456789012345' already exists",
  "instance": "/api/v1/merchants",
  "extensions": {
    "existingMid": "123456789012345"
  }
}
```

## Paginação
```json
{
  "data": [...],
  "pagination": {
    "page": 1,
    "limit": 20,
    "total": 150,
    "totalPages": 8
  }
}
```
Query params: `?page=1&limit=20&sort=createdAt,desc`

## Filtros (Transactions)
```
GET /api/v1/transactions?mti=1200&rc=00&from=2026-02-01&to=2026-02-15&mid=123&limit=50
```

## Serialização JSON
- Datas: ISO 8601 (`2026-02-16T14:30:00Z`)
- Campos: camelCase em JSON, snake_case no banco
- Nulls: omitir campos null (Jackson `@JsonInclude(NON_NULL)`)
- Enums: serializar como string (`"APPROVED"`, não `0`)

## Segurança
- Autenticação: API Key via header `X-API-Key`
- PAN: NUNCA expor completo em responses
- Rate limiting: configurável por API Key
- CORS: configurar para frontend se necessário

## ExceptionMapper — Padrão Obrigatório (Duplo)

O projeto usa **dois ExceptionMappers** complementares para tratamento de erros REST:

### SimulatorExceptionMapper — Exceções de Domínio

Mapeia exceções do domínio para respostas RFC 7807 usando **pattern matching switch**:

```java
@Provider
public class SimulatorExceptionMapper implements ExceptionMapper<RuntimeException> {

    @Context
    UriInfo uriInfo;

    @Override
    public Response toResponse(RuntimeException exception) {
        var problemDetail = switch (exception) {
            case MerchantNotFoundException e -> ProblemDetail.notFound(
                "Merchant not found: " + e.getIdentifier(), uriInfo.getPath());
            case MerchantAlreadyExistsException e -> ProblemDetail.conflict(
                "Merchant with MID '%s' already exists".formatted(e.getMid()),
                uriInfo.getPath(), Map.of("existingMid", e.getMid()));
            case TerminalNotFoundException e -> ProblemDetail.notFound(
                "Terminal not found: " + e.getIdentifier(), uriInfo.getPath());
            case TerminalAlreadyExistsException e -> ProblemDetail.conflict(
                "Terminal with TID '%s' already exists".formatted(e.getTid()),
                uriInfo.getPath(), Map.of("existingTid", e.getTid()));
            case InvalidDocumentException e -> ProblemDetail.badRequest(
                e.getMessage(), uriInfo.getPath());
            default -> {
                LOG.errorf("Unexpected error on %s: %s", uriInfo.getPath(), exception.getMessage());
                yield ProblemDetail.internalError("Internal processing error", uriInfo.getPath());
            }
        };
        return Response.status(problemDetail.status()).entity(problemDetail).build();
    }
}
```

### ConstraintViolationExceptionMapper — Validação de Bean

Extrai violações campo a campo de `ConstraintViolationException`:

```java
@Provider
public class ConstraintViolationExceptionMapper implements ExceptionMapper<ConstraintViolationException> {

    @Context
    UriInfo uriInfo;

    @Override
    public Response toResponse(ConstraintViolationException exception) {
        var violations = exception.getConstraintViolations().stream()
            .collect(Collectors.groupingBy(
                v -> extractFieldName(v.getPropertyPath()),
                Collectors.mapping(ConstraintViolation::getMessage, Collectors.toList())
            ));
        var problemDetail = ProblemDetail.validationError(
            "Validation failed", uriInfo.getPath(), violations);
        return Response.status(400).entity(problemDetail).build();
    }
}
```

**Regras:**
- SEMPRE usar pattern matching switch (Java 21) no `SimulatorExceptionMapper`
- Cada nova exceção de domínio DEVE ter um `case` correspondente
- O `default` DEVE logar em ERROR e retornar 500 genérico (nunca expor stack trace)
- `ConstraintViolationExceptionMapper` agrupa violações por campo para facilitar exibição no frontend

## ProblemDetail — Factory Methods

O record `ProblemDetail` possui factory methods para cada tipo de erro, centralizando a criação:

```java
@RegisterForReflection
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ProblemDetail(
    String type, String title, int status, String detail,
    String instance, Map<String, Object> extensions
) {
    public static ProblemDetail notFound(String detail, String instance) {
        return new ProblemDetail("/errors/not-found", "Not Found", 404, detail, instance, null);
    }

    public static ProblemDetail conflict(String detail, String instance, Map<String, Object> extensions) {
        return new ProblemDetail("/errors/conflict", "Conflict", 409, detail, instance, extensions);
    }

    public static ProblemDetail badRequest(String detail, String instance) {
        return new ProblemDetail("/errors/bad-request", "Bad Request", 400, detail, instance, null);
    }

    public static ProblemDetail validationError(String detail, String instance, Map<String, List<String>> violations) {
        return new ProblemDetail("/errors/validation-error", "Validation Error", 400, detail, instance,
            Map.of("violations", violations));
    }

    public static ProblemDetail internalError(String detail, String instance) {
        return new ProblemDetail("/errors/internal-error", "Internal Server Error", 500, detail, instance, null);
    }
}
```

**Regras:**
- Cada novo tipo de erro (status code) DEVE ter factory method correspondente
- NUNCA construir `ProblemDetail` diretamente com `new` — usar factory methods
- O campo `type` segue o padrão `/errors/{slug-do-erro}`

## PaginatedResponse\<T\> — Wrapper Genérico

Todas as listagens paginadas usam o wrapper `PaginatedResponse<T>`:

```java
@RegisterForReflection
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PaginatedResponse<T>(
    List<T> data,
    PaginationInfo pagination
) {
    @RegisterForReflection
    public record PaginationInfo(int page, int limit, long total, int totalPages) {}

    public static <T> PaginatedResponse<T> of(List<T> data, int page, int limit, long total) {
        int totalPages = (int) Math.ceil((double) total / limit);
        return new PaginatedResponse<>(data, new PaginationInfo(page, limit, total, totalPages));
    }
}
```

**Uso no Resource:**
```java
@GET
public PaginatedResponse<MerchantResponse> list(
        @QueryParam("page") @DefaultValue("0") int page,
        @QueryParam("limit") @DefaultValue("20") int limit) {
    var merchants = service.listMerchants(page, limit);
    var total = service.countMerchants();
    var responses = merchants.stream().map(MerchantDtoMapper::toResponse).toList();
    return PaginatedResponse.of(responses, page, limit, total);
}
```

**Regras:**
- `page` é **0-based** internamente (Panache padrão)
- SEMPRE usar factory method `PaginatedResponse.of()` para criar instâncias
- `PaginationInfo` é nested record — DEVE ter `@RegisterForReflection` separado

## OpenAPI @Schema — Anotações Obrigatórias

Todos os DTOs REST DEVEM ter anotações `@Schema` do MicroProfile OpenAPI:

```java
@RegisterForReflection
@Schema(description = "Request para criação de merchant")
public record CreateMerchantRequest(
    @NotBlank @Size(max = 15)
    @Schema(description = "Merchant Identifier (MID)", example = "123456789012345", maxLength = 15)
    String mid,

    @NotBlank @Size(max = 100)
    @Schema(description = "Nome legal do merchant", example = "Loja Teste LTDA", maxLength = 100)
    String name,

    @NotBlank @Size(min = 11, max = 14) @Pattern(regexp = "\\d{11,14}")
    @Schema(description = "CPF (11 dígitos) ou CNPJ (14 dígitos)", example = "12345678000190")
    String document,

    @NotBlank @Size(min = 4, max = 4) @Pattern(regexp = "\\d{4}")
    @Schema(description = "Merchant Category Code", example = "5411")
    String mcc
) {}
```

**Regras:**
- `@Schema` na **classe** com `description`
- `@Schema` em **cada campo** com `description` e `example`
- Nested records TAMBÉM devem ter `@Schema` em classe e campos
- `example` deve conter valor realista e válido
- Não usar `@Schema` em campos internos que não aparecem na API

## Anti-Padrões
- ❌ Verbos na URL (`/api/v1/createMerchant`) → usar substantivos + HTTP verb
- ❌ Retornar 200 para erros com `{ "error": true }` → usar status codes HTTP
- ❌ Expor JPA Entity diretamente → SEMPRE usar DTOs (Records)
- ❌ Retornar listas sem paginação → SEMPRE paginar
- ❌ Ignorar Content-Type → SEMPRE validar `application/json`
- ❌ Construir `ProblemDetail` com `new` diretamente → usar factory methods
- ❌ ExceptionMapper sem log no `default` → erros inesperados devem ser logados
- ❌ DTOs REST sem `@Schema` → documentação OpenAPI incompleta
