---
id: ADR-BIFROST-08
title: Multi-Cloud com Infrastructure Stamps e Auto-Scaling em Dois Níveis
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

O Bifrost precisa escalar globalmente, evitar _vendor lock‑in_ e reduzir o risco de falhas catastróficas em uma única região ou cluster gigantesco.

Ao mesmo tempo, é necessário um modelo que:

- Seja previsível em termos de capacidade.
- Limite o _blast radius_ de falhas de infraestrutura.
- Permita blue/green de clusters inteiros (rotações de versão). fileciteturn3file0L205-L250

## Decisão

Adotar uma topologia **multi‑cloud** baseada em **Infrastructure Stamps**:

- Cada região física possui **N Stamps**, cada Stamp contendo:
  - 1 Cluster Kubernetes.
  - 1 Cluster YugabyteDB dedicado.
- O **Sindri** gerencia o auto‑scaling de infraestrutura em nível de Stamp.
- O **Brokkr** gerencia o auto‑scaling lógico em nível de Cell dentro de cada Stamp.
  fileciteturn3file0L55-L73

## Consequências

### Positivas

- _Blast radius_ limitado: falha em um Stamp não derruba a região inteira.
- Multi‑cloud real: Stamps podem existir em AWS, Azure, GCP, etc.
- Modelo claro de capacidade: slots de Cell por Stamp, Stamps por região.

### Negativas

- Aumenta o número de clusters a serem gerenciados globalmente.
- Requer coordenação robusta de descoberta e topologia (Heimdall/Yggdrasil). fileciteturn3file0L205-L250

## Alternativas Consideradas

- **Um único cluster por região:** mais simples, porém com _blast radius_ muito maior.
- **Vários clusters sem entidade global de orquestração:** dificultaria automação de capacity planning e rotação de Stamps.

## Referências

- Padrões de _Cell/Stamp‑based Architecture_ em plataformas de grande porte.
- Práticas de multi‑cluster e multi‑region no CNCF (K8s SIGs, etc.).
