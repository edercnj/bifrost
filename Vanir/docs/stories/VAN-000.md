# VAN-000: Vanir Foundation (Master Data)

**Status:** Draft
**Owner:** Core Banking Team
**Tech Stack:** Java 21, Quarkus, PostgreSQL, Kogito (Drools)

## Descrição

Fundação do sistema de dados mestres (Merchants, Terminals, Acquirers) e regras de roteamento (Placement).

## Escopo

- CRUD de Entidades Core (Merchant, Terminal).
- Engine de Regras de Placement (Kogito).
- API REST para gestão e consulta.

## Stories

- [ ] STORY-001: Scaffolding + Entidades JPA Base
- [ ] STORY-002: API de Merchants (CRUD)
- [ ] STORY-003: API de Terminals (CRUD)
- [ ] STORY-004: Motor de Regras de Placement (Kogito Setup)
- [ ] STORY-005: Regra DRL: Geo-Placement
- [ ] STORY-006: Carga Inicial de Dados (Flyway)
- [ ] STORY-007: Eventos de Mudança de Estado (RabbitMQ)
