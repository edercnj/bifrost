# FOR-000: Forseti Foundation (Settlement Engine)

**Status:** Draft
**Owner:** Financial Core Team
**Tech Stack:** Java 21, Quarkus, RabbitMQ, YugabyteDB

## Descrição

Fundação do motor de liquidação financeira. Processa transações aprovadas para gerar agendas de recebíveis e pagamentos aos lojistas.

## Escopo

- Consumo de eventos de transação (RabbitMQ).
- Motor de cálculo de taxas (MDR) e prazos.
- Persistência de Agenda Financeira.
- API de Extrato.

## Stories

- [ ] STORY-001: Scaffolding + RabbitMQ Consumer
- [ ] STORY-002: Modelo de Dados (Settlement/Agenda)
- [ ] STORY-003: Motor de Cálculo de MDR (Strategy Pattern)
- [ ] STORY-004: Processador de Batch (Quarkus Scheduler)
- [ ] STORY-005: API de Extrato (Query)
- [ ] STORY-006: Integração CIP/SLC (Mock inicial)
