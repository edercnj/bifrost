---
id: ADR-VANIR-22
title: Replicação de Master Data Orientada a Eventos (Event-Driven Replication)
status: Accepted
date: 2025-11-28
deciders: ["Bifrost Architecture Team", "Vanir Team"]
---

## Contexto

O Vanir detém o Master Data, mas os Stamps (onde as transações ocorrem) precisam desses dados com baixa latência para processar pagamentos.

Opções tradicionais de acesso:

1. **Consulta Síncrona:** O Stamp chama o Vanir a cada transação. (Latência alta, SPOF, acoplamento forte).
2. **Replicação de Banco de Dados:** Replicar o YugabyteDB globalmente para cada Stamp. (Complexidade operacional, custo de storage, risco de corrupção propagada).

O Bifrost precisa de um mecanismo que entregue dados aos Stamps de forma desacoplada, resiliente e eventual.

## Decisão

Adotar **Event-Driven Replication** para propagar Master Data do Vanir para os Stamps.

- **Event Bus:** O Vanir publica eventos de domínio (`MerchantCreated`, `MerchantSuspended`) no RabbitMQ.
- **Materialização Local:** Cada Stamp possui um "Catalog Service" que consome esses eventos e atualiza um banco de dados local (Read Model).
- **Consistência Eventual:** Aceita-se um lag de segundos entre a escrita no Vanir e a disponibilidade no Stamp.

## Consequências

### Positivas

- **Desacoplamento Temporal:** Se o Vanir cair, os Stamps continuam operando com os dados que já possuem (Cache/DB Local).
- **Baixa Latência no Edge:** O Huginn consulta o DB local do Stamp, garantindo performance de sub-milissegundo.
- **Escalabilidade:** Adicionar novos Stamps é simples (basta conectar no tópico de eventos).

### Negativas

- **Complexidade de Sincronização:** Lidar com eventos fora de ordem, duplicados ou perdidos (exige Idempotência e Epochs).
- **Lag de Replicação:** Mudanças não são instantâneas. O sistema deve tolerar inconsistência temporária.

## Alternativas Consideradas

- **Database-Level Replication (CDC):** Acoplaria o esquema do banco do Vanir com o dos Stamps.
- **API Polling:** Ineficiente e gera picos de carga desnecessários.

## Referências

- Padrão Data Replication on Write.
- Event-Carried State Transfer.
