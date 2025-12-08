---
id: ADR-BIFROST-12
title: Topologia de Dados Multi-Stamp: Hot Data Local, Master Data Replicado
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Com a introdução de múltiplos _Infrastructure Stamps_ por região, é necessário definir claramente:

- Quais dados permanecem locais ao Stamp (para reduzir latência e complexidade).
- Quais dados devem estar presentes em todos os Stamps (para permitir failover e roteamento). fileciteturn3file0L250-L288

## Decisão

Adotar uma classificação de dados por camadas (tiers):

- **Tier 0 — Master Data:**
  - Ex.: configurações de Merchant, Terminais, chaves.
  - Estratégia: replicação para todos os Stamps da região (geo‑distribution).
- **Tier 1 — Hot Data (Payment Journal, Idempotency Keys):**
  - Estratégia: mantidos apenas no Stamp de origem (Home Stamp), não replicados entre Stamps.
- **Tier 2 — Global Meta (Topologia, localização de tenants):**
  - Estratégia: armazenado em cluster global esticado + caches locais para leitura. fileciteturn3file0L250-L288

## Consequências

### Positivas

- Failover entre Stamps consegue operar com Master Data disponível localmente.
- Reduz custo e complexidade de replicar logs transacionais pesados (Hot Data) entre todos os Stamps.
- Mantém clara a noção de Home Stamp para transações históricas.

### Negativas

- Em casos de operação em Stamp de failover, o histórico detalhado de Hot Data pode não estar disponível localmente (dependendo de política de leitura remota).
- Exige disciplina de classificação de tabelas por tier.

## Alternativas Consideradas

- **Replicar tudo entre todos os Stamps:** descartado por custo e latência.
- **Manter tudo local sem replicação:** inviável para topologia e Master Data, pois quebra capacidades de failover e descoberta.

## Referências

- Documentação do YugabyteDB sobre xCluster Replication e stretched clusters.
- Padrões de _data tiering_ em plataformas distribuídas.
