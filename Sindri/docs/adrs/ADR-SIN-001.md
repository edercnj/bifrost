# ADR-SIN-001: Crossplane como motor de IaC no Sindri

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering

## Contexto

O `Sindri` precisa provisionar infraestrutura em múltiplas nuvens (AWS, Azure, GCP). Usar Terraform diretamente via execução de binário (CLI) dentro do controller é frágil, difícil de gerenciar estado e não é Kubernetes-native.

## Decisão

Adotamos **Crossplane** como o motor de Infraestrutura como Código.

- O `Sindri Controller` (Go) cria recursos Kubernetes (CRs) do Crossplane (ex: `XCluster`, `XNetwork`).
- O Crossplane reconcilia esses recursos com a Cloud API.
- Compositions (XRDs) definem a "receita" do Stamp (VPC + EKS + Yugabyte).

## Consequências

- **K8s Native:** Tudo é um objeto Kubernetes. Podemos usar `kubectl` para ver o estado da infra.
- **Drift Detection:** Crossplane corrige automaticamente se alguém mexer no console da AWS.
- **Abstração:** O Sindri não precisa saber detalhes de API da AWS, apenas criar um `CompositeResource`.

## Referências

- crossplane.io
