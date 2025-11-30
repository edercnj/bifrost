---
id: ADR-BIFROST-04
title: Escolha do YugabyteDB como Banco Distribuído Único
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

A plataforma precisa de:

- Banco distribuído com **Geo‑Partitioning** nativo.
- Compatibilidade com o ecossistema PostgreSQL.
- Licenciamento aberto para evitar restrições comerciais em features críticas de distribuição.
- Suporte eficiente a workloads de escrita sequencial (Event Journal) e a replicação entre regiões/stamps. fileciteturn3file0L123-L146

Antes desta decisão, havia a possibilidade de manter uma combinação de CockroachDB + Postgres shardeado.

## Decisão

Padronizar o armazenamento distribuído do Bifrost em **YugabyteDB** (licença Apache 2.0), substituindo:

- CockroachDB
- Topologias de Postgres shardeado caseiras

A topologia de dados será:

- **Cluster Global Esticado** para metadados de topologia e controle (CP).
- Clusters regionais/stamps para dados transacionais, explorando particionamento e xCluster Replication quando necessário. fileciteturn3file0L123-L146

## Consequências

### Positivas

- Plataforma 100% open‑source, sem lock‑in de features de geo‑partitioning.
- Modelo operacional unificado (um único motor distribuído, em vez de múltiplos bancos).
- Recursos nativos para:
  - Raft‑based replication
  - xCluster Replication entre clusters
  - Compatibilidade com drivers Postgres.

### Negativas

- A curva de aprendizado de um banco distribuído avançado é maior que a de um Postgres standalone.
- Operação de um cluster esticado globalmente exige tunning fino de timeouts e heartbeats. fileciteturn3file0L146-L155

## Alternativas Consideradas

- **CockroachDB + Postgres Shards:** descartado para evitar mistura de tecnologias e diferenças de licenciamento.
- **Postgres puro com sharding manual:** descartado por não oferecer nativamente geo‑partitioning, nem replicação distribuída robusta, nem alta resiliência em ambientes multi‑region.

## Referências

- Documentação oficial do YugabyteDB — Geo‑partitioning, xCluster Replication, Architecture.
- Pesquisas acadêmicas sobre bancos distribuídos compatíveis com PostgreSQL.
