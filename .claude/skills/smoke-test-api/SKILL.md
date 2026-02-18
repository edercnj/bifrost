---
name: smoke-test-api
description: "Skill: Smoke Test API (Newman) — Executa smoke tests automatizados contra a REST API do simulador usando Newman/Postman em ambiente Kubernetes."
allowed-tools: Read, Bash, TodoWrite
argument-hint: "[--env local|minikube|staging] [--k8s]"
---

# Skill: Smoke Test API (Newman)

## Descrição

Orquestra a execução de smoke tests contra a REST API do simulador usando Newman (CLI do Postman).
Valida que a aplicação funciona corretamente em um ambiente Kubernetes (Minikube local ou cluster remoto).

## Pré-requisitos

- Newman instalado: `npm install -g newman`
- Kubernetes (Minikube) rodando com o simulador deployed
- kubectl instalado (se usar `--k8s`)
- Endpoints REST implementados (STORY-009)

## Fluxo de Execução

```
1. Verificar pré-requisitos (newman, kubectl)
2. Setup port-forward K8s (se --k8s)
3. Aguardar health check (/q/health/ready)
4. Executar Newman com a collection
5. Coletar e reportar resultados
6. Cleanup port-forward (automático via trap EXIT)
7. Reportar exit code
```

## Como Usar

### Execução Padrão (port-forward já ativo)

```bash
cd /path/to/authorizer-simulator
./smoke-tests/api/run-smoke-api.sh
```

### Com Port-Forward Automático (Minikube)

```bash
./smoke-tests/api/run-smoke-api.sh --k8s
```

### Contra Staging

```bash
./smoke-tests/api/run-smoke-api.sh --env staging
```

### Via dev-setup.sh

```bash
./scripts/dev-setup.sh --smoke
```

## Integração com Feature Lifecycle

Este skill pode ser invocado após a Fase 5 (Commit & PR) do feature lifecycle
para validar que a aplicação funciona em ambiente real antes do review do Tech Lead.

### Invocação no Lifecycle (Fase 5.5 — Smoke Test)

```prompt
Após criar o PR e antes do Tech Lead Review:

1. Verificar se Newman está instalado:
   npm list -g newman || npm install -g newman

2. Executar smoke tests (com port-forward automático):
   ./smoke-tests/api/run-smoke-api.sh --k8s

3. Reportar resultado:
   - Se exit code 0 → Smoke tests passaram, prosseguir para Tech Lead Review
   - Se exit code 1 → Testes falharam, investigar e corrigir antes do review
   - Se exit code 2 → Ambiente não subiu, verificar pods: kubectl -n bifrost-simulator get pods
```

## Artefatos

| Arquivo | Descrição |
|---------|-----------|
| `smoke-tests/api/authorizer-simulator.postman_collection.json` | Collection Newman com todos os cenários |
| `smoke-tests/api/environment.local.json` | Environment para localhost |
| `smoke-tests/api/environment.minikube.json` | Environment para Minikube (port-forward) |
| `smoke-tests/api/environment.staging.json` | Environment para staging K8S |
| `smoke-tests/api/run-smoke-api.sh` | Script de execução (suporta `--k8s`) |
| `.claude/rules/22-smoke-tests.md` | Rule com contrato de smoke tests |

## Cenários Cobertos

| Grupo | Cenários | Criticidade |
|-------|----------|-------------|
| Health Checks | Liveness, Readiness | CRÍTICO |
| Merchants CRUD | Create, List, Find, Update, Delete | CRÍTICO/ALTO |
| Terminals CRUD | Create, List, Find, Update | CRÍTICO/ALTO |
| Cenários de Erro | 409 Duplicate, 404 Not Found, 400 Validation | MÉDIO |
| Cleanup | Delete + Verify Deletion | ALTO |

## Troubleshooting

| Problema | Causa Provável | Solução |
|----------|---------------|---------|
| `newman: command not found` | Newman não instalado | `npm install -g newman` |
| Health check timeout | App não subiu ou port-forward inativo | Verificar pods: `kubectl -n bifrost-simulator get pods` |
| 500 Internal Server Error | Bug na aplicação | Verificar logs: `kubectl -n bifrost-simulator logs -l app.kubernetes.io/name=authorizer-simulator` |
| 409 inesperado | Dados de execução anterior | Limpar banco ou usar IDs únicos (já feito) |
| Connection refused | Port-forward não está ativo | Usar `--k8s` ou `./scripts/dev-setup.sh --start` |
