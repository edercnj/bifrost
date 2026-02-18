---
name: feature-lifecycle
description: "Skill: Feature Lifecycle — Orquestra o ciclo completo de implementação de uma story, desde planejamento até PR."
---

# Skill: Feature Lifecycle

## Fases

1. **Planning (Architect):** Leitura de requisitos, ADRs e criação do plano (`docs/plans/STORY-NNN-plan.md`).
   1b. **Test Scenario Planning:** Plano de testes detalhado pós-arquitetura.
2. **Review Plan (Tech Lead/Peer):** Validação do plano antes de codar.
3. **Implementation (Developer):** TDD, Commit atômico, implementação hexagonal.
   3b. **Review Code (Multi-Agent):** Spawn de 6 reviewers (DB, DevOps, Perf, QA, Security, Observability) com scorecard item-a-item.
   3c. **Consolidated Scorecard:** Tabela-resumo de todos os agents com score/max/status em `docs/reviews/STORY-NNN-consolidated.md`.
4. **Review Code (Tech Lead):** Checklist de 40 pontos com scorecard detalhado. Decisão GO/NO-GO.
5. **Refinement:** Correção de apontamentos por prioridade (Critical → High → Medium).
6. **Merge:** Squash & Merge.

> **Detalhes:** Ver `references/phases.md` para templates de scorecard, critérios de aprovação e formato de saída de cada agent.

## Comandos Úteis

- `task scaffold STORY-NNN`: Cria estrutura inicial.
- `mvn test`: Roda testes unitários.
- `mvn verify`: Roda testes de integração.
