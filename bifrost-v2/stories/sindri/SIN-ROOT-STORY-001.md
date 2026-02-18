# STORY-001: Sindri Scaffolding (Go)

**Epico:** SIN-000
**Status:** Ready to Implement
**Estimativa:** 3 pts

## Descrição

Inicializar o projeto Sindri como um Operador Kubernetes usando Kubebuilder / Operator SDK.

## Acceptance Criteria

- [ ] Projeto inicializado com `kubebuilder init --domain bifrost.io --repo github.com/bifrost/sindri`.
- [ ] API v1alpha1 criada (sem campos ainda).
- [ ] Makefile funcional (build, test, docker-build).
- [ ] Imagem Docker baseada em `distroless`.
- [ ] Linter (golangci-lint) configurado.
