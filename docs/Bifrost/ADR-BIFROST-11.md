---
id: ADR-BIFROST-11
title: Estratégia de Cache em Camadas (L1 em Sidecar, L2 Redis)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Pagamentos exigem latência baixa e previsível, e o acesso direto ao banco distribuído para cada leitura aumenta tanto latência quanto custo. Por outro lado, caches inconsistentes podem gerar problemas graves (ex.: exibir saldo errado).

O Bifrost precisa equilibrar **read‑your‑own‑writes** com **escala de leitura**.

## Decisão

Adotar uma estratégia de cache em camadas:

- **L1 Cache:** em memória, dentro do **Yggdrasil Sidecar**, com semântica de **Read‑Your‑Own‑Writes** — o Sidecar atualiza o cache imediatamente ao gravar no Journal. fileciteturn3file0L93-L122
- **L2 Cache:** Redis Cluster compartilhado por célula/região para _views_ de leitura de maior volume e menor criticidade temporal. fileciteturn3file0L69-L86

## Consequências

### Positivas

- Leitura ultra‑rápida (RAM local) para fluxos imediatamente após a escrita.
- Alívio da pressão de leitura no banco distribuído.
- Possibilidade de invalidação/refresh coordenado nas projeções.

### Negativas

- Aumenta a complexidade de coerência entre L1, L2 e o banco de origem.
- Necessita monitorar taxas de _cache hit/miss_ e impactos em latência.

## Alternativas Consideradas

- **Sem L2 cache (banco + L1 apenas):** mais simples, porém pode não escalar para leituras analíticas e de dashboards.
- **Cache único distribuído (sem L1 local):** perderia a semântica forte de read‑your‑own‑writes próxima ao processo.

## Referências

- Padrões de Cache L1/L2 em sistemas de baixa latência.
- Documentação Redis Cluster.
