---
name: feature-lifecycle
description: "Skill: Feature Lifecycle (Simulador de Autorizador) — Orquestra o ciclo completo de implementação de uma story, desde planejamento até PR, com roles especializados e parallelização de reviews."
allowed-tools: Read, Write, Edit, Bash, Grep, Glob, Skill, TodoWrite
argument-hint: "[STORY-NNN]"
context: fork
agent: general-purpose
disable-model-invocation: true
---

# Skill: Feature Lifecycle (Simulador de Autorizador)

## Descrição

Orquestra o ciclo completo de implementação de uma story, desde planejamento até PR.

## Papéis e Modelos

| Papel                  | Agente                    | Modelo       | Fase                     |
| ---------------------- | ------------------------- | ------------ | ------------------------ |
| Architect              | architect.md              | **Opus 4.6** | Fase 1 (Planejamento)    |
| Database Engineer      | database-engineer.md      | **Opus 4.6** | Fase 1 (Schema Design)   |
| Java Developer SR      | java-developer.md         | **Sonnet**   | Fase 2 (Tasks, per-task) |
| Security Reviewer      | security-reviewer.md      | **Haiku**    | Fase 3 (Review)          |
| QA Reviewer            | qa-reviewer.md            | **Haiku**    | Fase 3 (Review)          |
| Performance Reviewer   | performance-reviewer.md   | **Haiku**    | Fase 3 (Review)          |
| Database Reviewer      | database-reviewer.md      | **Haiku**    | Fase 3 (Review)          |
| Observability Engineer | observability-engineer.md | **Haiku**    | Fase 3 (Review)          |
| DevOps Engineer        | devops-engineer.md        | **Haiku**    | Fase 3 (Review)          |
| API Designer           | api-designer.md           | **Haiku**    | Fase 3 (Review, se REST) |
| Tech Lead              | tech-lead.md              | **Sonnet**   | Fase 6 (Review do PR)    |

## Fluxo Completo

```prompt
Fase 0: Preparação
    │
    ▼
Fase 1: PLANEJAMENTO (Architect + DB Engineer) ← Opus 4.6
    │   ├── Architect cria Plano de Implementação + Task Breakdown
    │   └── DB Engineer desenha Schema + Migration
    │
    ▼
Fase 1B: Planejamento de Testes ← Opus 4.6
    │   └── Test Scenario Planner define todos cenários
    │
    ▼
Fase 2: IMPLEMENTAÇÃO POR TASKS (Multi-Agent, Multi-Commit) ← Sonnet
    │   ├── 2.0: Pre-Flight (ler plan, resumir mistakes/cheatsheet)
    │   ├── 2.1: Executar Tasks T1..TN na ordem de dependências
    │   │       ├── T1: Subagente Sonnet (contexto mínimo) → commit
    │   │       ├── T2: Subagente Sonnet (contexto mínimo) → commit
    │   │       ├── ...
    │   │       └── TN: Subagente Sonnet (contexto mínimo) → commit
    │   ├── 2.2: Commit atômico após cada task (orchestrador)
    │   ├── 2.3: Tasks paralelas quando grafo permite
    │   ├── 2.4: mvn verify (verificação final)
    │   └── 2.5: Relatório de cobertura
    │
    ▼
Fase 3: REVIEW PARALELO (7-8 Reviewers) ← Haiku
    │   ├── Security Reviewer
    │   ├── QA Reviewer
    │   ├── Performance Reviewer
    │   ├── Database Reviewer
    │   ├── Observability Engineer
    │   ├── DevOps Engineer
    │   ├── API Designer (se REST)
    │   └── [Todos em PARALELO via Task tool]
    │
    ▼
Fase 4: CORREÇÕES + FEEDBACK
    │   ├── Java Developer corrige issues críticos
    │   ├── mvn compile -Xlint:all + mvn verify + self-review
    │   └── Atualizar common-mistakes.md com novos erros encontrados
    │
    ▼
Fase 5: COMMIT & PR
    │   ├── Push commits (já atômicos da Fase 2)
    │   └── PR via gh CLI
    │
    ▼
Fase 5.5: SMOKE TESTS (Sob Demanda)
    │   ├── Newman (REST API) — se story envolve REST
    │   └── Socket Client (ISO 8583) — se story envolve TCP
    │
    ▼
Fase 6: TECH LEAD REVIEW (no PR) ← Sonnet
    │   ├── Review do diff consolidado do PR (visão holística)
    │   ├── Checklist de 40 pontos no PR final
    │   ├── GO → merge
    │   └── NO-GO → correções + push (sem novo PR)
    │
    ▼
Fase 7: VERIFICAÇÃO FINAL + CLEANUP
    │   ├── 7.1: DoD Checklist (22 checks: phases + quality + git + artifacts)
    │   ├── 7.2: Reportar resultado (PASS/FAIL por categoria)
    │   ├── 7.3: Atualizar IMPLEMENTATION-MAP
    │   └── 7.4: git checkout main && git pull origin main
    │
    ▼
    ✅ DONE — Pronto para próxima story
```

---

## Fase 0 — Preparação

**Executor:** Claude (direto, sem agente)
**Modelo:** Qualquer

### Ações

1. Ler a Story: `stories/STORY-NNN.md`
2. Ler o EPIC: `stories/EPIC-001.md` (regras globais, DoD)
3. Verificar dependências: stories predecessoras completas?
4. Ler ADRs relevantes: `docs/adr/`
5. Ler Rules aplicáveis: `.claude/rules/`
6. Criar branch: `git checkout -b feat/STORY-NNN-description`

### Critério de Saída da Fase 0

- Story e EPIC lidos
- Dependências satisfeitas
- Branch criada

---

## Fase 1 — Planejamento (Architect + DB Engineer)

**Executor:** Task tool com agente `architect.md`
**Modelo:** Opus 4.6

### Prompt Template para o Architect

```prompt
Você é o Architect do projeto authorizer-simulator.

Leia estes arquivos:
- stories/STORY-NNN.md
- stories/EPIC-001.md
- docs/adr/ (ADRs relevantes)
- .claude/rules/05-architecture.md
- .claude/rules/02-java-coding.md
- .claude/rules/16-database-design.md (se tem DB)
- .claude/rules/17-api-design.md (se tem REST)
- .claude/rules/18-observability.md

Produza um PLANO DE IMPLEMENTAÇÃO seguindo o formato definido em architect.md.
Salve o plano em: docs/plans/STORY-NNN-plan.md
```

### Se a Story envolve banco de dados

**Executor adicional:** Task tool com agente `database-engineer.md`
**Modelo:** Opus 4.6

```prompt
Você é o Database Engineer do projeto authorizer-simulator.

Leia:
- docs/plans/STORY-NNN-plan.md (plano do Architect)
- .claude/rules/16-database-design.md
- .claude/skills/database/SKILL.md

Produza:
1. Schema design detalhado
2. Migration Flyway (V{N}__{description}.sql)
3. Índices recomendados
4. Queries de exemplo para o Repository

Salve em: docs/plans/STORY-NNN-database.md
```

### Critério de Saída da Fase 1

- `docs/plans/STORY-NNN-plan.md` criado
- `docs/plans/STORY-NNN-database.md` criado (se aplicável)
- Plano revisado e completo

---

## Fase 1B — Planejamento de Testes

**Executor:** Task tool com skill `test-scenario-planner`
**Modelo:** Opus 4.6

### Prompt Template da Fase 1B

```prompt
Leia:
- stories/STORY-NNN.md
- docs/plans/STORY-NNN-plan.md
- .claude/rules/03-testing.md

Produza um plano de testes cobrindo as 8 categorias:
- Happy path (1 teste por método público)
- Error path (1 teste por exceção)
- Boundary tests
- Parametrized tests (centavos, MCCs, etc.)
- Integration tests (@QuarkusTest + Testcontainers)
- API tests (REST Assured, se aplicável)
- Socket tests (se aplicável)
- Performance tests (cenários Gatling com SLAs)
- E2E tests (fluxo completo TCP → Parse → DB → Response)
- Persistent connection tests (multi-mensagem, idle, timeout, backpressure)

Salve em: docs/plans/STORY-NNN-tests.md
```

### Critério de Saída da Fase 1B

- `docs/plans/STORY-NNN-tests.md` criado

---

## Fase 2 — Implementação por Tasks (Multi-Agent, Multi-Commit)

**Executor:** Claude direto (orchestrador) + Task tool com agente `java-developer.md` (Sonnet) por task
**Princípio:** Cada task do Task Breakdown (plano seção 10) é executada por um subagente independente com contexto mínimo. Cada task produz um commit atômico. O orchestrador coordena a execução, faz commits e verifica compilação.

### Passo 2.0: Pre-Flight (orchestrador direto)

1. Ler `docs/plans/STORY-NNN-plan.md` seção 10 (Task Breakdown)
2. Ler `docs/common-mistakes.md` e resumir em 5 bullet points
3. Ler `docs/developer-cheatsheet.md` e resumir em 5 bullet points
4. Construir lista de tasks com dependências a partir da Task Table

### Passo 2.1: Executar Tasks na Ordem de Dependências

Para cada task, spawnar um subagente **Sonnet** com prompt contendo APENAS:
- Os arquivos da coluna "Must Read" (conteúdo lido inline, não como referência)
- Os 5 bullet points de common-mistakes
- 7 linhas de "REGRAS CRÍTICAS" inline:
  1. Assinatura de métodos em 1 linha (só quebrar se > 120 chars)
  2. Constructor injection com `@Inject` (nunca field injection)
  3. `Optional<T>` para retornos de busca (nunca `null`)
  4. Records para DTOs, VOs, Events
  5. Constantes nomeadas (nunca magic numbers/strings)
  6. Métodos ≤ 25 linhas, fazem UMA coisa
  7. Classes ≤ 250 linhas, UMA responsabilidade
- A seção relevante do plano (copiada inline, não o plano inteiro)
- Lista de arquivos a criar/modificar (da Task Table)

**Resultado**: cada agente recebe ~200-400 linhas de contexto em vez de ~1500.

```prompt
# Template de Prompt para Subagente (por Task)

Você é o Java Developer SR do projeto authorizer-simulator.

## REGRAS CRÍTICAS (memorize)
1. Assinatura de métodos em 1 linha (só quebrar se > 120 chars)
2. Constructor injection com @Inject (nunca field injection)
3. Optional<T> para retornos de busca (nunca null)
4. Records para DTOs, VOs, Events
5. Constantes nomeadas (nunca magic numbers/strings)
6. Métodos ≤ 25 linhas, fazem UMA coisa
7. Classes ≤ 250 linhas, UMA responsabilidade

## ERROS COMUNS (evite)
[5 bullet points resumidos do common-mistakes.md]

## SUA TASK
- Task ID: T{N}
- Nome: [nome da task]
- Arquivos a criar: [lista]
- Arquivos a modificar: [lista]
- Commit message (para referência): [mensagem]

## CONTEXTO (seção relevante do plano)
[seção do plano copiada inline]

## REFERÊNCIA (regras relevantes)
[conteúdo dos arquivos da coluna "Must Read"]

## INSTRUÇÕES
1. Implemente APENAS os arquivos listados acima
2. Rode `mvn compile -Xlint:all` ao final
3. NÃO faça commit (o orchestrador faz)
4. NÃO leia arquivos fora do escopo indicado
```

### Passo 2.2: Commit Atômico após Cada Task

O orchestrador (não o subagente) faz após cada task completar com sucesso:
```bash
git add {files da task}
git commit -m "{commit message do Task Breakdown}

Co-Authored-By: Claude <noreply@anthropic.com>"
```

### Passo 2.3: Tasks Paralelas

Quando o grafo de dependências permite (ex: T7 e T8 após T6), lançar subagentes em paralelo numa única mensagem com múltiplas chamadas Task tool.

### Passo 2.4: Verificação Final

```bash
mvn verify  # testes + cobertura
```

Se falhar: spawnar agente corretivo com o erro + arquivos relevantes (max 2 retries).
Se falhar após 3 tentativas: ABORT com relatório do que completou.

### Passo 2.5: Relatório de Cobertura

Após `mvn verify` passar, gerar o **Relatório de Cobertura por Classe**:

1. Identificar classes modificadas: `git diff main --name-only -- '*.java' | grep -v 'src/test/'`
2. Parsear o relatório JaCoCo XML: `target/site/jacoco/jacoco.xml`
3. Para cada classe modificada, extrair:
   - **Line Coverage %**: `<counter type="LINE" missed="X" covered="Y"/>` → `Y/(X+Y) * 100`
   - **Branch Coverage %**: `<counter type="BRANCH" missed="X" covered="Y"/>` → `Y/(X+Y) * 100` (ou `-` se não tem branches)
4. Parsear resultados de teste do Surefire/Failsafe:
   - `target/surefire-reports/*.xml` e `target/failsafe-reports/*.xml`
   - Contar: tests, failures, errors, skipped

#### Formato do Relatório de Cobertura

```
┌───────────────────────────┬───────┬────────┐
│          Classe           │ Line  │ Branch │
├───────────────────────────┼───────┼────────┤
│ CentsDecisionEngine       │ 100%  │ 95.0%  │
├───────────────────────────┼───────┼────────┤
│ DebitAuthorizationHandler │ 97.3% │ 88.5%  │
├───────────────────────────┼───────┼────────┤
│ TransactionRepository     │ 92.1% │ -      │
└───────────────────────────┴───────┴────────┘

Testes: XX passing, XX failing, XX errors, XX skipped
Cobertura Global: XX% line / XX% branch
```

Salvar relatório em: `docs/reports/STORY-NNN-coverage.md`

### Error Handling

- Se uma task falha após compilação: retry com erro no prompt (max 2 retries)
- Se falha após 3 tentativas: ABORT com report do que completou
- Tasks commitadas são preservadas em git (rollback point por task)
- **Resumption**: se detecta commits da story no branch atual, perguntar ao usuário "Resumir de T{N}?"

### Critério de Saída da Fase 2

- Todas as tasks completadas com commit atômico
- ZERO warnings em `mvn compile -Xlint:all`
- `mvn verify` passando
- Cobertura ≥ 95% line, ≥ 90% branch
- Relatório de cobertura gerado em `docs/reports/STORY-NNN-coverage.md`

---

## Fase 3 — Review Paralelo (7-8 Reviewers)

**Executor:** Task tool × 7-8 agentes em PARALELO
**Modelo:** Haiku (rápido e barato para reviews)

### INSTRUÇÃO CRÍTICA — Paralelização Obrigatória

**VOCÊ DEVE enviar TODAS as chamadas Task tool em UMA ÚNICA mensagem.**
Uma mensagem do assistente contendo 7-8 blocos de invocação Task simultâneos.
NÃO envie uma Task, espere o resultado, e depois envie outra — isso é SEQUENCIAL e PROIBIDO nesta fase.

**Regra de Ouro:**

- 7-8 Task calls em UMA mensagem = PARALELO (correto)
- 1 Task call por mensagem = SEQUENCIAL (errado, proibido)

### Prompt base para TODOS os reviewers

Cada Task recebe o prompt abaixo, substituindo `[AGENT_FILE]` e `[OUTPUT_FILE]`:

```prompt
Leia o arquivo .claude/agents/[AGENT_FILE] para entender seu papel, checklist e quais rules ler.

IMPORTANTE: O agent file contém um "Passo 1" que lista as rules que você DEVE ler antes de revisar.
Leia TODAS as rules listadas no Passo 1 do agent file. Elas são seu gabarito de qualidade.

Revise o código implementado para STORY-NNN.

Contexto:
- Story: stories/STORY-NNN.md
- Plano: docs/plans/STORY-NNN-plan.md
- Código: src/main/java/com/bifrost/simulator/
- Testes: src/test/java/com/bifrost/simulator/
- Migrations: src/main/resources/db/migration/
- Config: src/main/resources/application.properties
- Rules: .claude/rules/ (conforme listado no Passo 1 do agent file)

Produza seu relatório no formato definido no agent file.
Salve em: docs/reviews/[OUTPUT_FILE]
```

### Lista de Tasks a lançar (TODAS na mesma mensagem)

| #   | Agent File                | Output File                | Descrição                                                     |
| --- | ------------------------- | -------------------------- | ------------------------------------------------------------- |
| 1   | security-reviewer.md      | STORY-NNN-security.md      | Segurança: dados sensíveis, PAN masking, input validation     |
| 2   | qa-reviewer.md            | STORY-NNN-qa.md            | Testes: cobertura, qualidade, cenários                        |
| 3   | performance-reviewer.md   | STORY-NNN-performance.md   | Performance: latência, concorrência, native build             |
| 4   | database-reviewer.md      | STORY-NNN-database.md      | Banco: schema, migrations, índices, queries                   |
| 5   | observability-engineer.md | STORY-NNN-observability.md | Observabilidade: spans, métricas, logging, health             |
| 6   | devops-engineer.md        | STORY-NNN-devops.md        | Infra: Docker, K8S, config, resiliência                       |
| 7   | api-designer.md           | STORY-NNN-api.md           | API REST: design, contratos (SOMENTE se a story envolve REST) |

Todas as Tasks usam `subagent_type: general-purpose` e `model: haiku`.

### Critério de Saída da Fase 3

- 7-8 relatórios de review coletados
- Issues categorizados: CRÍTICO (bloqueante) | MÉDIO | BAIXO

---

## Fase 4 — Correções + Feedback Loop

### Passo 4.1 — Correções (Java Developer)

**Modelo:** Sonnet

```prompt
Corrija os issues CRÍTICOS identificados pelos reviewers:
[lista de issues críticos extraídos dos relatórios]

Após correção:
1. mvn compile -Xlint:all (ZERO warnings)
2. mvn verify (testes + cobertura)
3. Refazer self-review nos arquivos corrigidos
```

### Passo 4.2 — Feedback Loop (Atualizar Memória Institucional)

**Executor:** Claude direto (sem agente)
**OBRIGATÓRIO** — Executar SEMPRE após as correções.

```prompt
Analise TODOS os relatórios de review da Fase 3 (docs/reviews/STORY-NNN-*.md).

Para cada issue encontrado (CRÍTICO, MÉDIO ou BAIXO):
1. Verificar se já existe em docs/common-mistakes.md
2. Se NÃO existe → adicionar com exemplo CONCRETO do código desta story
3. Se já existe → incrementar frequência se necessário

Atualizar a tabela "Registro de Atualizações" no final do arquivo com:
- Data
- Story (STORY-NNN)
- Quantidade de erros adicionados
- Adicionado por (Feedback Loop)

Isso garante que o próximo developer NÃO repetirá os mesmos erros.
```

### Critério de Saída da Fase 4

- Issues críticos dos reviewers corrigidos
- `mvn compile -Xlint:all` com ZERO warnings
- `mvn verify` passando com cobertura ≥ 95% line, ≥ 90% branch
- `docs/common-mistakes.md` atualizado com novos erros encontrados

---

## Fase 5 — Commit & PR

**Executor:** Claude direto
**Modelo:** Qualquer

### Ações de Push e PR

> **Nota:** Commits atômicos já foram feitos na Fase 2 (um por task). Esta fase apenas faz push e cria o PR.

1. Push: `git push -u origin feat/STORY-NNN-description`
2. PR: `gh pr create --title "feat(scope): description" --body "..."`

### Formato do PR Body

```markdown
## Summary

- [bullet points das mudanças]

## Story

STORY-NNN: [título]

## Specialist Reviews (Fase 3)

| Reviewer      | Score     | Status |
| ------------- | --------- | ------ |
| Security      | XX/20     | ✅     |
| QA            | XX/24     | ✅     |
| Performance   | XX/26     | ✅     |
| Database      | XX/16     | ✅     |
| Observability | XX/18     | ✅     |
| DevOps        | XX/20     | ✅     |
| API Design    | XX/16     | ✅ (se aplicável) |

## Coverage Report

| Classe | Line | Branch |
|--------|------|--------|
| ClasseA | XX.X% | XX.X% |
| ClasseB | XX.X% | XX.X% |
| **Global** | **XX%** | **XX%** |

## Test Results

- Tests: XX passing, 0 failing, 0 errors, 0 skipped

## Checklist

- [ ] `mvn verify` passing
- [ ] Coverage ≥ 95% line / ≥ 90% branch
- [ ] ZERO warnings em `mvn compile -Xlint:all`
- [ ] Self-review concluído
- [ ] Awaiting Tech Lead review
```

### Critério de Saída da Fase 5

- PR criado com URL
- Status: **Awaiting Smoke Tests** (se aplicável) ou **Awaiting Tech Lead Review**

---

## Fase 5.5 — Smoke Tests (Opcional, Sob Demanda)

**Executor:** Claude direto (via skill `smoke-test-api` e/ou `smoke-test-socket`)
**Modelo:** Qualquer

> **Nota:** Esta fase é executada sob demanda. Conforme maturidade, será promovida para obrigatória.

### Quando Executar

- **Se a story envolve REST API:** Executar smoke tests Newman (`smoke-test-api`)
- **Se a story envolve Socket TCP:** Executar smoke tests Socket (`smoke-test-socket`)
- **Se a story envolve ambos:** Executar os dois

### Ações

```bash
# REST API smoke tests (via K8s port-forward)
npm list -g newman || npm install -g newman
./smoke-tests/api/run-smoke-api.sh --k8s

# Ou via dev-setup.sh (requer Minikube rodando)
./scripts/dev-setup.sh --smoke

# Socket smoke tests (requer Minikube rodando)
./scripts/dev-setup.sh --smoke-socket
```

### Critério de Saída da Fase 5.5

- Smoke tests executados com exit code 0
- Se falhar: investigar e corrigir antes de prosseguir para Tech Lead Review
- Resultado reportado no PR body (seção Smoke Tests)

---

## Fase 6 — Tech Lead Review (no PR)

**Executor:** Task tool com agente `tech-lead.md`
**Modelo:** Sonnet

### Por que o Tech Lead revisa no PR (não antes)

O PR é a visão consolidada e final do código: diff completo, arquivos agrupados, contexto
entre mudanças. Issues que escapam em reviews de arquivos individuais ficam visíveis na
visão holística do PR. Além disso, correções da Fase 4 podem introduzir novos problemas
que só seriam detectados nesta revisão final.

### Prompt Template do Tech Lead

```prompt
Você é o Tech Lead do projeto authorizer-simulator.

Leia o arquivo .claude/agents/tech-lead.md para entender seu checklist completo de 40 pontos.

IMPORTANTE: Leia `.claude/rules/02-java-coding.md` INTEIRO — é seu gabarito.

Revise o PR da STORY-NNN fazendo:

1. Listar TODOS os arquivos do PR:
   git diff main --name-only

2. Ver o diff COMPLETO do PR (visão consolidada):
   git diff main

3. Para CADA arquivo .java, ler o conteúdo COMPLETO e aplicar o checklist de 40 pontos.

4. Atenção especial a:
   - Problemas ENTRE arquivos (inconsistências, imports cruzados, patterns repetidos)
   - Código das CORREÇÕES da Fase 4 (podem ter introduzido novos issues)
   - Visão holística: o conjunto faz sentido como um todo?

5. Compilar e verificar:
   mvn compile -Xlint:all
   mvn verify

6. Ler relatórios dos reviewers da Fase 3 (docs/reviews/STORY-NNN-*.md)
   para verificar se todos os issues CRÍTICOS foram realmente corrigidos.

Contexto:
- Story: docs/stories/STORY-NNN.md
- Plano: docs/plans/STORY-NNN-plan.md
- Reviews: docs/reviews/STORY-NNN-*.md
- Cobertura: docs/reports/STORY-NNN-coverage.md

Decisão: GO (merge) ou NO-GO (listar correções necessárias)
Salve em: docs/reviews/STORY-NNN-tech-lead.md
```

### Se NO-GO: Ciclo de Correção

```prompt
Se o Tech Lead retornar NO-GO:

1. Java Developer (Sonnet) corrige os issues listados pelo Tech Lead
2. git add + git commit + git push (atualiza o PR existente, NÃO cria novo)
3. Tech Lead revisa NOVAMENTE (apenas os arquivos corrigidos + diff incremental)
4. Repetir até GO

Máximo 2 ciclos de correção. Se após 2 ciclos ainda NO-GO, escalar para revisão manual.
```

### Critério de Saída da Fase 6

- Tech Lead: GO (≥ 34/40 pontos, zero críticos)
- Review salvo em `docs/reviews/STORY-NNN-tech-lead.md`
- PR aprovado e pronto para merge

---

## Saída Final do Lifecycle

```prompt
✅ Feature Lifecycle Complete — STORY-NNN

PR: https://github.com/org/repo/pull/NNN
Branch: feat/STORY-NNN-description
Tests: XX passing, 0 failing, 0 errors
Tech Lead: GO (XX/40)

Coverage Report:
┌───────────────────────────┬───────┬────────┐
│          Classe           │ Line  │ Branch │
├───────────────────────────┼───────┼────────┤
│ ClasseA                   │ XX.X% │ XX.X%  │
├───────────────────────────┼───────┼────────┤
│ ClasseB                   │ XX.X% │ XX.X%  │
├───────────────────────────┼───────┼────────┤
│ ClasseC                   │ XX.X% │ -      │
└───────────────────────────┴───────┴────────┘
Global: XX% line / XX% branch

Specialist Reviews (Fase 3):
- Security: XX/20
- QA: XX/24
- Performance: XX/26
- Database: XX/16
- Observability: XX/18
- DevOps: XX/20
- API Design: XX/16

Tech Lead Review (Fase 6): XX/40 — 🟢 GO

Total review points: XXX/180 (XX%)

IMPLEMENTATION-MAP: STORY-NNN → ✅ Done
```

---

## Fase 7 — Verificação Final + Cleanup

**OBRIGATÓRIO** — Executar SEMPRE ao final do lifecycle, independente do resultado.
**NUNCA** encerrar o lifecycle sem executar o Passo 7.1 (DoD Checklist).

### Passo 7.1: Definition of Done Checklist

O orchestrador verifica cada item e reporta PASS/FAIL:

#### Phase Execution Checks (CRÍTICO)

| # | Check | Verificação |
|---|-------|-------------|
| 1 | Fase 0 — Branch | Branch `feat/STORY-NNN` existe (`git branch --list 'feat/STORY-NNN*'`) |
| 2 | Fase 1 — Plano | `docs/plans/STORY-NNN-plan.md` existe |
| 3 | Fase 1B — Testes | `docs/plans/STORY-NNN-tests.md` existe |
| 4 | Fase 2 — Commits | `git log main..HEAD --oneline` mostra commits da story |
| 5 | Fase 3 — Security | `docs/reviews/STORY-NNN-security.md` existe |
| 6 | Fase 3 — QA | `docs/reviews/STORY-NNN-qa.md` existe |
| 7 | Fase 3 — Performance | `docs/reviews/STORY-NNN-performance.md` existe |
| 8 | Fase 3 — Database | `docs/reviews/STORY-NNN-database.md` existe |
| 9 | Fase 3 — Observability | `docs/reviews/STORY-NNN-observability.md` existe |
| 10 | Fase 3 — DevOps | `docs/reviews/STORY-NNN-devops.md` existe |
| 11 | Fase 4 — Feedback | `docs/common-mistakes.md` atualizado (check timestamp ou git log) |
| 12 | Fase 5 — PR | PR existe (`gh pr list --head feat/STORY-NNN`) |
| 13 | Fase 6 — Tech Lead | `docs/reviews/STORY-NNN-tech-lead.md` existe com GO |

#### Quality Gate Checks (CRÍTICO)

| # | Check | Verificação |
|---|-------|-------------|
| 14 | Compilação | `mvn compile -Xlint:all` → ZERO warnings |
| 15 | Testes | `mvn verify` → ZERO failures |
| 16 | Line coverage | JaCoCo ≥ 95% (parsear `target/site/jacoco/jacoco.xml`) |
| 17 | Branch coverage | JaCoCo ≥ 90% (parsear `target/site/jacoco/jacoco.xml`) |

#### Git & PR Checks (CRÍTICO)

| # | Check | Verificação |
|---|-------|-------------|
| 18 | Push | `git remote show origin` confirma tracking configurado |
| 19 | PR URL | `gh pr view` retorna URL |
| 20 | Conventional Commits | `git log main..HEAD --oneline` segue padrão `type(scope): desc` |

#### Artifact Checks (MÉDIO)

| # | Check | Verificação |
|---|-------|-------------|
| 21 | Coverage report | `docs/reports/STORY-NNN-coverage.md` existe |
| 22 | IMPLEMENTATION-MAP | STORY-NNN marcada como Done em `docs/stories/IMPLEMENTATION-MAP.md` |

### Passo 7.2: Reportar Resultado

Imprimir relatório no formato:

```
============================================================
 DEFINITION OF DONE — STORY-NNN
============================================================
 PHASE CHECKS     [13/13 PASS]
 QUALITY GATES    [4/4 PASS]
 GIT & PR         [3/3 PASS]
 ARTIFACTS        [2/2 PASS]
------------------------------------------------------------
 TOTAL            [22/22 PASS]
 RESULT: ✅ COMPLETE
============================================================
 PR: https://github.com/org/repo/pull/NNN
 Tech Lead: GO (XX/40)
 Coverage: XX.X% line / XX.X% branch
 Commits: N (Conventional Commits)
============================================================
```

Se qualquer check CRÍTICO falhar → `RESULT: ❌ INCOMPLETE` com action items listando o que precisa ser corrigido.

### Passo 7.3: Atualizar IMPLEMENTATION-MAP

**OBRIGATÓRIO** — Marcar a story como concluída no mapa de implementação:

1. Abrir `docs/stories/IMPLEMENTATION-MAP.md`
2. Na **Matriz de Dependências**, alterar o Status da story de `⬜ Pending` para `✅ Done`
3. Se a story não existe na matriz, adicionar uma nova linha na posição correta

```
| STORY-NNN | Título da Story | Blocked By | Blocks | ✅ Done |
```

### Passo 7.4: Cleanup

```bash
git checkout main
git pull origin main
```

Confirmar:
```bash
git branch --show-current
# Deve imprimir: main
```

### Mensagem Final

```
🏁 Story STORY-NNN finalizada.
Branch atual: main (limpa para próxima story)
PR: https://github.com/org/repo/pull/NNN — aguardando merge
IMPLEMENTATION-MAP atualizado: STORY-NNN → ✅ Done
DoD: 22/22 PASS ✅
```

**NUNCA** encerrar o lifecycle sem executar o Passo 7.1.
