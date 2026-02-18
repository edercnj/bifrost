---
name: feature-lifecycle
description: "Skill: Feature Lifecycle — Orquestra o ciclo completo de implementação de uma story, desde planejamento até PR."
---

# Skill: Feature Lifecycle

## Fases

1.  **Planning (Architect):** Leitura de requisitos, ADRs e criação do plano (`docs/plans/STORY-NNN-plan.md`).
2.  **Review Plan (Tech Lead/Peer):** Validação do plano antes de codar.
3.  **Implementation (Developer):** TDD, Commit atômico, implementação hexagonal.
4.  **Review Code (Tech Lead):** Checklist de 40 pontos.
5.  **Refinement:** Correção de apontamentos.
6.  **Merge:** Squash & Merge.

## Comandos Úteis

- `task scaffold STORY-NNN`: Cria estrutura inicial.
- `mvn test`: Roda testes unitários.
- `mvn verify`: Roda testes de integração.
