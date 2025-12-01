---
description: Validar se uma feature está pronta para deployment seguro (infra, K8s, CI/CD, segurança, observabilidade)
---

# /deploy-feature — Deploy de feature (Bifrost)

Use este comando para realizar o deploy de uma feature no ambiente localstack.

## Objetivo

1. Fazer deploy da feature no ambiente localstack.

2. Produzir um relatório final com:
   - blockers,
   - warnings,
   - recomendações,
   - grau de confiança para deploy seguro.

## Orquestração sugerida

Use estes subagentes:

- `devops-bifrost`
  - Valida Dockerfile, imagem, manifests, Helm, Terraform, CI/CD, health checks, HPA, executa deploy.

## Estrutura da resposta

Responda sempre nestas seções:

### **1. Checklist de Validação**

- [ ] Dockerfile válido
- [ ] Imagem Docker construída
- [ ] Manifests Kubernetes validados
- [ ] CI/CD pipeline configurado
- [ ] Health checks implementados
- [ ] HPA configurado
- [ ] Deploy executado
