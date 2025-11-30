---
id: ADR-HEIMDALL-09
title: Estratégia de Chaves Regionais e Keyring no SDK para Conter Blast Radius
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

Se uma única chave privada global for utilizada para assinar todos os mapas de topologia, o comprometimento dessa chave permitiria a um atacante falsificar mapas para **todas** as regiões e merchants. Isso criaria um blast radius catastrófico.

Era necessário limitar o impacto potencial do comprometimento de uma chave sem exigir atualização de todos os SDKs. fileciteturn5file0L302-L338

## Decisão

Adotar uma estratégia de chaves regionais isoladas, com suporte a **Keyring** no SDK:

- Cada região possui sua própria chave de assinatura (ex.: `signing-key-br`, `signing-key-eu`), armazenada no **HashiCorp Vault**.
- O mapa inclui um campo `integrity.key_id` (`kid`) que identifica qual chave foi usada na assinatura.
- O SDK possui um **Keyring** de chaves públicas e seleciona a chave correta com base no `kid`.
- Em caso de comprometimento da chave de uma região, o impacto fica limitado aos mapas daquela região; outras regiões continuam seguras. fileciteturn5file0L302-L338

## Consequências

### Positivas

- Reduz drasticamente o blast radius de um comprometimento de chave.
- Permite operar múltiplas regiões com diferentes ciclos de rotação e governança.
- Não exige que um único segredo global exista ou seja compartilhado entre todos os ambientes.

## Negativas

- Aumenta a complexidade de gestão de chaves (várias por região, com versões).
- O SDK precisa embutir ou carregar uma lista maior de chaves públicas.

## Alternativas Consideradas

- **Chave Global Única:** descartada por concentrar risco excessivo.
- **Chaves por merchant:** complexidade desnecessária e difícil de operar; por-região é um meio-termo mais saudável.

## Referências

- Princípios de _blast radius containment_ em PKI distribuída.
- Práticas de uso de `kid` em JWT/JWS para rotação de chaves.
