---
description: Guiar implementação ponta a ponta de uma feature em Go no ecossistema Bifrost
argument-hint: [feature-id] [titulo-curto]
---

# /implement-feature — Implementar feature ponta a ponta (Bifrost)

Use este comando para conduzir a implementação completa de uma feature: design, código Go,
dados, testes, segurança, observabilidade, infraestrutura e preparação para PR.

- Trate `$1` como **feature-id** quando presente (ex.: `PAY-1234`)
- Trate `$2` como **type** quando presente (ex.: `feature`)
- Trate o restante de `$ARGUMENTS` como título/resumo da feature.

Se algum desses elementos estiver ausente, peça explicitamente ao usuário.

## Objetivo

1. Refino do requisito de negócio e critérios de aceite.
2. Propor design alinhado à arquitetura Bifrost (DDD, Hexagonal, CQRS).
3. Detalhar os passos de implementação (pastas/arquivos Go, APIs, eventos, DB).
4. Definir testes e observabilidade mínimos.
5. Conectar naturalmente com `/commit-code`
6. Conectar naturalmente com `/push-branch`
7. Conectar naturalmente com `/create-pull-request` ao final.

## Orquestração sugerida

- `architect-bifrost`: desenho de alto nível (serviços envolvidos, APIs, eventos, dados).
- `backend-go-bifrost`: definição de domínio, casos de uso, handlers e adapters.
- `database-bifrost`: quando houver impacto em schema/queries.
- `tests-bifrost`: estratégia de testes para a feature.
- `security-bifrost`: requisitos de segurança (authz, validações, dados sensíveis).
- `observability-bifrost`: spans, métricas e logs necessários.
- `devops-bifrost`: ajustes em Helm/Terraform/CI/CD quando aplicável.

Entregue um **plano passo a passo**, com sugestões de nomes de pacotes, structs, funções, arquivos,
testes e pontos de observabilidade.
