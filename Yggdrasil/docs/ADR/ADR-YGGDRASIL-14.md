---
id: ADR-YGGDRASIL-14
title: Adoção de Rust para o Core Node (Consenso e Topologia)
status: **Deprecated** (Superseded by ADR-YGGDRASIL-19)
date: 2025-11-28
deciders: ["Bifrost Data Team", "Platform Engineering"]
superseded_by: ADR-YGGDRASIL-19

## Notas de Depreciação

> **Status:** Este ADR foi abandonado em favor da unificação do stack em Go (ADR-19). A arquitetura "Blockchain p2p" foi substituída por "Data Mesh on K8s".
---

## Contexto

O Core Node do Yggdrasil é responsável por tarefas críticas de baixo nível:

- Executar o algoritmo de consenso (CPU-bound).
- Gerenciar conexões P2P massivas (I/O-bound).
- Manter o Ledger imutável com integridade criptográfica.

Linguagens com Garbage Collection (Go, Java) introduzem pausas imprevisíveis que podem afetar a latência de propagação de blocos e a estabilidade do consenso em alta carga.

## Decisão

Adotar **Rust** como linguagem para o desenvolvimento do Core Node.

- **Memory Safety sem GC:** Garante performance previsível e elimina "Stop-the-World" pauses.
- **Sistema de Tipos:** Previne classes inteiras de bugs de concorrência (Data Races) em tempo de compilação.
- **Ecossistema:** Acesso a bibliotecas de alta performance para criptografia (BLS, Ed25519), networking (libp2p) e storage (RocksDB bindings).

## Consequências

### Positivas

- **Performance Determinística:** Latência de cauda (P99) extremamente baixa.
- **Segurança:** Redução drástica de vulnerabilidades de memória (Buffer Overflows).
- **Eficiência:** Menor consumo de recursos (CPU/RAM) comparado a runtimes gerenciados.

### Negativas

- **Curva de Aprendizado:** Rust possui uma curva de entrada mais íngreme que Go ou Java.
- **Tempo de Compilação:** Builds são mais lentos devido à análise estática complexa.

## Alternativas Consideradas

- **C++:** Performance similar, mas sem as garantias de segurança de memória do Rust.
- **Go:** Excelente para o Sidecar (I/O bound), mas o GC poderia interferir no loop de consenso crítico.

## Referências

- The Rust Programming Language.
- Performance benchmarks de Blockchain Nodes (ex: Solana, Polkadot).
