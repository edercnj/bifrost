# 🟦 Bifrost — Golden Template API Contracts (REST, gRPC, Eventos)

Padrão oficial de contratos de APIs (REST/gRPC) e eventos de domínio para o Bifrost.

---

## 1. Objetivo

- Padronizar formato de APIs REST (OpenAPI).
- Padronizar APIs gRPC (protobuf).
- Padronizar envelope de eventos de domínio.
- Facilitar interoperabilidade entre serviços e consumidores externos.

---

## 2. REST (HTTP + JSON)

### 2.1. Versionamento de Path

- Prefixo de versão no path:

```text
/api/v1/<resource>
```

### 2.2. Envelope de Resposta

Padrão para sucesso:

```json
{
  "data": { },
  "error": null,
  "meta": {
    "correlation_id": "uuid",
    "trace_id": "abc..."
  }
}
```

Padrão para erro:

```json
{
  "data": null,
  "error": {
    "code": "PAYMENT_NOT_FOUND",
    "message": "Payment not found",
    "details": [
      {
        "field": "payment_id",
        "message": "must be a valid UUID"
      }
    ]
  },
  "meta": {
    "correlation_id": "uuid",
    "trace_id": "abc..."
  }
}
```

### 2.3. Paginação

Padrão com `limit` + `cursor`:

Query params:

- `limit` (int, default=50, max=1000)
- `cursor` (string, opcional)

Resposta:

```json
{
  "data": [ ... ],
  "error": null,
  "meta": {
    "next_cursor": "opaque-string-or-null",
    "limit": 50
  }
}
```

### 2.4. Idempotência

Para operações sensíveis (ex.: criação de pagamento):

- Header obrigatório:
  - `Idempotency-Key: <uuid|token>`
- Servidor deve:
  - detectar requisições repetidas,
  - retornar mesma resposta enquanto estado for idempotente.

---

## 3. gRPC

### 3.1. Naming

- Pacotes:

```proto
package bifrost.payments.v1;
```

- Serviço:

```proto
service PaymentService {
  rpc AuthorizePayment(AuthorizePaymentRequest) returns (AuthorizePaymentResponse);
}
```

### 3.2. Tipos Comuns

- Usar `google.protobuf.Timestamp` para datas/horas.
- Usar `string` para IDs (UUID) e amounts high-precision podem ser string ou `int64` em centavos.

### 3.3. Erros

- Usar `google.rpc.Status` ou mapping de gRPC status → erros Bifrost.
- Campos mínimos:
  - `code` (enum gRPC),
  - `message`,
  - `details` (campo repetido).

---

## 4. Eventos de Domínio

### 4.1. Naming

Formato:

```text
<context>.<entity>.<event>
```

Exemplos:

- `payments.payment.authorized`
- `payments.payment.captured`
- `ledger.entry.recorded`

### 4.2. Envelope

```json
{
  "event_id": "uuid",
  "event_type": "payments.payment.authorized",
  "version": 1,
  "occurred_at": "2025-01-01T12:34:56Z",
  "data": {
    "payment_id": "pay_123",
    "amount": 1000,
    "currency": "BRL"
  },
  "metadata": {
    "tenant_id": "tenant-1",
    "stamp_id": "sa-east-1-a",
    "correlation_id": "corr-123",
    "causation_id": "evt-999"
  }
}
```

### 4.3. Versionamento

- Campo `version` obrigatório.
- Mudanças *breaking* em `data` → incremento de versão.
- Consumidores devem ser tolerantes a campos extras.

---

## 5. OpenAPI

- Arquivos em `api/openapi/<service>.yaml`.
- Devem respeitar:
  - versionamento de path (`/api/v1`),
  - envelope `data/error/meta`,
  - paginação padronizada.

---

## 6. Checklist para IA (APIs & Eventos)

Ao gerar contratos de API, a IA deve:

1. Usar `api/v1` no path.
2. Sempre envolver resposta em `{ data, error, meta }`.
3. Usar paginação com `limit` + `cursor` onde houver listagem.
4. Incluir `Idempotency-Key` para operações de criação sensíveis.
5. Em gRPC, usar pacotes `bifrost.<context>.v<version>`.
6. Para eventos, seguir envelope e naming `context.entity.event`.
