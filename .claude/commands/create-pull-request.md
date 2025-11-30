---
description: Ajudar a criar uma Pull Request bem descrita e alinhada ao workflow Bifrost
argument-hint: [titulo-da-pr]
---

# /create-pull-request — Criar PR estruturada (Bifrost / Go)

Use este comando quando a feature/bugfix já foi implementada e commita, e o desenvolvedor quer abrir uma PR.

Se `$ARGUMENTS` não estiver vazio, trate-o como sugestão de título de PR. Caso contrário, derive um título conciso
a partir do contexto da mudança (tipo + escopo + ação).

## Objetivo

1. Verificar se o branch está pronto para PR (testes, cobertura, segurança básica).
2. Construir um **título** e uma **descrição** de PR claros.
3. Listar pontos de atenção que revisores devem checar.

## Estrutura sugerida da descrição

- **Contexto**
- **O que foi feito**
- **Impacto em APIs** (REST/gRPC/eventos)
- **Impacto em banco de dados** (se houver)
- **Testes realizados**
- **Observabilidade** (métricas, logs, traces)
- **Riscos / pontos de atenção**
- **Issues/tickets relacionados**

Conecte naturalmente este comando com `/analyze-pr` e `/code-review`, sugerindo que sejam usados para uma análise mais profunda.
