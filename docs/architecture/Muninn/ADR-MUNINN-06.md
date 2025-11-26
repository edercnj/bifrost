---
id: ADR-MUNINN-06
title: Uso de Seed Nodes com DNS Rotativo em Vez de IPs Fixos para Bootstrapping
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

Em casos de falha da CDN ou problemas regionais, o SDK precisa de um mecanismo de **bootstrapping de emergência** para obter o mapa de topologia.

O Muninn.md define o uso de **Seed Nodes** (`seed.bifrost.io`, `seed-br.bifrost.io`) com DNS dinâmico, e explicita que a nova versão **não usa IPs fixos** para permitir mitigação de DDoS via troca de DNS.

## Decisão

Especificar que o Muninn:

- Embute uma lista de **Seed Nodes DNS**, e não IPs.
- Resolve Seeds via **GeoDNS/DNS rotativo** (múltiplos A-records por nome).
- Utiliza os Seeds apenas para:
  - Obter topologia de emergência quando a CDN não está disponível.
  - Iniciar o boot quando não há cache.

Qualquer mitigação (mudança de IPs, bloqueio de rotas, sinkhole) pode ser feita na camada DNS, sem atualização de binário do SDK.

## Consequências

### Positivas

- Facilita mitigação de ataques DDoS ou falhas infra, bastando alterar registros DNS.
- Evita hardcoding de IPs que envelhecem rapidamente.
- Mantém flexibilidade para migrar infraestrutura de Seeds sem alteração de aplicações clientes.

### Negativas

- Depende fortemente da saúde do sistema de DNS.
- Seed Nodes tornam-se mais uma superfície crítica a ser protegida e monitorada.

## Alternativas Consideradas

- **IPs fixos embutidos no SDK:** impossível de atualizar rapidamente e problemática em redes com NAT/blacklist.
- **Confiar só na CDN:** deixaria o sistema sem saída em caso de incidentes na CDN.

## Referências

- Padrões de Seed Nodes em redes P2P e cripto.
- GeoDNS e DNS rotativo em alta disponibilidade.
