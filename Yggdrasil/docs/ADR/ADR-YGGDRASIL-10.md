---
id: ADR-YGGDRASIL-10
title: Modelo CP/AP com Topologia Global Forte e Cópias Locais Assíncronas
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Heimdall Team" ]
---

## Contexto

A topologia (onde está cada tenant/merchant) é um metadado global crítico:

- Deve evitar *split-brain* (dois Stamps achando que são donos do mesmo tenant).
- Precisa estar disponível localmente para que o Sidecar não dependa de latência WAN a cada consulta.

O Yggdrasil define um modelo híbrido **CP/AP**:

- Cluster Global Stretched (CP forte) para escrita/consistência da topologia.
- Cópias locais por Stamp via CDC/xCluster (AP) para leitura rápida pelos Sidecars. fileciteturn11file0

## Decisão

Definir o seguinte modelo:

- **Global Layer (CP):**
  - Cluster YugabyteDB Global com consenso síncrono entre 3 regiões.
  - Sindri e Heimdall escrevem e leem nesse cluster para decisões de topologia.

- **Local Layer (AP):**
  - Cada Stamp possui um cluster local (ou schema) com cópia das tabelas de topologia relevantes.
  - Replicação de Global → Local é feita via CDC/xCluster assíncrono.
  - Os Sidecars leem a topologia **somente do cluster local**, com latência < 1ms.

## Consequências

### Positivas

- Garante que as decisões de topologia sejam coerentes globalmente (sem split-brain).
- Evita que o Sidecar dependa da WAN para rotas de dados, mantendo o caminho crítico de transações rápido.
- Se o cluster global falhar, o Data Plane ainda pode operar com o último snapshot local.

### Negativas

- Pequenas janelas de inconsistência possíveis entre Global e Local, até a replicação completar.
- Exige monitoramento do lag de replicação e planos de mitigação em caso de divergências.

## Alternativas Consideradas

- **Usar apenas cluster global para tudo (CP total)**: consistente, porém com latência elevada e dependência forte de WAN.
- **Ter topologias totalmente independentes por Stamp (AP total)**: maior risco de conflito e split-brain.

## Referências

- Teorema CAP e trade-offs entre CP e AP.
- Padrões de replicação Global→Local com bancos distribuídos e CDC.
