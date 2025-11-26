---
id: ADR-YGGDRASIL-09
title: Estratégia Multi-Stamp com Classificação de Dados e xCluster Replication
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Sindri Team" ]
---

## Contexto

Com múltiplos *Infrastructure Stamps* por região, é necessário definir:

- Quais dados precisam existir em todos os Stamps (para failover suave).
- Quais dados podem ser locais a um Stamp (para reduzir acoplamento e custo).
- Como replicar dados de forma eficiente (sincrono vs assíncrono).

O Yggdrasil define uma estratégia de classificação em **Tier 0/1/2** e uso de **xCluster Replication** para Master Data. fileciteturn11file0

## Decisão

Adotar a seguinte classificação de dados e modelo de replicação:

- **Tier 0 – Master Data (ex.: Merchant Config, Terminais, Chaves):**
  - Replicado para todos os Stamps da região.
  - Atualizado via **xCluster Replication** a partir de um Stamp/Cluster primário ou de um cluster global de admin.
  - Permite que qualquer Stamp conheça a configuração do Merchant em caso de failover.

- **Tier 1 – Hot Data (ex.: Payment Journal, Idempotency Keys recentes):**
  - Mantido localmente no **Home Stamp**.
  - Não é replicado entre Stamps: cada Stamp mantém seu próprio histórico local.
  - Em failover, o novo Stamp inicia um novo histórico (trade-off consciente).

- **Tier 2 – Global Meta (ex.: Mapa de Topologia):**
  - Mantido em um cluster Global Stretched (CP) como *Source of Truth*.
  - Cópias locais em cada Stamp/cluster via replicação assíncrona (AP) para leitura rápida pelos Sidecars.

## Consequências

### Positivas

- Master Data disponível em todos os Stamps, permitindo failover com conhecimento completo de configuração.
- Hot Data isolado por Stamp, reduzindo complexidade de replicação e custo.
- Topologia global consistente no Control Plane, com leitura local rápida no Data Plane.

### Negativas

- Em failover entre Stamps, o histórico transacional (Hot Data) não é automaticamente compartilhado.
- É necessário comunicar claramente ao negócio e ao produto as implicações dessa escolha (o novo Stamp não “vê” histórico anterior).

## Alternativas Consideradas

- **Replicar todo o Journal entre Stamps**: muito mais complexo e caro, com benefícios limitados para a maioria dos cenários.
- **Não replicar Master Data entre Stamps**: tornaria failover muito mais lento e sujeito a erros de reconfiguração manual.

## Referências

- Documentação do YugabyteDB xCluster Replication.
- Conceitos de *Tiered Storage* e classificação de dados em arquiteturas distribuídas.
