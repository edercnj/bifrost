---
id: ADR-YGGDRASIL-06
title: Smart Routing com Consciência de Tablet Leaders no YugabyteDB
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team" ]
---

## Contexto

Em bancos distribuídos como o YugabyteDB, os dados são fragmentados em tablets, cada um com um líder responsável pelas escritas. Roteamento ingênuo (qualquer nó para qualquer chave) causa:

- Saltos internos (hops) entre nós para redirecionar requisições ao líder correto.
- Aumento de latência e consumo de rede interna do cluster.

O documento do Yggdrasil define que o Sidecar mantém um mapa de **Tablet Leaders** e envia a query diretamente ao nó que detém a chave. fileciteturn11file0

## Decisão

Implementar no Sidecar um **Client Tablet-Aware**, que:

- Mantém cache de mapeamento de tablets → nós líderes.
- Ao executar operações como `INSERT`, `UPDATE` ou `SELECT` por chave, envia o pacote TCP diretamente para o nó líder daquele tablet.
- Atualiza o mapa de tablets em caso de mudanças de liderança (falhas, rebalancing).

## Consequências

### Positivas

- Reduz hops internos dentro do cluster Yugabyte, diminuindo latência média de operações.
- Aproveita melhor a arquitetura nativa do YugabyteDB, otimizando throughput.
- Torna o plano de dados mais previsível em termos de performance.

### Negativas

- Exige implementação e manutenção de um cliente mais complexo dentro do Sidecar.
- Requer atenção à consistência do mapa de tablets em cenários de failover.

## Alternativas Consideradas

- **Uso de driver genérico sem tablet awareness**: mais simples, mas com pior latência e eficiência.
- **Roteamento sempre via um nó “coordenador”**: centraliza e potencialmente estrangula o throughput.

## Referências

- Documentação técnica do YugabyteDB sobre tablet leaders e roteamento de clientes.
- Padrões de clientes shard-aware/tablet-aware em bancos distribuídos.
