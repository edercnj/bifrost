---
id: ADR-HEIMDALL-01
title: Heimdall como Serviço de Discovery para Muninn com Client-Side Load Balancing
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Na arquitetura do Bifrost, é necessário que o **Muninn SDK** saiba para qual Célula (UBC) enviar requisições de pagamento com baixa latência e alta disponibilidade. Uma opção seria usar Load Balancers L7 centralizados em cada região, que fariam o roteamento de forma opaca ao cliente.

Esse modelo, porém, introduz um **Single Point of Failure** e adiciona hops de rede desnecessários, o que é crítico em pagamentos de cartão presenciais, onde cada milissegundo importa. fileciteturn5file0L21-L37

## Decisão

Adotar o **Heimdall** como serviço de discovery e topologia, definindo que:

- O Heimdall é a **“Fonte da Verdade”** de qual é a Home Cell e quais são as Spare Cells de um Merchant.
- O roteamento efetivo das requisições é feito pelo **Muninn SDK**, implementando **Client-Side Load Balancing (CSLB)** com base no Cell Map fornecido pelo Heimdall.
- O Heimdall não participa do caminho de dados das transações; ele é apenas o oráculo de topologia. fileciteturn5file0L21-L37

## Consequências

### Positivas

- Elimina o Load Balancer central como ponto de falha crítico.
- Reduz latência ao evitar hops adicionais antes de chegar na UBC.
- Permite lógica de failover rica no SDK (home, spare immediate, disaster recovery).

### Negativas

- Aumenta a complexidade do SDK (Muninn) que agora precisa entender topologia e estados de fallback.
- Exige um serviço de discovery extremamente confiável (Heimdall), pois sem ele novos SDKs não conseguem iniciar.

## Alternativas Consideradas

- **Load Balancer L7 regional** com descoberta DNS simples: mais simples, porém com SPOF e menos controle fino de roteamento na borda.
- **Roteamento estático embarcado no SDK** (config no binário): inviável em um ambiente dinâmico com mitose de UBCs.

## Referências

- Padrões de Client-Side Load Balancing (Netflix Ribbon, gRPC LB).
- Conceitos de Service Discovery em arquiteturas distribuídas.
