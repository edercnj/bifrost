---
description: Ajudar a criar uma Pull Request usando GitHub CLI (gh) com título e descrição alinhadas ao workflow Bifrost
argument-hint: [titulo-da-pr]
---

# /create-pull-request — Criar PR estruturada via GitHub CLI (Bifrost / Go)

Use este comando quando a feature/bugfix já foi implementada, commitada e enviada, e o desenvolvedor deseja abrir uma PR utilizando o GitHub CLI (`gh`).

Se `$ARGUMENTS` não estiver vazio, trate-o como sugestão de **título da PR**.  
Caso contrário, derive automaticamente um título conciso
a partir do contexto da mudança (tipo + escopo + ação).

## Objetivo

1. Verificar se o branch atual está pronto para PR (testes, cobertura mínima, validações básicas de segurança).
2. Construir um **título** e uma **descrição** de PR claros.
3. Criar a Pull Request usando o GitHub CLI (`gh pr create`).

## Estrutura sugerida da descrição

- **Contexto**
- **O que foi feito**
- **Impacto em APIs** (REST/gRPC/eventos)
- **Impacto em banco de dados** (se houver)
- **Testes realizados**
- **Observabilidade** (métricas, logs, traces)
- **Riscos / pontos de atenção**
- **Issues/tickets relacionados**

## Comando GitHub CLI sugerido

Após montar título e descrição, o comando a ser executado é:

```bash
gh pr create \
  --title "<titulo-gerado-ou-fornecido>" \
  --body "<descricao-estruturada>" \
  --fill
```
