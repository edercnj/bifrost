---
id: ADR-BROKKR-01
title: Escopo Local por Infrastructure Stamp e Subordinação ao Sindri Global
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

O Bifrost precisa de um mecanismo de escala e auto-recuperação da infraestrutura que não dependa de um _“mestre global”_ centralizado, evitando um ponto único de falha e um gargalo operacional. Ao mesmo tempo, existe o conceito de **Infrastructure Stamp**, que é a unidade física de isolamento (1 cluster K8s + 1 cluster de dados) gerenciada globalmente pelo **Sindri**. fileciteturn4file0L1-L20

Era necessário decidir onde o Brokkr atuaria: se em escopo global, se por região ou se por Stamp.

## Decisão

Definir o escopo do **Brokkr** como:

- **Escopo Local:** exatamente **um Brokkr por Infrastructure Stamp**.
- **Hierarquia:** o Brokkr é explicitamente **subordinado ao Sindri**, que opera no plano global.
- O Brokkr não enxerga células de outros Stamps e não toma decisões fora de seu limite físico. fileciteturn4file0L1-L20

## Consequências

### Positivas

- Redução do _blast radius_ operacional: um bug ou misconfiguração no Brokkr só afeta o Stamp local.
- Diminuição da complexidade do controle global: o Sindri enxerga métricas agregadas por Stamp, enquanto o Brokkr cuida dos detalhes locais.
- Permite que Stamps evoluam em versões diferentes de forma controlada (blue/green de clusters).

### Negativas

- Aumenta o número de instâncias do Brokkr a serem operadas (uma por Stamp).
- Exige uma coordenação clara entre Sindri e Brokkr para sinalização de saturação regional e criação de novos Stamps.

## Alternativas Consideradas

- **Brokkr Global Único:** Descartado por criar um _bottleneck_ central e um SPOF na orquestração de células.
- **Um Brokkr por Região (vários Stamps):** Reduziria a quantidade de instâncias, mas complicaria o isolamento entre Stamps e exigiria lógica mais complexa de segmentação interna.

## Referências

- Kubernetes Multi-Cluster Patterns (CNCF) — noções de _cluster-scoped_ vs _global control planes_.
- Princípios de _cell-based architecture_ e isolamento por zona física.
