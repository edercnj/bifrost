---
id: ADR-HUGINN-07
title: Estratégia de Blind Reversal para Failover entre Células (UBCs)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Em caso de falha catastrófica de uma UBC (ex.: queda total da UBC-01), o Muninn SDK pode redirecionar requisições subsequentes para uma UBC de contingência (UBC-02).

Porém, a UBC-02 **não tem acesso imediato** ao histórico completo da UBC-01 (dados locais, journal, cache). Se o usuário tentar cancelar um pagamento recém feito na UBC-01, a UBC-02 não possui o contexto da transação original. fileciteturn6file0

## Decisão

Utilizar a estratégia de **Blind Reversal**, baseada na prova criptográfica do cliente, com as seguintes etapas:

1. **Trust:** A UBC-02 valida a assinatura criptográfica do token/recibo enviado pelo SDK (ex.: JWT com claims de transação).
2. **Act:** Se a prova é válida, o Conector envia o estorno para a adquirente **às cegas**, sem consultar dados locais da transação original.
3. **Converge:** O evento de estorno é gravado na UBC-02. Quando a UBC-01 voltar e suas projeções forem reconciliadas, o saldo final converge (Compra + Estorno = 0).

O fluxo é acionado automaticamente pela lógica de failover do Muninn quando identifica transação órfã.

## Consequências

### Positivas

- Permite que cancelamentos e reversais funcionem mesmo durante falhas severas de uma célula.
- Garante que o cliente não fique preso a uma célula específica para reverter uma operação.
- Mantém a integridade econômica (saldo final consistente após reconciliação).

### Negativas

- A UBC-02 não tem visão imediata de todos os detalhes da transação, o que limita mensagens detalhadas para o usuário.
- Depende fortemente da robustez da prova criptográfica enviada pelo cliente.

## Alternativas Consideradas

- **Exigir que cancelamentos ocorram sempre na mesma UBC:** reduziria flexibilidade e seria impraticável em situações de falha total.
- **Replicar todo Journal entre UBCs em tempo real:** custoso e desnecessário para a maioria dos fluxos, além de conflitar com a estratégia de dados do Yggdrasil.

## Referências

- Discussões de _idempotent reversal_ em sistemas de pagamentos.
- Padrões de _compensating transactions_ e reconciliação eventual.
