---
id: ADR-BIFROST-03
title: Adoção de Event Sourcing e CQRS com Projeções
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O domínio de pagamentos requer trilhas de auditoria completas, rastreabilidade de cada mudança e capacidade de reconstruir o estado histórico de forma confiável (chargebacks, disputas, compliance).

Atualizações destrutivas (UPDATE/DELETE) dificultam auditoria e impedem reconstrução precisa do estado passado. Além disso, a plataforma precisa equilibrar **latência de escrita** com **flexibilidade de leitura** (relatórios, dashboards, conciliações). fileciteturn3file0L93-L122

## Decisão

Adotar o combo **Event Sourcing + CQRS** com projeções assíncronas:

- **Write Side (Crítico):**
  - Escritas são modeladas como **APPEND** de eventos imutáveis em um _Journal_ transacional.
  - O Sidecar registra o evento no Journal e atualiza o cache local (L1) garantindo semântica **Read‑Your‑Own‑Writes**. fileciteturn3file0L93-L122
- **Read Side (Projeções):**
  - Processos _Projectors_ consomem o stream de eventos e constroem _views_ otimizadas de leitura (dashboards, relatórios, APIs de consulta) em consistência eventual.

## Consequências

### Positivas

- Auditoria forte: cada mudança é um evento imutável que pode ser reprocessado.
- Permite evolução de modelos de leitura sem impactar o modelo de gravação.
- Habilita reconstrução de estado em caso de bugs de projeção (replay do Journal).

### Negativas

- Maior complexidade conceitual (Event Sourcing não é trivial para todos os desenvolvedores).
- Necessidade de operar e monitorar projetores, atrasos de projeção e _lag_ de leitura.

## Alternativas Consideradas

- **CRUD tradicional com UPDATE/DELETE:** descartado por não oferecer trilha de auditoria forte nem replays confiáveis.
- **Somente CQRS sem Event Sourcing:** possível, mas limitaria a rastreabilidade histórica do domínio de pagamentos.

## Referências

- Greg Young — Event Sourcing & CQRS patterns.
- Martin Fowler — _Event Sourcing_, _CQRS_ (martinfowler.com).
- Martin Kleppmann — _Designing Data‑Intensive Applications_, capítulos de logs, streams e CQRS.
