---
id: ADR-BIFROST-05
title: Modelo de Consistência Híbrido (CP para Eventos, AP para Master Data)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

No domínio de pagamentos, diferentes categorias de dados têm requisitos distintos:

- **Eventos transacionais (Journal, saldo)** exigem forte consistência local para evitar _double spending_.
- **Master Data** (ex.: cadastros de merchants, terminais, configurações) toleram consistência eventual com caches agressivos.

Aplicar o mesmo nível de consistência a tudo levaria ou a latências excessivas (CP global) ou a possíveis inconsistências perigosas (AP em saldo). fileciteturn3file0L155-L170

## Decisão

Adotar um **modelo de consistência híbrido** inspirado no CAP Theorem:

- **Saldo/Transação (Eventos):**
  - Consistência Forte (CP) **dentro da Home Region**.
  - Não há dependência de consenso global para aprovar uma transação. fileciteturn3file0L155-L170
- **Master Data (Cadastros/Config):**
  - Consistência Eventual (AP), com replicação e cache agressivo na borda.
  - Alterações podem demorar alguns milissegundos/segundos para se propagar globalmente.

## Consequências

### Positivas

- Protege invariantes críticos de negócio (saldo, duplicidade de transação).
- Minimiza latência em transações, mantendo consenso apenas no escopo regional relevante.
- Alivia o banco de dados de consenso desnecessário para atributos pouco críticos em tempo real.

### Negativas

- Exige classificação clara de dados por tipo (Eventos vs Master Data).
- Pode haver janelas de tempo onde Master Data não está totalmente sincronizado entre regiões.

## Alternativas Consideradas

- **CP global para tudo:** descartado por latência e custo de quorum inter‑regional.
- **AP para tudo:** descartado por risco inaceitável de inconsistência em saldo e transações.

## Referências

- Eric Brewer — CAP Theorem.
- Martin Kleppmann — discussões de consistência forte vs eventual em sistemas de pagamentos.
