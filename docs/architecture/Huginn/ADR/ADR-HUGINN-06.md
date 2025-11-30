---
id: ADR-HUGINN-06
title: Tratamento de Ghost Transactions via Late Reversal nos Conectores
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Há um descompasso natural entre:

- O **timeout de negócio** aceitável para o cliente (ex.: 15 segundos).
- O **tempo máximo** que uma adquirente pode levar para responder (ex.: 30 segundos ou mais). fileciteturn6file0

Se o Huginn esperar a adquirente indefinidamente, a experiência do usuário fica inaceitável. Se desistir cedo, podem surgir **Ghost Transactions**: autorizações aprovadas tardiamente cujo cliente já foi informado de falha/timeout.

## Decisão

Adotar o padrão **Late Reversal** movendo a responsabilidade para o Conector ISO8583:

- O Huginn define um **Context Deadline** (ex.: 15s) para a chamada gRPC ao Conector.
- Se o deadline estoura, o Huginn:
  - Cancela a chamada (ctx.Done).
  - Retorna erro/timeout ao SDK.
- O Conector continua aguardando a resposta da adquirente:
  - Se, após o timeout do Huginn, a adquirente retornar **APPROVED**, o Conector:
    - Detecta a transação como **Ghost**.
    - Dispara automaticamente um **Void/Reversal** para neutralizar a cobrança.
    - Publica um `GHOST_REVERSED_EVENT` para auditoria.

## Consequências

### Positivas

- Garante boa UX (o cliente não fica 30s esperando) sem risco de cobrança indevida.
- Isola a complexidade de Ghost Transactions na camada de Conectores, mais próxima da realidade ISO8583.
- Mantém coerência com a visão de Event Sourcing (eventos de ghost e reversal são registrados).

### Negativas

- Mais lógica de negócio nos Conectores, que deixam de ser apenas _thin translators_.
- Requer monitoramento forte de Ghosts e reversais para detectar problemas crônicos de latência em adquirentes.

## Alternativas Consideradas

- **Esperar a adquirente pelo tempo máximo de socket:** melhor consistência imediata, mas UX ruins e risco de quedas de conexão do cliente.
- **Ignorar respostas tardias:** inaceitável, pois poderia resultar em cobrança sem registro correto no sistema do Bifrost.

## Referências

- Padrões de timeout vs cancelamento em sistemas distribuídos (context em Go, Circuit Breakers).
- Práticas em gateways de pagamento para tratamento de respostas tardias/duplicadas.
