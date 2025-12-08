# ADR-HUGINN-10: Estratégia de Idempotência com Chaves de Requisição

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost Platform Team
**Impacto:** Huginn, Yggdrasil Sidecar, Muninn SDK

## Contexto

Em redes de pagamentos, falhas de comunicação são comuns (timeouts, quedas de conexão). Quando o cliente (SDK) não recebe resposta, ele tende a retentar a operação.
Se o Huginn processar a retentativa como uma nova transação, ocorrerá **duplicidade de cobrança**, o que é um erro gravíssimo.
É necessário garantir que múltiplas requisições com a mesma intenção resultem em apenas uma execução de negócio.

## Decisão

Adotar uma estratégia de **Idempotência Estrita** baseada em chaves de requisição (`Idempotency-Key`):

1.  **Chave Única:** O cliente (Muninn SDK) deve gerar um UUID único para cada intenção de pagamento e enviá-lo no header `X-Idempotency-Key`.
2.  **Verificação no Sidecar:** Antes de processar, o Huginn consulta o Sidecar para verificar se já existe uma transação com essa chave.
3.  **Comportamento:**
    - **Se Nova:** Processa normalmente e grava o resultado associado à chave.
    - **Se Existente (Sucesso):** Retorna o mesmo resultado da execução anterior (replay), sem chamar a adquirente novamente.
    - **Se Existente (Em Processamento):** Retorna erro `409 Conflict` ou aguarda (com timeout) o término da primeira execução.
4.  **Janela de Retenção:** As chaves de idempotência devem ser armazenadas (no YugabyteDB/Redis) por um período mínimo (ex: 24h ou 7 dias) para cobrir janelas de retry e dúvidas do cliente.

## Justificativa

1.  **Segurança Financeira:** Elimina o risco de cobrança duplicada por retries automáticos.
2.  **Resiliência:** Permite que clientes e gateways intermediários façam retries agressivos sem medo de efeitos colaterais.
3.  **Consistência:** Garante que o estado final do sistema reflita exatamente a intenção do usuário (1 compra = 1 débito).

## Consequências

**Positivas:**

- Robustez contra falhas de rede e timeouts.
- Simplifica a lógica de retry no cliente (pode retentar "sem medo").

**Negativas:**

- Custo de armazenamento para manter o histórico de chaves.
- Latência adicional na "primeira perna" para verificar a existência da chave (mitigado pelo cache L1 do Sidecar).

## Conformidade

- Testes de integração devem simular envios paralelos e sequenciais da mesma chave e verificar se apenas 1 cobrança é gerada.
- O Huginn deve rejeitar requisições de autorização sem o header `X-Idempotency-Key`.

## Referências

- [Stripe API - Idempotent Requests](https://stripe.com/docs/api/idempotent_requests)
- [ADR-HUGINN-01: Statelessness](./ADR-HUGINN-01.md)
