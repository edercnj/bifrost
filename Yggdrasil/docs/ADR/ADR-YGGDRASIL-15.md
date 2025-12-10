---
id: ADR-YGGDRASIL-15
title: Uso de RocksDB como Storage Engine Embutido
status: **Deprecated**
date: 2025-11-28
deciders: ["Bifrost Data Team"]

## Notas de Depreciação

> **Status:** Este ADR foi abandonado. O Yggdrasil agora utiliza **YugabyteDB** (ADR-02) como store persistente e Redis/Dragonfly para cache. Storage embutido não é mais parte da arquitetura.
---

## Contexto

O Core Node precisa persistir o Ledger (blocos e transações) e o Estado Global (Merkle Patricia Trie) de forma eficiente.
Requisitos:

- Alta taxa de escrita (Write-Intensive) para novos blocos.
- Leituras rápidas de chaves (Key-Value) para verificação de estado.
- Embeddable: Não deve exigir um processo de banco de dados separado.

## Decisão

Utilizar **RocksDB** como engine de armazenamento local embutido.

- **LSM-Tree:** Estrutura Log-Structured Merge-Tree otimizada para escritas sequenciais e aleatórias rápidas.
- **Maturidade:** Amplamente testado em produção (Facebook, LinkedIn, Blockchains diversos).
- **Flexibilidade:** Permite tuning fino de compactação, filtros Bloom e cache.

## Consequências

### Positivas

- **Performance:** Throughput de escrita e leitura excepcional em SSDs NVMe.
- **Simplicidade Operacional:** Linkado estaticamente ao binário do Core Node, sem dependências externas.
- **Snapshots:** Suporte eficiente a snapshots consistentes para backup e sync.

### Negativas

- **Tuning Complexo:** A configuração padrão nem sempre é ideal; exige ajuste fino de parâmetros.
- **Amplificação de Escrita:** O processo de compactação pode consumir I/O e CPU significativos se não controlado.

## Alternativas Consideradas

- **LevelDB:** Predecessor do RocksDB, menos otimizado para hardware moderno multicore.
- **LMDB:** Baseado em B-Tree/Mmap, excelente para leitura mas pior para escrita aleatória massiva.

## Referências

- RocksDB Architecture Guide.
- Log-Structured Merge-Trees.
