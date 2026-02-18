# MIM-000: Mimir Foundation (Protocol Parameters)

**Status:** Draft
**Owner:** Core Banking Team
**Tech Stack:** Java 21, Quarkus, Redis

## Descrição

Fundação do servidor de parâmetros de protocolo. Serve tabelas de BIN, configurações EMV e regras de validação criptográfica.

## Escopo

- Carga de tabelas de bandeiras (Visa/Master).
- API de consulta de BIN (alta performance).
- Gestão de chaves de criptografia (HSM interface).

## Stories

- [ ] STORY-001: Scaffolding + Redis Cache
- [ ] STORY-002: Importador de Tabelas BIN (CSV/XML)
- [ ] STORY-003: API de Consulta de BIN (gRPC + REST)
- [ ] STORY-004: Gestão de Tags EMV
- [ ] STORY-005: Interface HSM (Simulador)
