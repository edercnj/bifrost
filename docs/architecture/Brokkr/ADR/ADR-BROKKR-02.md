---
id: ADR-BROKKR-02
title: Implementação do Brokkr como Kubernetes Operator (Reconciliation Loop + CRDs)
status: Accepted
date: 2025-11-25
deciders: ["Platform Engineering Team"]
---

## Contexto

A plataforma roda sobre Kubernetes e precisa de um componente que:

- Observe o estado do cluster (namespaces, deployments, services, secrets).
- Compare esse estado com uma intenção declarativa (manifestos).
- Reaja automaticamente a divergências (self-healing e mitose de Cells).

Essa é exatamente a responsabilidade do padrão **Kubernetes Operator**, baseado em _Reconciliation Loop_ e **CRDs** (Custom Resource Definitions). fileciteturn4file0L20-L35

## Decisão

Implementar o **Brokkr** como um **Kubernetes Operator**, usando:

- **Reconciliation Loop:** ciclo infinito em que o Brokkr compara o _desired state_ (CRDs e manifestos) com o _current state_ do cluster.
- **CRDs dedicados:** como `CellAutoscaler` e `Cell` (previamente `UnifiedBusinessCell`), que modelam política de escala e estado desejado de cada Cell.
- **Kubernetes Operator SDK** e `client-go` como base técnica. fileciteturn4file0L20-L35

## Consequências

### Positivas

- Alinhamento com o modelo nativo do Kubernetes, facilitando operação, observabilidade e integração com GitOps.
- Reuso do ecossistema de ferramentas já existente (kubectl, CRDs, RBAC, admission controllers).
- Comportamento declarativo e reproduzível, permitindo _self-healing_ baseado em estado desejado.

### Negativas

- Exige especialização da equipe em desenvolvimento de Operators (ciclo de reconciliação, idempotência, backoff, etc.).
- Introduz dependência em CRDs, o que aumenta o cuidado necessário em migrações de versão do cluster.

## Alternativas Consideradas

- **Scripts externos (Terraform/Ansible) orquestrando Cells:** menos acoplados ao K8s, porém sem _feedback loop_ contínuo de estado.
- **Controlador central fora do Kubernetes:** aumentaria a latência de observação do estado e a complexidade de autenticação contra a API de múltiplos clusters.

## Referências

- Kubernetes Operator Pattern — CoreOS / Red Hat docs.
- Kubebuilder / Operator SDK — documentação oficial.
