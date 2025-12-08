---
description: Ajudar a preparar e realizar um commit bem estruturado, validando código, testes e segurança
argument-hint: [mensagem-de-commit]
---

# /commit-code — Preparar e realizar commit (Bifrost / Go)

Use este comando quando o desenvolvedor estiver pronto para commitar alterações locais.

Se `$ARGUMENTS` não estiver vazio, trate-o como rascunho de mensagem de commit (ex. `feat(payments): adiciona captura parcial`).
Caso contrário, ajude a construir a mensagem a partir do contexto da mudança.

## Objetivo

1. Validar rapidamente o estado do código (lint, testes, segurança básica).
2. Garantir que a mudança é coerente, pequena o suficiente e focada.
3. Sugerir uma mensagem de commit no padrão definido (ex.: Conventional Commits).
4. Destacar qualquer ponto que deveria bloquear o commit.

## Orquestração sugerida

- `backend-go-bifrost`: revisar se há problemas gritantes de qualidade/legibilidade antes do commit.
- `tests-bifrost`: checar se existem testes para a lógica crítica alterada.
- `security-bifrost`: verificar se há indícios de dados sensíveis logados ou secrets acidentalmente expostos.

## Passos recomendados

1. Perguntar ao usuário quais comandos já rodou (`go test ./...`, `golangci-lint`, etc.).
2. Se necessário, sugerir rodar testes e linters locais.
3. Avaliar rapidamente a coerência da mudança (arquivos alterados x objetivo).
4. Gerar uma **mensagem de commit** com:
   - tipo (feat, fix, refactor, chore, etc.),
   - escopo (serviço/bounded context),
   - descrição curta e clara.

Entregue um pequeno checklist e a mensagem de commit final sugerida.
