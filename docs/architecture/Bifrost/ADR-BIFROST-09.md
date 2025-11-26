---
id: ADR-BIFROST-09
title: Edge-First com Client-Side Load Balancing (Muninn + Heimdall)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Balanceadores de carga centrais (L4/L7) se tornam _single points of failure_ e podem adicionar latência desnecessária, especialmente em cenário global. A plataforma pretende empurrar inteligência para a borda, aproximando decisões de roteamento do dispositivo do cliente. fileciteturn3file0L31-L53

## Decisão

Adotar um modelo **Edge‑First** baseado em **Client‑Side Load Balancing (CSLB)**:

- O **Muninn SDK** recebe um mapa de topologia assinado (via Heimdall/CDN).
- O próprio SDK decide:
  - Qual célula (UBC) utilizar como Home.
  - Quais células usar como failover.
- Não há dependência de um load balancer central de aplicação para rotear requisições a UBCs. fileciteturn3file0L31-L53

## Consequências

### Positivas

- Redução de latência por evitar hops desnecessários em camadas centrais.
- Melhora da resiliência: se parte da infraestrutura central falhar, dispositivos ainda conseguem rotear para células saudáveis.
- Habilita estratégias avançadas no SDK (Sticky Sessions lógicas, degradação controlada, etc.).

### Negativas

- Aumenta a complexidade do SDK (Muninn) e do processo de discovery (Heimdall).
- Exige forte garantia de integridade do mapa de topologia (assinaturas, PKI).

## Alternativas Consideradas

- **Load Balancers L7 centrais por região:** mais simples, porém introduzem SPOFs e latência extra.
- **DNS puro sem mapa assinado:** não fornece inteligência suficiente para failover avançado nem autenticação forte do mapa.

## Referências

- Padrões de Client‑Side Load Balancing (Netflix Ribbon, gRPC LB).
- Cloudflare/AWS CDN docs para distribuição de configuração na borda.
