---
id: ADR-YGGDRASIL-16
title: Adoção de libp2p para Networking P2P Modular
status: **Deprecated**
date: 2025-11-28
deciders: ["Bifrost Data Team"]

## Notas de Depreciação

> **Status:** Este ADR foi abandonado. O Yggdrasil agora utiliza **gRPC** sobre **Kubernetes Services** (ADR-13). O modelo P2P mesh foi substituído por Hub-and-Spoke (Sidecars -> Topology API -> Store).
---

## Contexto

A rede do Yggdrasil precisa conectar milhares de nós de forma descentralizada, resiliente e segura.
Desafios:

- NAT Traversal: Conectar nós atrás de roteadores domésticos ou firewalls corporativos.
- Multiplexação: Vários protocolos (Gossip, Sync, Discovery) na mesma conexão.
- Segurança: Criptografia de transporte obrigatória.

## Decisão

Adotar **libp2p** como stack de networking.

- **Modularidade:** Permite trocar transportes (TCP, QUIC, WebSocket) e criptografia (Noise, TLS) sem reescrever a aplicação.
- **Gossipsub:** Implementação robusta de PubSub para propagação de blocos.
- **DHT (Kademlia):** Discovery descentralizado de peers.

## Consequências

### Positivas

- **Padronização:** Stack utilizado pelos maiores projetos distribuídos (IPFS, Ethereum 2.0, Polkadot).
- **Resiliência:** Mecanismos nativos de _Circuit Relay_ e _Hole Punching_ para conectividade.
- **Segurança:** Identidade baseada em chaves criptográficas (PeerID) integrada ao transporte.

### Negativas

- **Complexidade:** A API é extensa e o modelo assíncrono pode ser difícil de depurar.
- **Overhead:** Protocolos de negociação de stream adicionam algum overhead inicial na conexão.

## Alternativas Consideradas

- **gRPC Streaming:** Bom para cliente-servidor, mas fraco para topologias P2P dinâmicas e NAT traversal.
- **TCP Puro (Custom Protocol):** Reinventar a roda (criptografia, framing, multiplexação) seria arriscado e custoso.

## Referências

- libp2p Documentation & Specs.
- Gossipsub v1.1 Protocol.
