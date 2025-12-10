---
id: ADR-YGGDRASIL-17
title: Consenso Proof-of-Stake (PoS) Determinístico
status: **Deprecated**
date: 2025-11-28
deciders: ["Bifrost Data Team", "Architecture Board"]

## Notas de Depreciação

> **Status:** Este ADR foi abandonado. O Consenso agora é delegado ao **Raft (YugabyteDB)** para dados e **Leader Election (K8s)** para o Controller. Não implementamos BFT/PoS customizado.
---

## Contexto

O Yggdrasil precisa de um mecanismo para ordenar globalmente as mudanças de topologia e configuração (Control Plane).
Requisitos:

- **Finalidade Rápida:** Blocos devem ser confirmados em segundos, não minutos.
- **Eficiência Energética:** Não pode depender de Proof-of-Work.
- **Segurança:** Resistente a falhas bizantinas (até 1/3 de nós maliciosos).

## Decisão

Adotar um algoritmo de consenso **Proof-of-Stake (PoS)** com finalidade determinística (inspirado em HotStuff/Tendermint).

- **Validadores:** Nós depositam um "Stake" (garantia) para participar do consenso.
- **Slots e Epochs:** O tempo é dividido em Slots fixos. Um Proposer é eleito para cada Slot.
- **Votação:** Validadores atestam a validade dos blocos. Um bloco é finalizado quando recebe > 2/3 dos votos.

## Consequências

### Positivas

- **Performance:** Finalidade em 1 ou 2 round-trips de rede.
- **Sustentabilidade:** Custo computacional mínimo comparado a PoW.
- **Accountability:** É possível identificar e punir (Slashing) validadores que violam o protocolo (ex: Double Signing).

### Negativas

- **Complexidade de Implementação:** Lógica de _View Change_, _Locking_ e _Slashing_ é complexa.
- **Risco de Centralização:** Se poucos validadores detiverem a maioria do Stake, a rede se torna centralizada.

## Alternativas Consideradas

- **Raft/Paxos:** Rápido, mas não tolerante a falhas bizantinas (apenas falhas de crash).
- **Proof-of-Work:** Inaceitável por custo energético e latência probabilística.

## Referências

- HotStuff: BFT Consensus in the Lens of Blockchain.
- Tendermint Consensus Algorithm.
