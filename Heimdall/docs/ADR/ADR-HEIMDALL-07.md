---
id: ADR-HEIMDALL-07
title: Uso de Seed Nodes com DNS Rotativo para Bootstrapping e Mitigação de Ataques
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

Existe um problema clássico de “ovo e galinha”:

- O SDK precisa de um endpoint de Cell para fallback.
- Mas para saber qual Cell usar, ele precisa primeiro de um mapa de topologia (Heimdall).

Além disso, em caso de ataques DDoS ou problemas de infraestrutura, é importante conseguir redirecionar rapidamente o tráfego de discovery sem atualizar binários dos clientes. fileciteturn5file0L214-L258

## Decisão

Introduzir o conceito de **Seed Nodes**:

- O SDK é compilado com uma lista de DNS Seeds, ex.: `seed-br.bifrost.io`, `seed-us.bifrost.io`.
- Esses seeds apontam para Load Balancers regionais de baixa capacidade que servem apenas o endpoint `/topology`.
- Os registros DNS usam TTL curto (ex.: 60s) e **DNS A rotativo**, permitindo:
  - Rotação de IPs rapidamente em caso de ataque (sinkhole).
  - Balanceamento simples de carga entre múltiplos endpoints de seed. fileciteturn5file0L214-L258

## Consequências

### Positivas

- Resolve o bootstrapping inicial mesmo quando CDN está indisponível.
- Permite mitigação operacional rápida de ataques via mudança de DNS, sem atualização do SDK.
- Mantém o tráfego de seed isolado (não processa transações), reduzindo superfície de ataque sobre ambientes core.

### Negativas

- Adiciona mais um conjunto de endpoints para operar e monitorar.
- Requer estratégia de proteção específica para Seeds (rate limiting, firewalls, etc.).

## Alternativas Consideradas

- **Endereços IP hardcoded no SDK:** inviáveis, pois não permitem rotação rápida sem atualização de app.
- **Dependência apenas da CDN:** tornaria indisponível o discovery em falhas amplas da CDN.

## Referências

- Padrões de Seed Nodes em redes distribuídas (Bitcoin, Ethereum).
- GeoDNS e DNS rotativo para alta disponibilidade (Route 53, Cloudflare DNS).
