---
id: ADR-MUNINN-03
title: Uso de Heimdall e CSLB para Descoberta e Roteamento entre Células (UBCs)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

A arquitetura Bifrost é baseada em Células (UBCs) que podem nascer e morrer dinamicamente. Isso inviabiliza:

- Configuração estática de endpoints no SDK.
- Dependência exclusiva em Load Balancers centrais.

O Muninn.md estabelece que o SDK deve implementar **Client-Side Load Balancing (CSLB)**, usando mapas de topologia fornecidos pelo **Heimdall** via CDN.

## Decisão

Definir que o Muninn:

- Obtém o **Mapa de Topologia** via `GET /v1/topology/{merchant_id}.json` (Heimdall/CDN).
- Interpreta os campos:
  - `home_cell` (célula primária).
  - `spare_cells` (ordem de failover).
  - `strategy` (ex.: `sticky_primary`).
- Implementa **CSLB** com a lógica:
  1. Validar o mapa (assinatura e integridade).
  2. Enviar requisições sempre à `home_cell` enquanto saudável.
  3. Em falhas (timeout/5xx), iterar sobre `spare_cells` como failover.
  4. Ao utilizar uma Spare Cell, incluir `x-failover-origin: {Home-Cell-ID}` no cabeçalho para informar o backend.

## Consequências

### Positivas

- Elimina a necessidade de um único hardware de balanceamento central.
- Permite estratégias sofisticadas de failover conscientes do contexto do cliente.
- Acompanha dinamicamente as mudanças de topologia sem atualizar binário do SDK (apenas o mapa).

### Negativas

- Aumenta a complexidade do SDK, que agora é responsável por decisões de roteamento.
- Erros na lógica de CSLB podem amplificar problemas (por exemplo, todos os clientes escolhendo a mesma célula errada).

## Alternativas Consideradas

- **Roteamento centralizado via L7 LB ou API Gateway**: simplifica o cliente, mas introduz SPOF e latência adicional.
- **Configuração estática de endpoints**: inviável em ambiente com mitose de UBCs e múltiplos Stamps.

## Referências

- Padrões de Client-Side Load Balancing (Netflix Ribbon, gRPC balancers).
- Desenhos de service discovery com mapas estáticos + CDN.
