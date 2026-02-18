# STORY-001: Svalinn Scaffolding

**Epico:** SVA-000
**Status:** Ready to Implement
**Estimativa:** 2 pts

## Descrição

Criar a estrutura inicial do projeto Svalinn usando Quarkus e configurar o pipeline de CI/CD básico.

## Acceptance Criteria

- [ ] Projeto criado com Quarkus CLI (extensions: grpc, resteasy-reactive, jackson, hibernate-orm-panache, jdbc-postgresql, smallrye-health, smallrye-metrics).
- [ ] Estrutura de pacotes seguindo a Regra 05 (Hexagonal/Ports & Adapters).
- [ ] Dockerfile.jvm e Dockerfile.native funcionais.
- [ ] Endpoint `/q/health` retornando UP.
- [ ] Teste de integração básico (Echo) passando.
