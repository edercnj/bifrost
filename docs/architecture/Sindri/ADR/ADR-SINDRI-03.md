---
id: ADR-SINDRI-03
title: Stack do Sindri com Crossplane/Terraform, Cluster API e Prometheus Federation
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

O Sindri precisa:

- Orquestrar recursos de nuvem (VPC, EKS/AKS/GKE, bancos) de forma declarativa.
- Criar e atualizar clusters Kubernetes padronizados.
- Obter métricas de capacidade e uso de todos os Stamps de forma agregada.

Ferramentas tradicionais (scripts imperativos, CLIs manuais) não são adequadas para um loop de controle global e contínuo.

## Decisão

Adotar a seguinte stack tecnológica para o Sindri:

- **Crossplane ou Terraform Controller** para _Cloud Resource Management_ via manifestos Kubernetes.
- **Cluster API (CAPI)** para o ciclo de vida de clusters Kubernetes (create, upgrade, delete) de forma declarativa.
- **Thanos / Prometheus Federation** para agregação global de métricas de Brokkrs e Stamps.
- **Go 1.21** como runtime da lógica de decisão de auto-scaling e rotação de Stamps.

## Consequências

### Positivas

- Usa padrões consolidados na comunidade K8s (CAPI, Crossplane) para gerenciar infra multi-cloud.
- Permite que o Sindri opere como um _controller_ K8s, reconciliando estado desejado e estado atual.
- Prometheus + Thanos fornecem base sólida para decisões baseadas em métricas.

### Negativas

- Aumenta a curva de aprendizado do time (Crossplane, CAPI, Thanos).
- Introduz mais componentes no Control Plane global que precisam ser mantidos e monitorados.

## Alternativas Consideradas

- **Scripts Terraform/CloudFormation manuais disparados via pipeline**: menos reativo, sem loop de controle contínuo.
- **APIs proprietárias do provedor sem abstração declarativa**: amarra a solução a uma única nuvem e dificulta portabilidade.

## Referências

- Documentação oficial do Crossplane e Cluster API.
- Padrões de Prometheus Federation e agregação global (Thanos/Cortex).
