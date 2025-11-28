---
id: ADR-MUNINN-08
title: Uso de Idempotency-Key Gerada no Dispositivo para Garantir Exactly-Once Delivery
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

Em redes móveis/lojas, falhas de conectividade são comuns: timeouts, retries manuais pelo operador, múltiplos cliques no botão “Pagar”.

Sem controle de idempotência, o backend poderia:

- Processar a mesma intenção de pagamento múltiplas vezes.
- Gerar múltiplas autorizações/cobranças para a mesma venda.

O Muninn.md define o conceito de **Idempotency-Key**, gerada pelo dispositivo (ex.: UUID v4), enviada em cada requisição.

## Decisão

Definir que o Muninn:

- **DEVE** gerar uma `idempotency_key` única por intenção de pagamento (geralmente UUID v4).
- **DEVE** enviar essa chave em todas as operações relevantes (authorize, confirm, cancel).
- Considera a combinação (`merchant_id`, `idempotency_key`) como identificador lógico da intenção.

O backend (Huginn/Yggdrasil) usa essa chave para garantir **Exactly-Once Delivery** de efeitos colaterais, mesmo que a mesma requisição chegue várias vezes.

## Consequências

### Positivas

- Protege contra duplicidade de cobrança causada por retries (automáticos ou manuais).
- Simplifica a reexecução segura de chamadas em caso de erros de rede.
- Permite estratégias de “at-least-once messaging” entre SDK e backend sem dores de duplicidade.

### Negativas

- Exige disciplina no cliente para não reutilizar a mesma chave em intenções realmente diferentes.
- Implementação cross-platform precisa ser consistente na geração e persistência da chave durante o fluxo.

## Alternativas Consideradas

- **Não usar idempotência**: inaceitável em pagamentos.
- **Idempotência baseada apenas em payload completo** (hash do corpo): mais frágil para mudanças futuras no contrato.

## Referências

- Stripe, Adyen, etc. – uso de Idempotency-Key em APIs de pagamento.
- Padrões de Exactly-Once Semantics em sistemas distribuídos.
