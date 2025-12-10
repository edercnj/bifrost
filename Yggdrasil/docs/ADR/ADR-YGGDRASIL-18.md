---
id: ADR-YGGDRASIL-18
title: Regra de Fork Choice LMD-GHOST
status: **Deprecated**
date: 2025-11-28
deciders: ["Bifrost Data Team"]

## Notas de Depreciação

> **Status:** Este ADR foi abandonado junto com o abandono do modelo Blockchain. Não há forks na topologia atual; há uma única fonte da verdade (YugabyteDB) orquestrada pelo Controller.
---

## Contexto

Em uma rede distribuída assíncrona, é possível que dois validadores proponham blocos válidos ao mesmo tempo, ou que a latência de rede cause visões diferentes da cadeia (Forks).
Todos os nós precisam convergir para a mesma cadeia canônica sem coordenação central.

## Decisão

Adotar a regra **LMD-GHOST** (Latest Message Driven Greediest Heaviest Observed SubTree) para escolha de fork.

- **Peso de Votos:** A "melhor" cadeia é aquela que possui o maior peso acumulado de atestações (votos) dos validadores.
- **Latest Message:** Considera apenas o voto mais recente de cada validador, evitando ataques de "Nothing-at-Stake" onde validadores votam em todas as cadeias antigas.

## Consequências

### Positivas

- **Convergência Robusta:** A rede converge matematicamente para a cadeia com maior suporte, mesmo sob particionamento temporário.
- **Segurança:** Torna muito caro reverter a história (finalidade econômica), pois exigiria que a maioria dos validadores contradissesse seus votos recentes (Slashing).

### Negativas

- **Overhead de Computação:** Calcular o peso da árvore a cada bloco exige estruturas de dados eficientes.
- **Complexidade:** Entender e implementar corretamente a regra de GHOST é não-trivial.

## Alternativas Consideradas

- **Longest Chain (Nakamoto):** Simples, mas vulnerável em redes rápidas (muitos forks órfãos) e lenta para convergir.
- **BFT Clássico (PBFT):** Exige comunicação N^2, o que não escala para muitos validadores.

## Referências

- Ethereum 2.0 Fork Choice Rule.
- GHOST Protocol (Sompolinsky & Zohar).
