---
id: ADR-BIFROST-07
title: Estratégia "Everything on Kubernetes" com StatefulSets para Workloads Statefull
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

A plataforma precisa ser multi‑cloud (AWS, Azure, GCP e eventualmente Bare Metal) e manter uma operação homogênea em diferentes provedores. Scripts específicos de VM por cloud gerariam alto acoplamento e complexidade operacional.

Além disso, a arquitetura requer workloads stateful (YugabyteDB, buffers de SiP, filas) que precisam de:

- Identidade de rede estável.
- Reassociação de volumes persistentes após _restart_. fileciteturn3file0L181-L205

## Decisão

Adotar **Kubernetes como plano de computação universal** ("OS do Data Center") e a estratégia:

- **Everything on Kubernetes** para componentes de aplicação e dados (inclusive bancos).
- Utilizar **StatefulSets** para:
  - Banco de dados YugabyteDB.
  - Pods de Huginn/Sidecar (preservando PVC de SiP e identidade `huginn-0`). fileciteturn3file0L181-L205
- Usar Deployments apenas para cargas realmente stateless (ex.: conectores puros, workers sem estado).

## Consequências

### Positivas

- Portabilidade entre clouds: mesmo modelo de manifestos (YAML/CRDs) em todas as infraestruturas.
- Operação unificada com Brokkr gerenciando aplicação e banco via mesma API (K8s).
- Simplifica automação com operadores e GitOps.

### Negativas

- Databases em Kubernetes exigem cuidado especial com storage (IOPS, Local PV, etc.).
- Aumenta a dependência estratégica no ecossistema Kubernetes.

## Alternativas Consideradas

- **Banco fora do K8s (VMs dedicadas):** possível, mas quebra a simetria operacional e aumenta o esforço de automação.
- **PaaS de banco proprietário (RDS, Cloud SQL, etc.):** reduz portabilidade e pode limitar o controle sobre topologia distribuída.

## Referências

- Kubernetes StatefulSets — documentação oficial.
- Cases de bancos em Kubernetes (YugabyteDB Operator, etc.).
