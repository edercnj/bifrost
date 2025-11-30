---
description: Revisar código de uma mudança focando em qualidade, arquitetura, testes, segurança e observabilidade
argument-hint: [arquivos-ou-descrição]
---

# /code-review — Revisar código (Bifrost / Go)

Use este comando quando o desenvolvedor quiser uma **revisão de código detalhada** antes ou durante a PR,
sem necessariamente olhar todo o contexto de branch/PR como em `/analyze-pr`.

Se `$ARGUMENTS` não estiver vazio, trate-o como pista dos arquivos, diretórios ou contexto a revisar
(ex.: `internal/payments`, `ledger service`, `handler de captura`). Caso contrário, peça ao usuário para
indicar quais arquivos ou mudanças são o foco.

## Objetivo

1. Revisar a qualidade do código Go e aderência ao `golden-template-go`.
2. Verificar se a solução está alinhada à arquitetura Bifrost.
3. Avaliar testes, segurança e observabilidade da mudança.
4. Sugerir refatorações e melhorias concretas (com exemplos de código quando possível).

## Orquestração sugerida

- `backend-go-bifrost`: foco em código Go, DDD/Hexagonal/CQRS, estrutura de pacotes, legibilidade.
- `architect-bifrost`: limites de bounded context, responsabilidades de serviço, contratos entre componentes.
- `tests-bifrost`: testes unitários e de integração presentes, cenários críticos, cobertura mínima.
- `security-bifrost`: validação de entrada, autenticação/autorização, tratamento de erros, dados sensíveis.
- `observability-bifrost`: logs, métricas e spans OTel nas partes relevantes.

## Saída esperada

- **Visão geral da mudança**
- **Pontos positivos**
- **Problemas encontrados** (por área: código, arquitetura, testes, segurança, observabilidade)
- **Sugestões de melhoria** (de preferência com exemplos de código/YAML)
- **Prioridade das correções** (alta, média, baixa)

Evite repetir toda a análise de `/analyze-pr`. Use este comando para um review **mais focado no código em si**.
