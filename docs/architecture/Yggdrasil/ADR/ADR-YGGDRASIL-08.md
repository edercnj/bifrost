---
id: ADR-YGGDRASIL-08
title: Banco em Kubernetes com YugabyteDB Operator e Local Persistent Volumes (NVMe)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Sindri Team" ]
---

## Contexto

Rodar banco de dados em Kubernetes exige cuidado especial com:

- I/O e latência de disco.
- Identidade estável de pods e discos.
- Operações de auto-healing e upgrade.

O documento do Yggdrasil define que o YugabyteDB roda dentro do Kubernetes utilizando:

- **YugabyteDB Operator** com CRD `YBCluster`.
- **StatefulSets** para identidade estável.
- **Local Persistent Volumes (Local PV)** sobre SSDs NVMe físicos nos nós. fileciteturn11file0

## Decisão

Adotar o seguinte modelo de implantação física:

- Cada *Infrastructure Stamp* possui um cluster K8s com nós dedicados ao banco, com SSDs NVMe locais.
- O YugabyteDB é gerenciado via **YugabyteDB Operator**:
  - CRD `YBCluster` representa o estado desejado do cluster.
  - O Operator garante criação, healing e rolling updates.
- Os pods `yb-tserver` usam **Local PV** mapeados para SSDs físicos:
  - O pod fica "pinned" ao nó que contém o volume correspondente.
  - Garante IOPS similares a *bare metal*, evitando overhead de discos de rede (EBS/Managed Disk).

## Consequências

### Positivas

- Alto desempenho de I/O, adequado para carga transacional intensa.
- Gestão declarativa do ciclo de vida do banco, alinhado ao ecossistema K8s.
- Integração natural com o modelo de *Infrastructure Stamp* do Sindri.

### Negativas

- Menos flexibilidade para remapear pods de banco entre nós (por causa de Local PV).
- Requer planejamento cuidadoso de capacidade de disco por nó.
- Depende da maturidade do Operator e de sua operação em produção.

## Alternativas Consideradas

- **Rodar YugabyteDB em VMs fora do K8s**: reduziria acoplamento com o cluster, mas perderia a automação e unificação de stack.
- **Usar discos de rede gerenciados (EBS, Managed Disks)**: mais flexíveis, porém com maior latência e menor throughput.

## Referências

- Documentação do YugabyteDB Operator.
- Boas práticas de uso de Local Persistent Volumes para bancos de dados em Kubernetes.
