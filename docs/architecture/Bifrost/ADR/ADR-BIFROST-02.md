---
id: ADR-BIFROST-02
title: Arquitetura Celular com Survival Units (UBCs)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

A plataforma precisa oferecer alta disponibilidade mesmo em cenários de falha de rede, de banco de dados ou de região. Um incidente em um data center não pode derrubar toda a operação global, e o impacto desejado é o menor _blast radius_ possível. fileciteturn3file0L55-L73

Ao mesmo tempo, é necessário acomodar crescimento orgânico e picos de carga de maneira controlada, sem criar um único cluster gigantesco difícil de operar.

## Decisão

Adotar uma **Arquitetura Celular** baseada em **Unidades Básicas de Capacidade (UBCs)**, que também funcionam como **Survival Units**:

- Cada UBC é uma **célula isolada** (Namespace + Huginn + Sidecars + Conectores + banco dedicado).
- Cada célula é capaz de operar de forma autônoma, inclusive em modo _Stand‑in Processing (SiP)_ quando desconectada do banco global ou da internet. fileciteturn3file0L55-L73
- A escala é feita por **mitose**:
  - **Micro‑escala:** Brokkr cria novas UBCs quando células existentes saturam. fileciteturn3file0L75-L91
  - **Macro‑escala:** Sindri cria novos _Infrastructure Stamps_ (novos clusters físicos). fileciteturn3file0L75-L91

## Consequências

### Positivas

- Falhas são confinadas à célula afetada; o impacto global é reduzido (baixo _blast radius_).
- Permite crescimento incremental e orgânico, adicionando células conforme necessidade.
- Facilita testes de caos e _game days_ por célula, sem arriscar a região inteira.

### Negativas

- Aumenta o número de unidades lógicas a observar (mais namespaces, mais instâncias de serviços).
- Requer automação robusta (Brokkr/Sindri) para não tornar a operação manual inviável.

## Alternativas Consideradas

- **Cluster monolítico por região (multi‑tenant puro):** descartado por aumentar o _blast radius_ e dificultar isolamento de incidentes.
- **Sharding puro por schema em um único cluster de banco:** insuficiente para isolar compute, cache e conectores de rede; não entrega o conceito de Survival Unit completo.

## Referências

- _Building Evolutionary Architectures_ (Neal Ford, Rebecca Parsons, Patrick Kua) — padrões de células e isolamento de falhas.
- Padrões de Arquitetura Celular inspirados em _Cell‑based Architecture_ (Paddy Power Betfair, Zalando).
