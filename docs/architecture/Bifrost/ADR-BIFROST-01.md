---
id: ADR-BIFROST-01
title: Arquitetura Locality-Aware com Geo-Partitioning por Home Region
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O Bifrost é uma plataforma global de pagamentos (_Payments-as-Infrastructure_) que precisa autorizar transações com latência sub-200ms, mesmo em cenários multi‑região e multi‑nuvem. A velocidade da luz e o RTT intercontinental (~180ms LatAm ↔ EU) impõem um limite físico que torna inviável encaminhar autorizações em tempo real para data centers distantes. fileciteturn3file0L41-L53

Além da latência, há exigências regulatórias de residência de dados (LGPD/GDPR) que demandam que dados de determinados países permaneçam fisicamente em regiões específicas.

## Decisão

Adotar uma arquitetura **Locality-Aware** baseada em **Geo-Partitioning**:

- Cada tenant/merchant possui uma **Home Region** onde seus dados transacionais residem.
- O tráfego de entrada é roteado para a Home Region do tenant, aproximando o processamento dos dados.
- A stack de dados usa capacidades de geo-partitioning de um banco distribuído (YugabyteDB) para garantir que linhas de dados fiquem fisicamente na região correta. fileciteturn3file0L87-L104

## Consequências

### Positivas

- Redução de latência de autorização (sub‑200ms) para a maioria dos casos, respeitando limites físicos de RTT.
- Alinhamento nativo com requisitos de residência de dados (LGPD/GDPR).
- Menor probabilidade de _tail latency_ extrema causada por cross‑region hops.

### Negativas

- Aumenta a complexidade de governança de dados (definir e manter Home Region por tenant).
- Migrações de região (geo‑rebalancing) exigem processos específicos de movimentação de dados e atualização de topologia. fileciteturn3file0L288-L300

## Alternativas Consideradas

- **Cluster Global Único sem Geo‑Partitioning:** descartado por gerar latências inaceitáveis para autorizações em tempo real e por dificultar conformidade de residência de dados.
- **Replicação síncrona global para todas as operações:** descartada por custo de consenso global (piora significante de latência e throughput).

## Referências

- CAP Theorem e limites físicos de latência em sistemas distribuídos (E. Brewer, M. Stonebraker).
- Documentação de Geo‑Partitioning / Geo‑Distribution do YugabyteDB.
- Regulamentações de residência de dados: GDPR, LGPD.
