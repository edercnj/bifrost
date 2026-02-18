---
name: smoke-test-socket
description: "Skill: Smoke Test Socket (ISO 8583) — Executa smoke tests automatizados contra o socket TCP do simulador usando um client Java standalone com a lib b8583."
allowed-tools: Read, Bash, TodoWrite
argument-hint: "[--scenario echo|debit-approved|debit-denied|reversal|timeout|malformed|persistent|all] [--k8s]"
---

# Skill: Smoke Test Socket (ISO 8583)

## Descrição

Orquestra a execução de smoke tests contra o socket TCP ISO 8583 do simulador usando um client Java standalone que fala o protocolo real (2-byte framing + mensagens ISO 8583 via lib b8583). Testes rodam contra ambiente Kubernetes (Minikube local ou cluster remoto).

## Pré-requisitos

- Java 21+ instalado
- Client JAR construído: `cd smoke-tests/socket && mvn package -DskipTests`
- Kubernetes (Minikube) rodando com o simulador deployed
- kubectl instalado (se usar `--k8s`)
- Socket TCP implementado (STORY-001)
- Decision Engine implementado (STORY-002)

## Cenários Disponíveis

| Cenário | Flag | MTI | Validação |
|---------|------|-----|-----------|
| Echo Test | `echo` | 1804→1814 | RC=00, campos ecoados |
| Débito Aprovado | `debit-approved` | 1200→1210 | RC=00, DE-38 presente |
| Débito Negado | `debit-denied` | 1200→1210 | RC=51 (centavos .51) |
| Reversal | `reversal` | 1420→1430 | RC=00 |
| Timeout | `timeout` | 1200→1210 | Resposta após ~35s |
| Malformada | `malformed` | — | RC=96, conexão aberta |
| Persistente | `persistent` | Vários | 5 msgs na mesma conexão |
| Todos | `all` | Todos | Todos os cenários |

## Como Usar

### Build do Client

```bash
cd smoke-tests/socket
mvn package -DskipTests
```

### Execução

```bash
# Todos os cenários, ambiente já rodando (port-forward ativo)
./smoke-tests/socket/run-smoke-socket.sh

# Com port-forward automático do K8s (Minikube)
./smoke-tests/socket/run-smoke-socket.sh --k8s

# Cenário específico com K8s
./smoke-tests/socket/run-smoke-socket.sh --k8s --scenario echo

# Host/porta customizados (cluster remoto)
./smoke-tests/socket/run-smoke-socket.sh --host 10.0.0.1 --port 8583

# Via dev-setup.sh (requer Minikube rodando)
./scripts/dev-setup.sh --smoke-socket
```

## Integração com Feature Lifecycle

Este skill é invocado na **Fase 5.5** do feature lifecycle para stories que envolvem o socket TCP:

```prompt
Após criar o PR e antes do Tech Lead Review:

1. Build do client (se ainda não construído):
   cd smoke-tests/socket && mvn package -DskipTests

2. Executar smoke tests (com port-forward automático):
   ./smoke-tests/socket/run-smoke-socket.sh --k8s

3. Reportar resultado no PR body (seção Smoke Tests)
```

## Artefatos

| Arquivo | Descrição |
|---------|-----------|
| `smoke-tests/socket/pom.xml` | Build do client (JAR executável) |
| `smoke-tests/socket/src/` | Código-fonte do client Java |
| `smoke-tests/socket/run-smoke-socket.sh` | Script de execução (suporta `--k8s`) |
| `.claude/rules/22-smoke-tests.md` | Rule com contrato |
| `.claude/skills/smoke-test-socket/SKILL.md` | Este arquivo |

## Troubleshooting

| Problema | Causa Provável | Solução |
|----------|---------------|---------|
| `smoke-socket.jar not found` | Client não construído | `cd smoke-tests/socket && mvn package` |
| `Connection refused` (8583) | Port-forward não está ativo | Usar `--k8s` ou `./scripts/dev-setup.sh --start` |
| `Connection refused` (8080) | Port-forward HTTP não está ativo | Verificar `kubectl -n bifrost-simulator get pods` |
| Timeout no cenário `timeout` | Normal se > 35s | Verificar que não excede 60s |
| RC inesperado | Bug no Decision Engine | Verificar RULE-001 e logs: `kubectl -n bifrost-simulator logs -l app.kubernetes.io/name=authorizer-simulator` |
| Mensagem não parseia | Incompatibilidade de dialeto | Verificar versão ISO e encoding config |
