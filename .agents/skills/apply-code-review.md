---
description: Aplicar correções baseadas nas recomendações do Code Review
argument-hint: [recomendações-ou-arquivo]
---

# /apply-code-review — Aplicar correções de Code Review (Bifrost)

Use este comando quando receber o feedback de um `/code-review` ou recomendações manuais
e precisar aplicar as correções no código.

- Se `$ARGUMENTS` for um caminho de arquivo, leia as recomendações desse arquivo.
- Se `$ARGUMENTS` for texto, trate-o como as recomendações a serem aplicadas.

## Objetivo

1.  Interpretar as recomendações de melhoria (qualidade, arquitetura, testes, segurança, observabilidade).
2.  Aplicar as alterações necessárias nos arquivos correspondentes.
3.  Garantir que as alterações não quebrem a compilação ou testes existentes.
4.  Manter o estilo e padrões do projeto (`golden-template-go`).

## Orquestração sugerida

- `backend-go-bifrost`: para refatorações de código, lógica de domínio e estrutura.
- `tests-bifrost`: para adicionar ou corrigir testes sugeridos.
- `security-bifrost`: para aplicar correções de segurança.
- `observability-bifrost`: para adicionar logs, métricas ou spans faltantes.

## Saída esperada

- Lista de arquivos modificados.
- Resumo das alterações aplicadas para cada recomendação.
- Observações sobre quaisquer recomendações que não puderam ser aplicadas automaticamente e requerem intervenção manual.
