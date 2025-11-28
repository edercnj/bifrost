---
id: ADR-SINDRI-09
title: Uso de CRDs InfrastructurePolicy e StampStatus como Contrato Declarativo com o Sindri
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Administradores de plataforma precisam:

- Declarar políticas por região (mínimo/máximo de Stamps, estratégia de manutenção, janela de manutenção, template de Stamp).
- Observar o estado atual da frota (quantos Stamps, capacidade total, saúde).

Fazer isso via flags estáticas ou arquivos soltos torna difícil versionar, auditar e integrar com o ecossistema Kubernetes.

O Sindri define CRDs como `InfrastructurePolicy` e um `status` padronizado para representar o estado da frota.

## Decisão

Utilizar **CRDs (Custom Resource Definitions)** como contrato declarativo entre operadores humanos, automações e o Sindri:

- **InfrastructurePolicy:**
  - Especifica, por região:
    - `region` (ex.: `aws-sa-east-1`).
    - `stampTemplate` padrão (ex.: `stamp-size-m`).
    - Regras de escala (`minStamps`, `maxStamps`, `scaleUpThreshold`).
    - Estratégia de manutenção (`window`, `strategy`, ex.: `BlueGreen`).

- **StampStatus (read-only):**
  - Exposto em `status` pelo Sindri:
    - `totalStamps`, `totalCapacity`, `usedCapacity`.
    - Saúde e versão de cada Stamp.

O Sindri atua como reconciler desses CRDs, aproximando-se de outros operadores nativos K8s.

## Consequências

### Positivas

- Integra a gestão de infraestrutura no modelo declarativo e GitOps-friendly.
- Facilita revisão e auditoria de políticas via versionamento de manifestos.
- Oferece uma visão consistente e central de capacidade e saúde da frota.

### Negativas

- Exige maturidade do time em operar CRDs e fluxos GitOps.
- Requer bom design de schema para evitar acoplamento excessivo a detalhes de implementação internos do Sindri.

## Alternativas Consideradas

- **Configurações em arquivos proprietários ou bancos internos**: menos integrados ao ecossistema K8s.
- **Painel/UI exclusiva com estado não-declarativo**: dificulta automação e integração com processos de revisão de mudança.

## Referências

- Padrão de Operators em Kubernetes (CRDs + Controllers).
- Boas práticas de GitOps para infraestrutura e políticas.
