---
id: ADR-YGGDRASIL-02
title: Adoção de YugabyteDB como Banco Distribuído e Topology Store Global
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team" ]
---

## Contexto

O plano de dados da Bifrost precisa:

- Suportar particionamento (sharding) transparente por tenant/merchant.
- Operar de forma distribuída entre múltiplos *Infrastructure Stamps*.
- Expor uma superfície compatível com PostgreSQL, reduzindo atrito para times de desenvolvimento.

O documento do Yggdrasil define o uso de **YugabyteDB** como banco distribuído para dados de negócios e como **Topology Store Global Stretched** para metadados de topologia. fileciteturn11file0

## Decisão

Adotar o **YugabyteDB** como:

- **Banco Distribuído de Dados (Distributed DB):**
  - Armazenamento físico de *Journal*, chaves de idempotência e demais dados de negócio.
  - Compatível com PostgreSQL, permitindo uso de tooling SQL padrão.

- **Topology Store Global Stretched:**
  - Cluster global com replicação síncrona (RF>1) entre regiões, para armazenar metadados de topologia:
    - Localização de tenants/merchants por shard/Stamp.
    - Informações globais para o Sindri/Heimdall.
  - Esse cluster global é a *Source of Truth* das decisões de roteamento e alocação de tenants.

## Consequências

### Positivas

- Banco único para dados de negócio e metadados de topologia, reduzindo diversidade tecnológica.
- Modelo distribuído nativo, com suporte a *tablet leaders* e xCluster.
- Compatibilidade com ferramentas e drivers PostgreSQL.

### Negativas

- Aumenta dependência estratégica em um único vendor/tecnologia de banco distribuído.
- Exige equipe com conhecimento avançado de bancos distribuídos (particionamento, replicação, consenso).

## Alternativas Consideradas

- **PostgreSQL tradicional com sharding manual**: maior esforço operacional e menos transparência de particionamento.
- **CockroachDB ou outros bancos distribuídos**: opções avaliadas, mas a arquitetura atual se baseia nas capacidades específicas do Yugabyte (xCluster, compatibilidade forte com PostgreSQL).

## Referências

- Documentação oficial do YugabyteDB (arquitetura distribuída, tablet leaders, xCluster).
- Materiais comparativos de bancos distribuídos compatíveis com PostgreSQL.
