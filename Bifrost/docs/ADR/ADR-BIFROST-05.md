---
id: ADR-BIFROST-05
title: Modelo de Consistência Híbrido (CP para Eventos, AP para Master Data)
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

No domínio de pagamentos, diferentes categorias de dados têm requisitos distintos:

- **Eventos transacionais (Journal)** exigem forte consistência local para evitar _double spending_ e garantir idempotência.
- **Leituras de Topologia** toleram consistência eventual (Staleness de segundos).

Aplicar o mesmo nível de consistência a tudo levaria ou a latências excessivas (CP global) ou a possíveis inconsistências perigosas (AP em transações financeiras).

## Decisão

Adotamos um modelo **Híbrido (Split Consistency Model)**:

1. **CP (Strong Consistency) Local:**
   - **Escopo:** Dentro do Stamp.
   - **Dados:** **Transações e Agenda de Recebíveis**.
   - Consistência Forte (CP) **dentro da Home Region**.
   - Não há dependência de consenso global para aprovar uma transação.

- **Master Data (Cadastros/Config):**
  - Consistência Eventual (AP), com replicação e cache agressivo na borda.
  - Alterações podem demorar alguns milissegundos/segundos para se propagar globalmente.

## Consequências

### Positivas

- Protege invariantes críticos de negócio (idempotência, duplicidade de transação).
- Minimiza latência em transações, mantendo consenso apenas no escopo regional relevante.
- Alivia o banco de dados de consenso desnecessário para atributos pouco críticos em tempo real.

### Negativas

- Exige classificação clara de dados por tipo (Eventos vs Master Data).
- Pode haver janelas de tempo onde Master Data não está totalmente sincronizado entre regiões.

## Alternativas Consideradas

- **CP global para tudo:** descartado por latência e custo de quorum inter‑regional.
- **AP para tudo:** descartado por risco inaceitável de inconsistência em transações financeiras.

## Referências

- Eric Brewer — CAP Theorem.
- Martin Kleppmann — discussões de consistência forte vs eventual em sistemas de pagamentos.
