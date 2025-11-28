---
id: ADR-SINDRI-01
title: Sindri como Global Infrastructure Provisioner e Orquestrador de Stamps
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

A plataforma Bifrost precisa crescer infraestrutura física (clusters Kubernetes, redes e bancos) à medida que a capacidade regional é consumida, sem depender de um único cluster gigante por região.

Manter apenas um cluster K8s regional traz riscos claros:

- _Blast radius_ enorme em caso de falha desse cluster.
- Janelas de manutenção perigosas (upgrade de versão in-place).
- Limites práticos de nós, pods e objetos por cluster.

O documento do Sindri define-o como o **Global Infrastructure Provisioner / Multi-Cluster Orchestrator**, responsável pela criação e ciclo de vida dos **Infrastructure Stamps** e pela visão de capacidade regional agregada.

## Decisão

Definir o **Sindri** como:

- Componente de **Control Plane Global** focado na **infraestrutura física** (cloud resources).
- Responsável por:
  - Calcular **Regional Capacity** (soma de capacidade dos Stamps).
  - Decidir quando forjar um novo Stamp ou rotacionar Stamps antigos.
  - Orquestrar criação/remoção de clusters K8s, redes e bancos.
- Trabalhar em conjunto com o **Brokkr**:
  - Sindri: “cria o mundo” (Stamps).
  - Brokkr: gerencia o interior de cada mundo (UBCs/Células).

## Consequências

### Positivas

- Separa claramente responsabilidades entre **infraestrutura física** (Sindri) e **infraestrutura lógica** (Brokkr).
- Permite estratégias de escala horizontal via múltiplos clusters menores, em vez de um cluster monolítico gigante.
- Viabiliza _blast radius_ controlado: falhas atingem apenas um Stamp, não a região inteira.

### Negativas

- Introduz um componente adicional de alta criticidade (Sindri) no Control Plane global.
- Aumenta a complexidade operacional (mais clusters para gerenciar, monitorar e auditar).

## Alternativas Consideradas

- **Um único cluster K8s por região**: mais simples de operar no início, mas com riscos altos em escala.
- **Escala manual de clusters por scripts isolados**: sem visão global coordenada de capacidade e sem garantias de políticas.

## Referências

- Práticas de _multi-cluster_ em Kubernetes (CAPI, Cluster Federation).
- Conceitos de _blast radius_ em SRE e arquitetura resiliente.
