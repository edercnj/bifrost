# SIN-000: Sindri Foundation (Global Provisioner - Go)

**Status:** Draft
**Owner:** Platform Team
**Tech Stack:** Go 1.22, Crossplane, YugabyteDB Global, MinIO

## Descrição

Fundação do Orquestrador Global de Infraestrutura. O Sindri cria Stamps físicos (K8s + DB + Rede) via Crossplane quando a capacidade regional se esgota.

## Escopo

- Setup do projeto Go (Operator SDK / Kubebuilder).
- CRD `Stamp`.
- Integração com Crossplane (Compositions).
- Lógica de "The Forge" (Provisionamento).

## Stories

- [ ] STORY-001: Scaffolding (Kubebuilder init)
- [ ] STORY-002: CRD Stamp Definition (v1alpha1)
- [ ] STORY-003: Integração Client YugabyteDB Global (Go driver)
- [ ] STORY-004: Crossplane Composition (AWS VPC+EKS)
- [ ] STORY-005: Controller Logic: Reconcile Stamp (Create/Delete)
- [ ] STORY-006: Metrics Exporter (Prometheus)
