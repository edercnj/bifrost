# Bifrost Timeout Registry

Este documento centraliza a referência de timeouts, retries e políticas de resiliência para todos os componentes da plataforma Bifrost. O objetivo é garantir consistência no comportamento de falhas e evitar "resource exhaustion" em cascata.

## 1. Princípios Gerais

1.  **Fail Fast:** Preferimos falhar rápido e liberar o cliente/thread do que segurar conexões em estados incertos.
2.  **Context Deadline Propagation:** O timeout deve ser propagado desde a borda (SDK) até os clientes internos. Se o prazo de 15s expirou, todos devem cancelar o processamento imediatamente.
3.  **Client-Side Load Balancing (CSLB):** Timeouts de conexão são agressivos (3s) para forçar failover rápido para outras células ou provedores.
4.  **Jitter Obrigatório:** Todo retry deve incluir jitter (aleatoriedade) para evitar o problema de _Thundering Herd_.

## 2. Matriz de Timeouts

### 2.1 Muninn (Smart SDK & Edge)

| Origem  | Destino         | Tipo        | Valor   | Retries | Jitter | Descrição                                                              |
| :------ | :-------------- | :---------- | :------ | :------ | :----- | :--------------------------------------------------------------------- |
| **SDK** | Heimdall (CDN)  | Connect     | **3s**  | 0       | -      | Tempo para conectar na CDN. Falha aciona fallback para Seed.           |
| **SDK** | Heimdall (Seed) | Connect     | **5s**  | 3       | 0-5s   | Conexão com infra de emergência. Requer Jitter agressivo.              |
| **SDK** | Heimdall        | Read        | **3s**  | -       | -      | Tempo para download do JSON de topologia.                              |
| **SDK** | Bifrost Ingress | Transaction | **15s** | 0       | -      | **Hard Deadline** da transação financeira. Inclui RTT + Processamento. |
| **SDK** | Bifrost Ingress | Connect     | **3s**  | 1       | -      | Conexão mTLS com o Gateway. Falha aciona troca de Cell.                |

### 2.2 Huginn (Orquestrador)

| Origem        | Destino           | Tipo    | Valor     | Retries | Jitter | Descrição                                             |
| :------------ | :---------------- | :------ | :-------- | :------ | :----- | :---------------------------------------------------- |
| **Core**      | Adquirente        | Context | **15s**   | 0       | -      | Timeout de Negócio. Aciona `TransactionTimeoutEvent`. |
| **Core**      | Yggdrasil Sidecar | gRPC    | **200ms** | 3       | 10ms   | Comunicação localhost (Data Plane). Baixa latência.   |
| **Connector** | Adquirente (TCP)  | Connect | **2s**    | 3       | 100ms  | Re-estabelecimento de túnel TCP.                      |
| **Worker**    | YugabyteDB        | Query   | **2s**    | 2       | -      | Queries OLTP padrão.                                  |

### 2.3 Heimdall (Discovery)

| Origem        | Destino          | Tipo  | Valor  | Retries | Jitter | Descrição                               |
| :------------ | :--------------- | :---- | :----- | :------ | :----- | :-------------------------------------- |
| **Publisher** | MinIO Global     | Write | **2s** | 3       | 500ms  | Upload de mapa de topologia.            |
| **Publisher** | Vault (KMS)      | Sign  | **1s** | 3       | 100ms  | Assinatura digital do payload JSON.     |
| **SDK**       | Key Distribution | Read  | **3s** | 1       | -      | Download de chave pública para rotação. |

## 3. Políticas de Retry e Backoff

As políticas de retry devem seguir o padrão **Exponential Backoff with Jitter**:

```
Delay = min(Base * (2 ^ Attempt), MaxDelay) + Random(0, Jitter)
```

- **Transações Financeiras:** **NÃO** realizamos retries automáticos de transações de venda (risco de duplicação), exceto em falhas de conexão TCP _antes_ do envio dos dados (Connection Reset). A idempotência deve ser garantida pela `idempotency_key`.
- **Operações Idempotentes (Voids, Reversals):** Retries infinitos são permitidos (com backoff) até o sucesso, pois o resultado final é convergente.
- **Topologia (Reads):** Retries agressivos com jitter alto para evitar sobrecarga dos Seed Nodes.

## 4. Definições de SLA (Service Level Agreement)

Os timeouts acima derivam dos seguintes SLAs internos:

- **Latência P99 (Interna):** < 200ms
- **Latência P99 (E2E):** < 2s (Redes móveis 4G)
- **Tempo de Recuperação (Failover):** < 5s
