# Regra 06 — Git Workflow e Commits

## Estratégia de Branches
```
main (stable) ← feature/STORY-NNN-description
```

## Naming de Branch
```
feat/STORY-NNN-short-kebab-description
```
Máximo 50 caracteres. Exemplos:
- `feat/STORY-001-socket-echo-test`
- `feat/STORY-002-debit-sale`
- `feat/STORY-009-merchant-api`
- `fix/STORY-004-reversal-de90-parse`

## Formato de Commit (Conventional Commits)
```
<type>(<scope>): <description>

[body opcional]

[footer opcional]
```

### Types
| Type | Quando |
|------|--------|
| feat | Nova funcionalidade |
| test | Apenas testes |
| fix | Correção de bug |
| refactor | Reestruturação sem mudar comportamento |
| docs | Documentação |
| build | Build, deps, CI/CD |
| chore | Manutenção geral |
| infra | Kubernetes, Docker, configuração de deploy |

### Scopes
| Scope | Área |
|-------|------|
| socket | Adapter TCP Socket |
| rest | Adapter REST API |
| domain | Domain model e engine |
| persistence | Adapter PostgreSQL |
| k8s | Kubernetes manifests |
| docker | Dockerfile e compose |
| config | Configuração Quarkus |
| migration | Flyway migrations |
| debit | Handler de débito |
| credit | Handler de crédito |
| reversal | Handler de estorno |
| voucher | Handler de voucher |
| transport | Handler de transporte |
| preauth | Handler de pré-autorização |
| merchant | API de merchant/terminal |
| echo | Echo test handler |

### Regras
- Máximo **72 caracteres** na primeira linha
- Modo imperativo em inglês: "add", "fix", "implement" (não "added", "fixing")
- Uma mudança lógica por commit
- Exemplos:
  - `feat(socket): add TCP server with 2-byte framing`
  - `feat(debit): implement cents-based authorization rule`
  - `test(debit): add parametrized tests for all cent values`
  - `infra(k8s): add PostgreSQL StatefulSet manifest`
  - `build(docker): add multi-stage Dockerfile for native build`

## Workflow por Story
1. Criar branch: `git checkout -b feat/STORY-NNN-description`
2. Implementar (commits atômicos)
3. Rodar testes: `mvn verify`
4. Push: `git push -u origin feat/STORY-NNN-description`
5. Criar PR via `gh pr create`
6. Merge para main após aprovação

## Checklist Antes de Merge
- [ ] Testes passando (`mvn verify`)
- [ ] Cobertura ≥ 95% line, ≥ 90% branch
- [ ] Javadoc em classes/métodos públicos
- [ ] Sem warnings do compilador
- [ ] Migration Flyway aplicada e testada
- [ ] Manifestos K8S atualizados (se aplicável)
- [ ] application.properties configurado
- [ ] Smoke tests passando (se disponíveis — ver Rule 22 e skills `smoke-test-api` / `smoke-test-socket`)
