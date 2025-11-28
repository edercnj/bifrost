---
id: ADR-SINDRI-05
title: Pipeline de Provisionamento de Stamp em Fases (Infra, Dados, Bootstrap)
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Criar um Stamp envolve várias etapas com tempos muito diferentes:

- Criação de VPC e Cluster K8s (minutos).
- Provisionamento de cluster de banco distribuído com discos e pods (minutos adicionais).
- Instalação de componentes de plataforma (Brokkr, Ingress, observabilidade).

Se esse fluxo não for explicitamente modelado, fica difícil monitorar progresso, depurar falhas e expor estado para outros componentes.

## Decisão

Definir um **pipeline de criação de Stamp** em 3 fases principais:

1. **Infra Física (Lenta ~15min):**
   - Criar rede (VPC, subnets, NAT).
   - Criar cluster K8s gerenciado (EKS/AKS/GKE).
2. **Dados:**
   - Instalar operador do Yugabyte no novo cluster.
   - Aplicar CRDs de cluster de banco (YBCluster).
3. **Bootstrap (Entrega ao Brokkr):**
   - Instalar Brokkr, Ingress, Prometheus e demais componentes base via Helm/manifestos.
   - Aguardar _heartbeat_ do Brokkr indicando que o Stamp está apto a receber UBCs.

Cada fase é observável e tem _status_ próprio, permitindo re-tentativas e diagnósticos granulares.

## Consequências

### Positivas

- Facilita monitoramento e alertas (falha em “Fase 2: Dados”, por exemplo).
- Permite _retry_ seletivo de fases, em vez de reprovisionar tudo do zero sempre.
- Dá visibilidade clara ao Brokkr e demais sistemas sobre quando o Stamp está realmente pronto.

### Negativas

- Aumenta a complexidade do controlador (mais estados intermediários).
- Necessidade de tratar _rollback_ em fases parcialmente concluídas.

## Alternativas Consideradas

- **Provisionamento “monolítico” em um único passo**: mais simples, porém menos observável e mais difícil de depurar.
- **Separar infra e dados em ferramentas/owners totalmente distintos**: aumenta risco de desalinhamento e _drift_ entre partes do Stamp.

## Referências

- Padrões de _multi-step workflows_ em orquestradores (Argo, Temporal).
- Imutable Infrastructure com pipelines de criação em estágios.
