---
description: Validar se uma feature está pronta para deployment seguro (infra, K8s, CI/CD, segurança, observabilidade)
argument-hint: [feature-id] [ambiente]
---

# /validate-deployment — Validar prontidão de deployment (Bifrost)

Use este comando para confirmar se uma feature pode ser implantada com segurança em _staging_ ou _produção_.

- Trate `$1` como **Feature ID** (ex.: `PAY-1234`)
- Trate `$2` como **ambiente alvo** (`staging`, `production`)
- Se `$ARGUMENTS` estiver vazio, peça:
  - ID da feature
  - Serviço alvo
  - Ambiente desejado
  - Lista de artefatos relevantes (Dockerfile, manifests, Helm, Terraform)

---

## Objetivo

1. Validar prontidão de deployment considerando:

   - infraestrutura,
   - containers,
   - Kubernetes,
   - segurança,
   - observabilidade,
   - CI/CD,
   - rollback,
   - práticas operacionais.

2. Produzir um relatório final com:
   - blockers,
   - warnings,
   - recomendações,
   - grau de confiança para deploy seguro.

---

## Orquestração sugerida

Use estes subagentes:

- `devops-bifrost`
  - Valida Dockerfile, imagem, manifests, Helm, Terraform, CI/CD, health checks, HPA.
- `security-bifrost`
  - Secrets, TLS, RBAC, NetworkPolicy, exposure de dados sensíveis.
- `observability-bifrost`
  - Métricas, logs estruturados, traces, ServiceMonitor, SLIs/SLOs.
- `backend-go-bifrost` _(quando houver dúvidas de lógica que impactem deploy)_
- `architect-bifrost` _(caso deployment altere fluxos críticos ou integração entre serviços)_

---

## Estrutura da resposta

Responda sempre nestas seções:

### **1. Checklist de Validação**

Exemplo (ajustado conforme análise real):
