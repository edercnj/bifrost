---
id: ADR-BIFROST-11
title: Estratégia de Cache em Camadas (L1 Ristretto, L2 Dragonfly)
status: Accepted
date: 2025-11-25
updated: 2025-11-28
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Pagamentos exigem latência baixa e previsível, e o acesso direto ao banco distribuído para cada leitura aumenta tanto latência quanto custo. Por outro lado, caches inconsistentes podem gerar problemas graves (ex.: exibir saldo errado).

O Bifrost precisa equilibrar **read-your-own-writes** com **escala de leitura**.

## Decisão

Adotar uma estratégia de cache em camadas:

- **L1 Cache (In-Process):** Ristretto em memória, dentro do **Yggdrasil Sidecar**, com semântica de **Read-Your-Own-Writes** — o Sidecar atualiza o cache imediatamente ao gravar no Journal.
- **L2 Cache (Distributed):** Dragonfly v1.x (substituindo Redis) compartilhado por célula/região para _views_ de leitura de maior volume e menor criticidade temporal. Dragonfly oferece melhor performance (multi-threaded) e compatibilidade com protocolo Redis.

## Consequências

### Positivas

- Leitura ultra-rápida (RAM local) para fluxos imediatamente após a escrita.
- Alívio da pressão de leitura no banco distribuído.
- Possibilidade de invalidação/refresh coordenado nas projeções.
- Performance superior com Dragonfly (multi-threaded vs single-threaded Redis).

### Negativas

- Aumenta a complexidade de coerência entre L1, L2 e o banco de origem.
- Necessita monitorar taxas de _cache hit/miss_ e impactos em latência.

## Alternativas Consideradas

- **Sem L2 cache (banco + L1 apenas):** mais simples, porém pode não escalar para leituras analíticas e de dashboards.
- **Cache único distribuído (sem L1 local):** perderia a semântica forte de read-your-own-writes próxima ao processo.
- **Redis em vez de Dragonfly:** Dragonfly foi escolhido por melhor performance (aproveitamento de múltiplos cores) mantendo compatibilidade de protocolo.

## Referências

- Padrões de Cache L1/L2 em sistemas de baixa latência.
- Documentação Dragonfly: https://www.dragonflydb.io/
- Ristretto (Go high-performance cache): https://github.com/dgraph-io/ristretto
