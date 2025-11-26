---
id: ADR-HUGINN-09
title: Isolamento de Conectores ISO8583 em Pods Dedicados (Bulkhead Pattern)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Os Conectores que mantêm túneis ISO8583 com adquirentes são particularmente:

- Sensíveis a problemas na rede externa.
- Propensos a travamentos por bugs em bibliotecas específicas de cada adquirente.
- Heterogêneos (cada adquirente pode ter implementações muito diferentes). fileciteturn6file0

Se esses conectores rodassem no mesmo processo do Huginn, qualquer falha dura ou _deadlock_ de um conector poderia afetar o orquestrador inteiro.

## Decisão

Aplicar explicitamente o padrão **Bulkhead**, definindo que:

- Cada Conector ISO8583 roda em **Pod separado**, como um serviço independente.
- O Huginn se comunica com Conectores via gRPC, e não compartilha processo ou memória com eles.
- Uma falha em um conector (ex.: Cielo) não derruba o processamento de outros (ex.: Rede, Stone).

## Consequências

### Positivas

- Isolamento de falhas entre integrações com adquirentes.
- Deploy e ciclo de vida independentes para Conectores (podem evoluir sem afetar o Huginn diretamente).
- Facilita testes e observabilidade específica por adquirente.

### Negativas

- Aumenta o número de serviços/pods na topologia e complexidade de observabilidade.
- Exige contratos binários estáveis (gRPC) entre Huginn e Conectores.

## Alternativas Consideradas

- **Conectores embutidos no processo do Huginn:** mais simples de orquestrar inicialmente, porém com risco alto de _blast radius_ de falhas.
- **Conectores como bibliotecas internas chamadas in-process:** ainda piores em termos de isolamento, dificultando mitigação de incidentes.

## Referências

- Padrão **Bulkhead** em arquiteturas resilientes (Michael Nygard, _Release It!_).
- Práticas de integração com terceiros via serviços dedicados e contratos bem definidos.
