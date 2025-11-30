# 🟧 Bifrost — Golden Template RabbitMQ & Mensageria

Padrão oficial para uso de RabbitMQ (ou broker equivalente) no Bifrost.

---

## 1. Objetivo

- Padronizar **nomes de exchanges, filas e DLQs**.
- Padronizar **regras de retry e dead-letter**.
- Padronizar **headers de correlação e telemetria**.
- Definir modelo mínimo de mensagem (eventos, comandos).

---

## 2. Naming Convention

### 2.1. Exchanges

Formato:

```text
bifrost.<bounded-context>.<service>.exchange
```

Exemplo:

- `bifrost.payments.auth-service.exchange`
- `bifrost.ledger.writer-service.exchange`

### 2.2. Queues

Formato:

```text
bifrost.<bounded-context>.<service>.<purpose>.queue
```

Exemplo:

- `bifrost.payments.auth-service.authorize.queue`
- `bifrost.payments.auth-service.refund.queue`

### 2.3. DLQ

Formato:

```text
<queue>.dlq
```

Exemplo:

- `bifrost.payments.auth-service.authorize.queue.dlq`

---

## 3. Tipo de Exchange

- **Commands:** `direct`
- **Domain Events:** `topic`
- **Dead Letters:** `direct` específica para DLQ (se necessário).

---

## 4. Retry & DLQ

### 4.1. Política Padrão

- Sem retry infinito na fila principal.
- Estrutura:

1. Fila principal:
   - recebe mensagem.
   - se falha processar:
     - encaminhar para fila de retry com TTL (delay).
2. Fila de retry:
   - TTL expirado → retorna para fila principal.
3. Após N tentativas:
   - enviar para DLQ definitiva (`<queue>.dlq`).

### 4.2. Headers de Controle

- `x-retry-count` (int): qtd de tentativas.
- `x-first-failure-timestamp` (string, RFC3339).

Consumidor deve:

- ler `x-retry-count`;
- decidir se reencaminha para retry ou DLQ.

---

## 5. Headers de Correlação

Todos os produtores e consumidores devem usar os headers abaixo:

- `x-correlation-id` — ID de correlação da requisição original.
- `x-causation-id` — ID do evento/comando que causou esta mensagem.
- `x-tenant-id` — tenant Bifrost (quando multi-tenant).
- `x-stamp-id` — identificação do stamp/região.
- `traceparent` — header W3C Trace Context (para OTel).

A IA nunca deve inventar nomes alternativos para esses campos.

---

## 6. Modelo de Mensagem

Formato padrão: **JSON** (ou Protobuf se definido globalmente).  
Envelope mínimo:

```json
{
  "event_id": "uuid",
  "event_type": "payment.authorized",
  "occurred_at": "2025-01-01T12:34:56Z",
  "data": {
    "payment_id": "pay_123",
    "merchant_id": "m_999",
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

Para comandos, `event_type` pode ser `command.<nome>`  
Ex.: `command.payment.authorize`.

---

## 7. Criação de Filas e Exchanges

Regra:

- Filas, exchanges e bindings **não são criados diretamente pelo código** de produção.
- Devem ser definidos:
  - via Terraform, OU
  - via chart Helm de infraestrutura.

O código pode:
- validar que os recursos existem;
- falhar de forma clara se não existirem.

> Ambientes dev/CI que simulam AWS devem usar **LocalStack** para qualquer recurso AWS usado pelo Terraform (state/locks). Ver [ADR-BIFROST-23](../architecture/Bifrost/ADR/ADR-BIFROST-23.md).

---

## 8. Padrão de Consumer em Go

Consumidor deve:

1. Ler a mensagem.
2. Desserializar o envelope.
3. Verificar headers (`x-retry-count`, `x-correlation-id`, etc.).
4. Processar comando/evento.
5. Em caso de erro:
   - se ainda não atingiu N tentativas → encaminhar para fila de retry.
   - se atingiu N tentativas → enviar para DLQ.

Checklist de boas práticas:

- Não bloquear a thread de consumo com operações longas (usar worker pool).
- Usar `context.Context` e timeouts.
- Logar **sem dados sensíveis**, sempre com `correlation_id`, `event_id`, `trace_id`.

---

## 9. Padrão de Exchanges por Tipo

Sugestão:

- `bifrost.<bc>.<service>.commands` → commands (direct).
- `bifrost.<bc>.events` → eventos de domínio (topic).
- `bifrost.<bc>.<service>.dlx` → dead-letter exchanges.

---

## 10. Checklist para IA (Mensageria)

Ao gerar código ou infra de mensageria, a IA deve:

1. Usar naming convention definida (exchange, queue, DLQ).
2. Sempre incluir headers de correlação (`x-correlation-id`, etc.).
3. Usar envelope JSON com campos `event_id`, `event_type`, `occurred_at`, `data`, `metadata`.
4. Implementar fluxo de retry + DLQ com contagem de tentativas.
5. Nunca criar filas/exchanges “mágicas” em runtime sem que estejam também em Terraform/Helm.
