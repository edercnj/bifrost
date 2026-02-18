---
name: write-adr
description: "Skill: Write Architecture Decision Record (ADR) — Guia a criação de uma ADR seguindo o padrão do projeto."
---

# Skill: Write ADR

Esta skill orienta a criação de uma nova ADR (Architecture Decision Record) para o Bifrost.

## Contexto

ADRs são registros imutáveis de decisões significativas de arquitetura. Elas explicam o PORQUÊ de uma escolha, não apenas o QUE.

## Estrutura Obrigatória

O arquivo deve ser salvo em `docs/adrs/ADR-[MODULE]-NNN.md` (onde MODULE é a sigla de 3 letras do módulo ou BIF para global).

```markdown
# ADR-[SIGLA]-NNN: [Título Curto e Descritivo]

**Status:** [Proposed | Accepted | Deprecated | Superseded]
**Data:** YYYY-MM-DD
**Autor:** [Nome/Role]
**Deciders:** [Lista de Stakeholders]

## Contexto

[Descreva o problema, as forças em jogo e as restrições. Por que precisamos tomar essa decisão agora?]

## Decisão

[Descreva a decisão tomada de forma clara e assertiva. Use imperativo: "Nós usaremos...", "O sistema deve..."]

## Consequências

### Positivas

- [Benefício 1]
- [Benefício 2]

### Negativas

- [Trade-off 1]
- [Custo 1]

### Riscos

- [Risco 1] (Mitigação: ...)

## Alternativas Consideradas

### Alternativa 1: [Nome]

- **Prós:** ...
- **Contras:** ...

## Referências

- [Links]
```

## Checklist de Qualidade

1.  **Status:** A ADR tem um status claro?
2.  **Contexto:** O problema está bem definido? Alguém novo no projeto entenderia?
3.  **Decisão:** A decisão é inequívoca?
4.  **Trade-offs:** As consequências negativas foram listadas honestamente? (Não existe "bala de prata").
5.  **Alternativas:** Pelo menos uma alternativa foi considerada e descartada com justificativa?

## Prompt de Execução (Exemplo)

"Atue como Architect. Escreva a ADR-BIF-010 para definir o padrão de Logs Estruturados em JSON para todos os serviços, usando ECS (Elastic Common Schema). O contexto é a necessidade de unificar logs no Kibana."
