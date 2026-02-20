---
id: bifrost-core
title: Bifrost Core & Common Libs
type: Component-Architecture
version: 3.0.0
compatibility: ["bifrost-v3.0"]
tech_stack: ["Go 1.22", "Java 21", "Protobuf"]
domain: Platform-Core
owners: ["Bifrost Core Team"]
status: Final
---

# Bifrost Core & Common Libs

**Bifrost Core** não é um serviço implantável, mas a **Standard Library**
(shared kernel) e as **Definições de Protocolo** que unem o ecossistema. Ele
garante consistência em logging, tratamento de erros, concorrência e segurança
através de todos os microsserviços Poliglotas (Go e Java).

> [!NOTE] > **Versioning**: A versão `3.0.0` da lib `bifrost-core` deve ser
> compatível com a release `3.0.x` da Plataforma. Mudanças na lib que quebrem
> contratos (Protobuf) forçam um bump de versão major na plataforma.

> [!NOTE] > **Versioning**: A versão `3.0.0` da lib `bifrost-core` deve ser
> compatível com a release `3.0.x` da Plataforma. Mudanças na lib que quebrem
> contratos (Protobuf) forçam um bump de versão major na plataforma.

## 1. Arquitetura Interna (Common Libs)

A biblioteca `bifrost-common` implementa interesses transversais padronizados
para a plataforma.

### 1.1 Visão Modular (Go & Java)

```mermaid
classDiagram
    namespace Interceptors {
        class AuthInterceptor {
            +ValidateToken(ctx)
            +ExtractClaims(ctx)
        }
        class LogInterceptor {
            +LogRequest(ctx)
            +LogResponse(ctx)
        }
        class MetricInterceptor {
            +RecordLatency()
            +IncCounter()
        }
    }

    namespace Utils {
        class CryptoUtils {
            +Sign(payload)
            +Verify(sig, cert)
        }
        class ContextUtils {
            +FromMetadata(ctx)
            +ToMetadata(ctx)
        }
    }

    namespace Protocol {
        class ErrorFactory {
            +New(code, msg)
            +Wrap(err)
        }
    }

    AuthInterceptor --> ContextUtils : Uses
    LogInterceptor --> ContextUtils : Uses
    CryptoUtils ..> Vault : Reads Secrets
    Service ..> AuthInterceptor : Injects
    Service ..> ErrorFactory : Returns
```

---

## 2. Especificações da API (Protocolo)

### 2.1 Envelope de Resposta Padrão

Todos os métodos gRPC unários geralmente retornam entidades, mas para gateways
REST/GraphQL, envelopes encapsulados são usados.

**Estrutura de Envelope JSON:**

```json
{
  "data": { ... },
  "meta": {
    "requestId": "req-123-abc",
    "timestamp": "2026-01-01T10:00:00Z",
    "server": "huginn-br-1"
  },
  "errors": [] // Vazio em sucesso
}
```

### 2.2 Modelo de Erro Padrão (Protobuf)

Mapeamos RFC 7807 para o `google.rpc.Status` do Protobuf.

```protobuf
syntax = "proto3";
package bifrost.common.v1;

message ErrorDetail {
  string domain = 1;       // ex: "Payment", "Identity"
  string reason = 2;       // ex: "INSUFFICIENT_FUNDS"
  string message = 3;      // Legível por humanos
  map<string, string> metadata = 4; // Contexto Extra
}

// Mapeia para códigos HTTP 400-500
enum ErrorCode {
  OK = 0;
  INVALID_ARGUMENT = 400;
  UNAUTHENTICATED = 401;
  PERMISSION_DENIED = 403;
  NOT_FOUND = 404;
  INTERNAL = 500;
  UNAVAILABLE = 503;
}
```

---

## 3. Lógica de Dados (Shared Kernel)

### 3.1 Tratamento de Chave de Idempotência

Lógica compartilhada para deduplicação usando Redis/Dragonfly.

**Algoritmo:**

1. Hash `(ClientId, IdempotencyKey)` -> `LockID`.
2. `SETNX LockID "PROCESSING" EX 30s`.
3. Se existe e valor é "PROCESSING" -> Retorna `409 Conflict`.
4. Se existe e é Resultado -> Retorna Resultado Salvo.
5. Processa -> Salva Resultado -> `TTL 24h`.

### 3.2 Utilitários Criptográficos (ECDSA)

Wrapper padrão para assinar/verificar payloads (usado por Heimdall, Svalinn,
Muninn).

- **Curva**: NIST P-256 (secp256r1).
- **Formato**: ASN.1 DER para assinaturas.
- **Hashing**: SHA-256 antes da assinatura.

---

## 4. Configuração

A biblioteca `bifrost-common` lê estas variáveis para se configurar
automaticamente na inicialização.

| Variável                 | Tipo   | Padrão | Descrição                        |
| :----------------------- | :----- | :----- | :------------------------------- |
| `LOG_LEVEL`              | Enum   | `INFO` | `DEBUG`, `INFO`, `WARN`, `ERROR` |
| `BIFROST_REGION`         | String | -      | Injeta tag de Região em métricas |
| `BIFROST_ENV`            | String | `dev`  | `dev`, `staging`, `prod`         |
| `OTEL_EXPORTER_Endpoint` | URL    | -      | Endpoint Jaeger/Tempo            |
| `VAULT_ADDR`             | URL    | -      | Endereço HashiCorp Vault         |

---

## 5. Exemplos de Implementação

### 5.1 Injeção de Interceptors (Go)

```go
import (
    "google.golang.org/grpc"
    "github.com/bifrost/core/interceptors"
)

func main() {
    // Chain padrão: Context -> Log -> Metrics -> Auth -> Trace
    opts := []grpc.ServerOption{
        grpc.ChainUnaryInterceptor(
            interceptors.ContextIDInterceptor(),
            interceptors.ZapLoggerInterceptor(),
            interceptors.PrometheusInterceptor(),
            interceptors.SpiffeAuthInterceptor(),
        ),
    }

    srv := grpc.NewServer(opts...)
    // ... registro dos serviços
}
```

### 5.2 Tratamento de Erro Conformant (Java)

```java
import io.bifrost.core.exception.BifrostException;
import io.bifrost.core.proto.ErrorCode;

public void processPayment(PaymentRequest req) {
    if (req.getAmount() <= 0) {
        throw new BifrostException(
            ErrorCode.INVALID_ARGUMENT,
            "Payment",
            "INVALID_AMOUNT",
            "O valor da transação deve ser positivo."
        );
    }
}
```

---

## 6. Padrões de Observabilidade

### 5.1 Métricas Padrão

Todo serviço importando `bifrost-common` exporta automaticamente:

| Nome da Métrica                 | Tipo      | Descrição                 |
| :------------------------------ | :-------- | :------------------------ |
| `grpc_server_handled_total`     | Counter   | Total RPCs por cód/método |
| `grpc_server_handling_seconds`  | Histogram | Latência por método       |
| `go_goroutines` / `jvm_threads` | Gauge     | Concorrência Runtime      |
| `process_uptime_seconds`        | Counter   | Uptime do Serviço         |

### 5.2 Formato de Log (JSON)

```json
{
  "level": "info",
  "ts": 1672569600.0,
  "logger": "bifrost.payment",
  "msg": "Transaction processed",
  "traceId": "1234567890abcdef",
  "spanId": "abcdef1234567890",
  "merchantId": "M-123",
  "amount": 100.5
}
```
