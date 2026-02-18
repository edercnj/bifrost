---
name: api-designer
description: "Skill: API Design — Revisa design de APIs REST no simulador de autorizador ISO 8583, cobrindo padrões, DTOs, status codes, segurança e conformidade com Regra 17."
allowed-tools: Read, Write, Edit, Bash, Grep, Glob
argument-hint: "[STORY-NNN]"
context: fork
agent: general-purpose
disable-model-invocation: false
---

# Skill: API Design

## Descrição
Guia para design de APIs REST no simulador de autorizador ISO 8583.

## Padrões

### URL Pattern
```
/api/v1/{resource}              → coleção (GET list, POST create)
/api/v1/{resource}/{id}         → item (GET, PUT, DELETE)
/api/v1/{resource}/{id}/{sub}   → sub-recurso
```

## DTOs como Records

### Request com Validação
```java
@RegisterForReflection
public record CreateMerchantRequest(
    @NotBlank @Size(max = 15) String mid,
    @NotBlank @Size(max = 100) String name,
    @NotBlank @Pattern(regexp = "\\d{11,14}") String document,
    @NotBlank @Size(min = 4, max = 4) String mcc
) {}
```

### Response Imutável
```java
@RegisterForReflection
public record MerchantResponse(
    Long id, String mid, String name, String mcc, String status,
    OffsetDateTime createdAt
) {}
```

## Error Response (RFC 7807)
```java
@RegisterForReflection
public record ProblemDetail(
    String type, String title, int status,
    String detail, String instance
) {}
```

## Resource Pattern
```java
@Path("/api/v1/merchants")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
public class MerchantResource {

    private final ManageMerchantUseCase useCase;

    @Inject
    public MerchantResource(ManageMerchantUseCase useCase) {
        this.useCase = useCase;
    }

    @GET
    public Response list(@QueryParam("page") @DefaultValue("1") int page,
                         @QueryParam("limit") @DefaultValue("20") int limit) {
        var result = useCase.list(page, limit);
        return Response.ok(result).build();
    }

    @POST
    @Transactional
    public Response create(@Valid CreateMerchantRequest request) {
        var merchant = useCase.create(request);
        return Response.created(URI.create("/api/v1/merchants/" + merchant.id()))
                       .entity(merchant)
                       .build();
    }
}
```

## Paginação
```java
@RegisterForReflection
public record PaginatedResponse<T>(
    List<T> data,
    PaginationInfo pagination
) {
    @RegisterForReflection
    public record PaginationInfo(int page, int limit, long total, int totalPages) {}
}
```

## Swagger/OpenAPI
- Automático via Quarkus SmallRye OpenAPI
- UI em: `/q/swagger-ui`
- Spec em: `/q/openapi`

## Status Codes

| Operação | Sucesso | Erros Comuns |
|----------|---------|-------------|
| GET lista | 200 OK | 400 Bad Request (filtro inválido) |
| GET item | 200 OK | 404 Not Found |
| POST | 201 Created (com Location header) | 400 Validation, 409 Conflict (duplicado) |
| PUT | 200 OK | 400 Validation, 404 Not Found |
| DELETE | 204 No Content | 404 Not Found |

## Validação de Entrada

Sempre usar `@Valid` em Resources:

```java
@POST
public Response create(@Valid CreateMerchantRequest request) {
    // request foi validado automaticamente por Bean Validation
    // Violações retornam 400 Bad Request automaticamente via ExceptionHandler
}
```

## Segurança

- **Dados Sensíveis:** NUNCA expor PAN completo em responses
- **Autenticação:** API Key via header `X-API-Key` (se necessário)
- **CORS:** Configurar apenas para domínios necessários
- **Rate Limiting:** Implementável por API Key (future)

## Endpoints do Projeto

```
# Merchants (Management API)
GET    /api/v1/merchants                    → Listar merchants (paginado)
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
GET    /api/v1/transactions                 → Listar transações (filtros, paginado)
GET    /api/v1/transactions/{id}            → Detalhe da transação
GET    /api/v1/transactions/summary         → Resumo/totalizações

# Health & Metrics (Built-in Quarkus)
GET    /q/health                            → Health geral
GET    /q/health/live                       → Liveness probe
GET    /q/health/ready                      → Readiness probe
GET    /q/metrics                           → OpenTelemetry metrics
```

## Serialização JSON

- **Datas:** ISO 8601 format (`2026-02-16T14:30:00Z`)
- **Campos:** camelCase em JSON (snake_case no banco)
- **Nulls:** Omitir campos null com `@JsonInclude(NON_NULL)`
- **Enums:** Serializar como string (`"APPROVED"`, não `0`)
- **Valores Monetários:** Centavos como `long` em JSON (ex: `1050` = 10.50)

## Anti-Padrões

- ❌ Verbos na URL (`/api/v1/createMerchant`) → usar substantivos + HTTP verb
- ❌ Retornar 200 para erros com `{ "error": true }` → usar status codes HTTP
- ❌ Expor JPA Entity diretamente → SEMPRE usar DTOs (Records)
- ❌ Retornar listas sem paginação → SEMPRE paginar grandes coleções
- ❌ Ignorar Content-Type → SEMPRE validar `application/json`
- ❌ Headers customizados → usar padrões HTTP (Accept, Authorization, Content-Type)

## Checklist de Review

- [ ] URLs usam padrão RESTful (substantivos, sem verbos)
- [ ] DTOs são Records com `@RegisterForReflection`
- [ ] Validação via `@Valid` em cada Resource POST/PUT
- [ ] Status codes corretos (201 para POST, 204 para DELETE)
- [ ] Paginação implementada para listas
- [ ] PAN/dados sensíveis NUNCA em responses
- [ ] Error responses seguem RFC 7807 (ProblemDetail)
- [ ] OpenAPI gerado automaticamente (`/q/swagger-ui`)
- [ ] Testes REST Assured para cada endpoint
