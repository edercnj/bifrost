# HEI-000: Heimdall Foundation (Discovery & Topology)

**Status:** Draft
**Owner:** Platform Team
**Tech Stack:** Java 21, Quarkus, S3/MinIO

## Descrição

Fundação do sistema de descoberta de serviços e geração de mapas de topologia seguros.

## Escopo

- Ingestão de estado dos Stamps (via RabbitMQ/API).
- Geração de Mapas Estáticos (JSON).
- Assinatura Digital dos Mapas.
- Publicação em Object Storage.

## Stories

- [ ] STORY-001: Scaffolding + Armazenamento de Topologia (DB)
- [ ] STORY-002: API de Registro de Stamp (Ingestão)
- [ ] STORY-003: Engine de Geração de Mapas (Map Builder)
- [ ] STORY-004: Assinatura JWS dos Mapas
- [ ] STORY-005: Adapter de Publicação S3/MinIO
- [ ] STORY-006: Scheduler de Regeneração de Mapas
