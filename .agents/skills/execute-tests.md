---
description: Planejar e executar estratégia de testes (unitário, integração, contrato, e2e) para um serviço/mudança
argument-hint: [escopo-ou-tipo-de-teste]
---

# /execute-tests — Planejar e revisar testes (Bifrost / Go)

Use este comando quando for necessário estruturar ou revisar a bateria de testes para uma mudança ou serviço.

Se `$ARGUMENTS` não estiver vazio, trate-o como escopo ou tipo principal de teste (ex.: `all`, `unit`, `integration`, `payments-service`).
Caso contrário, peça ao usuário o contexto da mudança (serviço, módulos, criticidade).

## Objetivo

1. Definir quais tipos de testes são necessários (unit, integração, contrato, e2e, eventualmente performance).
2. Sugerir comandos de execução em Go (`go test ./...`, pastas específicas, flags de cobertura).
3. Avaliar qualitativamente se o conjunto de testes é suficiente.

## Orquestração sugerida

- `tests-bifrost`: desenhar pirâmide de testes adequada ao risco.
- `backend-go-bifrost`: garantir testabilidade de código e sugerir refatorações quando necessário.
- `security-bifrost`: sugerir cenários de segurança (validações, autorização, dados sensíveis).
- `observability-bifrost`: apoiar diagnóstico de falhas via métricas/logs/traces em ambientes de teste.

Estruture a resposta em:

- **Contexto e criticidade**
- **Estratégia de testes (por tipo)**
- **Comandos sugeridos**
- **Gaps de cobertura e recomendações**
