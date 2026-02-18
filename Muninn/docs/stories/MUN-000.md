# MUN-000: Muninn Foundation (Edge SDK)

**Status:** Draft
**Owner:** Edge Team
**Tech Stack:** Java 21, Quarkus (Native), SQLite (optional)

## Descrição

Fundação do SDK de Borda (POS/Gateway). Focado em performance, resiliência e operação offline.

## Escopo

- Core SDK (ISO Parsing, Criptografia).
- Client-Side Load Balancing (CSLB).
- Cache Local de Topologia.
- Store & Forward (SAF).

## Stories

- [ ] STORY-001: Scaffolding (Quarkus Native focus)
- [ ] STORY-002: ISO 8583 Parser Integration
- [ ] STORY-003: Download e Validação de Mapa (JWS)
- [ ] STORY-004: Lógica de Seleção de Célula (CSLB)
- [ ] STORY-005: Client HTTP Resiliente (Retries/CircuitBreaker)
- [ ] STORY-006: SAF Queue (Disk-based fallback)
- [ ] STORY-007: Interface de Telemetria de Borda
