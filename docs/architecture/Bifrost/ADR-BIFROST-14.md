---
id: ADR-BIFROST-14
title: Stack de Observabilidade com OpenTelemetry e Prometheus
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Uma plataforma global de pagamentos com múltiplas células, Stamps e clouds precisa de observabilidade padronizada, independente de fornecedor, para:

- Medir latência ponta‑a‑ponta.
- Correlacionar eventos entre componentes (SDK, Huginn, Sidecar, banco, conectores).
- Alimentar decisões automáticas de Brokkr e Sindri com métricas consistentes. fileciteturn3file0L69-L86

## Decisão

Adotar uma stack de observabilidade baseada em:

- **OpenTelemetry:** como padrão para _tracing_ distribuído e métricas em código.
- **Prometheus:** como backend primário de métricas, com eventual _federation_ para visão global. fileciteturn3file0L69-L86

## Consequências

### Positivas

- Solução vendor‑neutral, alinhada com padrões CNCF.
- Facilita integração com diversas ferramentas de visualização (Grafana, etc.).
- Permite instrumentação uniforme de componentes escritos em diferentes linguagens.

### Negativas

- Introduz overhead operacional (pipelines de export, scraping, retenção de métricas).
- Requer disciplina de instrumentação em todos os times e componentes.

## Alternativas Consideradas

- **Soluções proprietárias de APM isoladas por cloud:** descartadas por dificultar visão unificada multi‑cloud.
- **Logs apenas, sem métricas/traces estruturados:** insuficiente para diagnosticar problemas de latência de forma rápida em sistemas distribuídos.

## Referências

- OpenTelemetry — especificação e SDKs oficiais.
- Prometheus — documentação oficial e práticas de _service level objectives_ (SLOs).
