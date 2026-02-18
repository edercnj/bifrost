# BRK-000: Brokkr Foundation (Local Manager - Go)

**Status:** Draft
**Owner:** Platform Team
**Tech Stack:** Go 1.22, Helm Controller, Yugabyte Operator

## Descrição

Fundação do Operador Local que vive dentro de cada Stamp. O Brokkr materializa as Cells lógicas, criando Namespaces, Deployments e Bancos de Dados locais.

## Escopo

- Setup do projeto Go.
- CRD `Cell`.
- Integração com Helm (para deploy dos apps Java).
- Gestão de Schema do YugabyteDB Local.

## Stories

- [ ] STORY-001: Scaffolding (Kubebuilder init)
- [ ] STORY-002: CRD Cell Definition
- [ ] STORY-003: Namespace & Quota Provisioner
- [ ] STORY-004: Yugabyte DB/User Provisioner (Go util)
- [ ] STORY-005: Helm Release Controller
- [ ] STORY-006: Ingress Rule Generator
