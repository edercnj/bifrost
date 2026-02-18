# SVA-000: Svalinn Foundation (PKI & Identity)

**Status:** Draft
**Owner:** Security Team
**Tech Stack:** Java 21, Quarkus, Vault (optional), PostgreSQL

## Descrição

Fundação do módulo Svalinn, responsável pela gestão de identidade (PKI), emissão de certificados mTLS e gerenciamento de segredos para toda a plataforma Bifrost.

## Escopo

- Setup inicial do projeto Quarkus.
- Implementação da CA Root e Intermediária (software-based ou via Vault).
- API de assinatura de CSR (Certificate Signing Request).
- API de gestão de perfis de certificados (TTL, Key Usage).
- Integração com banco de dados para auditoria de emissões.

## Stories

- [ ] STORY-001: Scaffolding Inicial + Health Check
- [ ] STORY-002: Implementação do Domínio de Certificados (X.509)
- [ ] STORY-003: API de Assinatura de CSR (SignCsr)
- [ ] STORY-004: Persistência de Certificados Emitidos (PostgreSQL)
- [ ] STORY-005: Integração com Container Test (Testcontainers)
- [ ] STORY-006: Pipeline de Build Nativo
