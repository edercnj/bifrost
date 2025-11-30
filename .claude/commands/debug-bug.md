---
description: Investigar e propor correção para um bug em serviços Go do Bifrost
argument-hint: [titulo-curto-do-bug]
---

# /debug-bug — Investigar bug (Bifrost / Go)

Use este comando quando o desenvolvedor quiser ajuda para entender e corrigir um bug.

Se `$ARGUMENTS` não estiver vazio, trate-o como título/resumo do bug. Em seguida, peça:

- passos para reproduzir,
- comportamento esperado vs. atual,
- logs, traces, métricas e stack traces relevantes.

## Objetivo

1. Formular hipóteses de causa raiz.
2. Sugerir instruções concretas de investigação (logs extras, spans, métricas, testes).
3. Propor uma ou mais correções em Go (com trechos de código quando possível).
4. Sugerir testes de regressão.

## Orquestração sugerida

- `backend-go-bifrost`: analisar o código Go e identificar possíveis causas.
- `tests-bifrost`: criar/ajustar testes que reproduzam o bug.
- `observability-bifrost`: usar e/ou propor métricas, logs e traces para isolar o problema.
- `database-bifrost`: quando houver suspeita de problema de dados/queries/locks.
- `security-bifrost`: quando o bug tiver possível impacto em segurança.
- `devops-bifrost`: quando houver suspeita de problema de infra/K8s/configuração.

Entregue a análise em formato:

- **Hipótese principal**
- **Hipóteses alternativas**
- **Correção sugerida**
- **Testes de regressão sugeridos**
- **Indicadores para monitorar após o fix**
