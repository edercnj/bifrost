---
id: ADR-SINDRI-02
title: Modelo Infrastructure Stamp como Unidade Atômica de Capacidade Regional
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

O aumento de capacidade pode ser feito de várias formas:

- Adicionando nós a um cluster existente.
- Criando bancos e redes avulsos sob demanda.
- Criando unidades padronizadas de infraestrutura.

Criar recursos avulsos introduz uma combinatória de variações difíceis de operar, auditar e custear. O Sindri define explicitamente o conceito de **Infrastructure Stamp** como unidade física padronizada contendo rede, compute, dados e base apps.

## Decisão

Adotar o **Infrastructure Stamp** como unidade atômica de capacidade:

- Cada Stamp inclui:
  - **Rede**: VPC dedicada, subnets públicas/privadas, NAT.
  - **Compute**: Cluster Kubernetes gerenciado (EKS/AKS/GKE) com node pools autoscaling.
  - **Dados**: Cluster YugabyteDB dedicado, alinhado ao Stamp.
  - **Base Apps**: Brokkr, Ingress, agente de identidade (SPIRE), observabilidade (Fluentd/Prometheus), Keycloak, etc.
- Para o Sindri, a menor ação de escala é **criar ou destruir um Stamp inteiro**, não partes isoladas.

## Consequências

### Positivas

- Padroniza a topologia de infraestrutura, facilitando automação, observabilidade e segurança.
- Simplifica o cálculo de capacidade regional (cada Stamp tem capacidade conhecida, ex.: 50 UBCs).
- Facilita _Stamp Rotation_ e _Blue/Green_ de clusters inteiros.

### Negativas

- Pode introduzir degraus de capacidade (pular de 2 para 3 Stamps em vez de apenas adicionar poucos nós).
- Exige um bom desenho de tamanhos (T-Shirt sizing) para não superprovisionar de forma crônica.

## Alternativas Consideradas

- **Escalar apenas nós de um cluster existente**: mais contínuo, porém com maiores limites e riscos de _blast radius_.
- **Criar recursos ad-hoc (bancos, redes) fora de um modelo de Stamp**: aumenta a entropia e dificulta governança e custo.

## Referências

- Padrões de “Cell / Stamp / Slice” em arquiteturas multi-tenant.
- Imutable Infrastructure e blue/green de ambientes inteiros.
