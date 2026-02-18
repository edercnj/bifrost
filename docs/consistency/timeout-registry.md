# Timeout Registry

Este documento centraliza a definição de timeouts para todas as comunicações inter-serviços do Bifrost.
**Objetivo:** Evitar falhas em cascata e garantir fail-fast.

## Regra Geral

- **Connect Timeout:** 1s (intra-region), 2s (cross-region).
- **Read Timeout:** Depende do SLA do serviço chamado.
- **Retries:** Max 3 tentativas com Backoff Exponencial.

## Tabela de Timeouts (SLA)

| Origem  | Destino  | Operação         | Timeout (ms) | Retry Policy       | Justificativa                                       |
| ------- | -------- | ---------------- | ------------ | ------------------ | --------------------------------------------------- |
| Muninn  | Heimdall | Get Topology     | 5000         | 3x, exp backoff    | Crítico para inicialização.                         |
| Muninn  | Brokkr   | Send Tx (ISO)    | 15000        | 0x (client retry)  | Transação financeira é longa.                       |
| Huginn  | Forseti  | Settlement Async | N/A          | DLQ após 5x        | Processamento assíncrono via RabbitMQ.              |
| Huginn  | Mimir    | Get BIN Info     | 200          | 2x, 50ms jitter    | Cache local deve mitigar. Alta performance exigida. |
| Huginn  | Vanir    | Get Merchant     | 300          | 2x, 50ms jitter    | Consulta crítica no hot path.                       |
| Sindri  | AWS API  | Create Cluster   | 300000       | Crossplane default | Provisionamento de infra é lento.                   |
| Svalinn | Vault    | Sign CSR         | 2000         | 3x, exp backoff    | Operação criptográfica pode ser lenta sob carga.    |

## Observabilidade

- Todo timeout deve gerar uma métrica `http.client.timeout_count` tagiada por `dependency`.
- Todo timeout deve gerar um log `WARN` com `trace_id`.
