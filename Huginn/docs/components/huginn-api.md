---
id: huginn-api
title: Huginn API (Gateway)
type: Component-Architecture
version: 3.0.0
compatibility: ["huginn-v3.0"]
tech_stack: ["Java 21", "gRPC", "REST"]
domain: Transaction-API
owners: ["Bifrost Payment Team"]
status: Final
---

## Huginn API (Gateway)

**Huginn API** é a porta de entrada de alta performance para transações financeiras. Otimizada para baixa latência e alto throughput.

## 1. Arquitetura Interna

O Gateway faz validações sintáticas (Schema) e de Segurança (mTLS) antes de chamar o Core.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Huginn_Gateway ["Huginn Gateway"]
        Protocol[ISO8583 / JSON Parser]
        Auth[mTLS Terminator]
        RateLimit[Token Bucket Limiter]

        Client --> Auth
        Auth --> RateLimit
        RateLimit --> Protocol
        Protocol --> Core["Huginn Core (In-Proc)"]
    end
```

---

## 2. Especificações da API

Aceita múltiplos protocolos para compatibilidade com legados (ISO8583) e modernidade (gRPC).

### 2.1 gRPC (Recomendado)

```protobuf
service PaymentSwitch {
  // Transação síncrona (< 3s)
  rpc Authorize(AuthRequest) returns (AuthResponse);

  // Estorno / Cancelamento
  rpc Reverse(ReverseRequest) returns (ReverseResponse);
}

message AuthRequest {
  string merchant_id = 1;
  string terminal_id = 2;
  int64 amount_cents = 3;
  CardData card = 4;
  map<string, string> metadata = 5;
}
```

### 2.2 Headers Especiais

Para garantir rastreabilidade end-to-end:

- `X-Bifrost-Trace-ID`: Obrigatório. De Muninn até Banco Emissor.
- `X-Bifrost-Idempotency-Key`: UUIDv4. Usado para retry automático.

---

## 3. Configuração

| Variável        | Tipo | Padrão | Descrição                 |
| :-------------- | :--- | :----- | :------------------------ |
| `MAX_BODY_SIZE` | Size | `64KB` | Previne ataques DoS       |
| `IDLE_TIMEOUT`  | Dur  | `30s`  | Keepalive de conexões TCP |

---

## 4. Observabilidade

| Nome da Métrica          | Tipo    | Descrição                       |
| :----------------------- | :------ | :------------------------------ |
| `huginn_ingress_tps`     | Gauge   | Transações por segundo          |
| `huginn_protocol_errors` | Counter | Falhas de parseamento (Bad Req) |
