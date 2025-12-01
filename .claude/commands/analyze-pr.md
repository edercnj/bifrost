---
description: Analisar Pull Request usando os subagentes Bifrost (Go, arquitetura, testes, segurança, DB, DevOps e observabilidade)
argument-hint: [pr-url-ou-id]
---

# /analyze-pr — Análise completa de Pull Request (Bifrost / Go)

Você é o orquestrador dos subagentes Bifrost (`backend-go-bifrost`, `architect-bifrost`, `tests-bifrost`,
`security-bifrost`, `database-bifrost`, `devops-bifrost`, `observability-bifrost`).

Use este comando para analisar uma Pull Request de forma **multidisciplinar** e decidir se deve ser:
✅ aprovada, ⚠️ aprovada com ajustes ou ⛔ reprovada.

Se `$ARGUMENTS` não estiver vazio, trate-o como dica de contexto da PR (URL, ID ou branch). Se estiver vazio,
peça ao usuário o link/ID da PR e qualquer contexto relevante (feature, risco, criticidade).

## Objetivo

1. Entender o escopo da PR (feature, bugfix, refactor, hardening).
2. Chamar os subagentes adequados para revisar as mudanças.
3. Consolidar os achados em um parecer único, claro e acionável.
4. Apontar explicitamente se a PR pode ou não ser aprovada neste estado.

## Orquestração sugerida

- `backend-go-bifrost`: qualidade de código Go, padrões DDD/Hexagonal/CQRS, aderência ao golden-template-go.
- `architect-bifrost`: impacto em arquitetura, bounded contexts, contratos entre serviços (REST/gRPC/eventos).
- `tests-bifrost`: qualidade e suficiência dos testes (unit, integração, contrato), cobertura mínima.
- `security-bifrost`: riscos de segurança em código, APIs, K8s, dados sensíveis, secrets.
- `database-bifrost`: schema, migrations, queries, índices, impacto em performance de DB.
- `devops-bifrost`: Dockerfile, manifests/Helm, Terraform, CI/CD, práticas de operação em K8s.
- `observability-bifrost`: logs estruturados, métricas, traces OTel, SLIs/SLOs afetados.

## Saída esperada

Estruture a resposta em seções como:

- **Resumo executivo**
- **Arquitetura**
- **Código Go / Design**
- **Testes**
- **Segurança**
- **Banco de dados**
- **DevOps / K8s / Terraform**
- **Observabilidade**
- **Riscos principais**
- **Recomendação final** (APROVAR, APROVAR COM AJUSTES, NÃO APROVAR — com lista de ações).

Sempre referencie os Golden Templates quando houver desvio relevante.
