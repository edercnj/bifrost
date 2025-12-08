---
id: ADR-YGGDRASIL-19
title: Adoção de Go para o Core Node (Unificação de Stack)
status: Accepted
date: 2025-12-01
deciders: [ "Bifrost Data Team", "Platform Engineering" ]
supersedes: ADR-YGGDRASIL-14
---

## Contexto

O `ADR-YGGDRASIL-14` original propôs o uso de **Rust** para o Core Node do Yggdrasil, citando preocupações com pausas de Garbage Collection (GC) em linguagens gerenciadas como Go, que poderiam afetar o algoritmo de consenso.

No entanto, a evolução do projeto mostrou que:

1.  **Fragmentação de Expertise:** Manter um único componente em Rust enquanto todo o resto do ecossistema (Sidecar, Huginn, Sindri, Brokkr) é em Go cria silos de conhecimento e dificulta a rotação de engenheiros.
2.  **Maturidade do Go:** O Garbage Collector do Go (v1.20+) atingiu latências de pausa sub-milissegundo, o que é negligenciável para o slot time de 2 segundos do consenso do Yggdrasil.
3.  **Ecossistema:** O `go-libp2p` é a implementação de referência para networking P2P, e bancos de dados distribuídos críticos (como Etcd e CockroachDB) provam a viabilidade de Go para este domínio.

## Decisão

Substituir Rust por **Go** como linguagem oficial para o `yggdrasil-core-node`.

- **Unificação:** Todo o backend do Bifrost passa a ser Go (exceto scripts de infra).
- **Reuso:** O Core Node poderá importar pacotes diretamente do `yggdrasil-sidecar` (ex: estruturas de dados, validação, criptografia).
- **Simplificação:** O pipeline de CI/CD não precisará mais suportar toolchains de Rust.

## Consequências

### Positivas

- **Velocidade de Desenvolvimento:** Engenheiros podem transitar livremente entre Sidecar e Core Node.
- **Manutenibilidade:** Menor carga cognitiva e complexidade de build.
- **Ecossistema Rico:** Acesso nativo a bibliotecas Kubernetes e Cloud Native (que são majoritariamente Go).

### Negativas

- **Tuning de GC:** Será necessário monitorar e ajustar `GOGC` e `GOMEMLIMIT` sob alta carga para garantir estabilidade do consenso.
- **CGO:** O uso de RocksDB exigirá CGO (`gorocksdb`), o que complica ligeiramente o build (mas menos que manter uma linguagem inteira separada).

## Referências

- [ADR-YGGDRASIL-14](./ADR-YGGDRASIL-14.md) (Superseded)
- Go Garbage Collector Guide.
