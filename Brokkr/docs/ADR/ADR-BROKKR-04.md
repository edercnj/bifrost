---
id: ADR-BROKKR-04
title: Estratégia de Mitose Baseada em Métricas Prometheus e Thresholds Declarativos
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Para decidir quando criar uma nova UBC (Mitose), o Brokkr precisa de sinais confiáveis de saturação. Métricas típicas incluem:

- TPS (Transactions Per Second).
- Uso de CPU/RAM.
- Janelas de tempo para estabilização (evitar reagir a picos transitórios). fileciteturn4file0L47-L81

A decisão poderia ser codificada diretamente no Brokkr ou descrita de forma declarativa em recursos de configuração.

## Decisão

- Utilizar **Prometheus** como fonte de métricas.
- Definir regras de gatilho via CRDs (ex.: `CellAutoscaler`), incluindo:
  - Thresholds (ex.: `UBC-01 > 85% de capacidade` por `30s`).
  - Políticas de _scale-up_ (ex.: 1 célula de cada vez).
  - Limites de Stamp. fileciteturn4file0L47-L81
- O loop de decisão do Brokkr executa consultas periódicas no Prometheus, e, ao exceder os thresholds, dispara o processo de Mitose.

## Consequências

### Positivas

- Comportamento de scale-out é declarativo, versionável e auditável (YAML).
- Ajustes de thresholds não exigem redeploy do Brokkr, apenas atualização de CRDs.
- Reuso da stack de métricas já padronizada na plataforma.

### Negativas

- Latência entre coleta de métricas, avaliação e ação (janela de 10s/30s) pode atrasar a reação em picos abruptos.
- Depende da saúde da cadeia de métricas (Prometheus, exporters) para decisões de escala corretas.

## Alternativas Consideradas

- **Métricas internas diretas (sem Prometheus):** tornaria o Brokkr responsável por coleta e agregação, duplicando responsabilidades.
- **Decisões de escala manuais:** inviáveis diante do dinamismo do tráfego e do objetivo de auto-gerenciamento.

## Referências

- Prometheus — Querying e práticas de auto-scaling baseado em métricas.
- Kubernetes HPA / KEDA — referências de design para auto-scaling orientado a métricas.
