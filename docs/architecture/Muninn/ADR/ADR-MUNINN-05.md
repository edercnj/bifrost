---
id: ADR-MUNINN-05
title: Estratégia de Cache e Atualização de Topologia (Boot Bloqueante, TTL e Lazy Refresh)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

O SDK precisa equilibrar:

- Latência de boot (não pode fazer dezenas de chamadas antes da primeira venda).
- Atualização de topologia em tempo hábil (não pode ficar eternamente com mapa antigo).
- Evitar sobrecarregar a CDN com requisições redundantes.

O Muninn.md define explicitamente o comportamento esperado para **Boot, Transação, TTL Expirado e Panic**.

## Decisão

Especificar a seguinte estratégia de cache/refresh para o Muninn:

- **Boot:**
  - Comportamento **bloqueante** – o SDK tenta baixar e validar o mapa.
  - Em caso de falha, ativa fallback (Seed Nodes) antes de falhar.

- **Transações normais:**
  - Utilizam o mapa em memória/cache persistido (se houver).

- **TTL expirado (`meta.ttl_seconds`):**
  - O SDK dispara um **refresh em background** para atualizar o mapa, sem bloquear a transação atual.

- **Panic Mode (assinatura inválida / todas células falharam):**
  - O SDK ignora cache local e força um refresh síncrono (CDN ou Seeds), bloqueando até conseguir um mapa válido ou esgotar tentativas.

## Consequências

### Positivas

- Minimiza chamadas desnecessárias, usando cache inteligente.
- Evita travar vendas em operação normal devido a refresh de topologia.
- Define de forma determinística o comportamento em falhas graves.

### Negativas

- Introduz lógica de estado no SDK que precisa ser bem testada (transições entre “ok”, “ttl expirado”, “panic”).
- Em cenários extremos, o Panic Mode pode impactar UX com esperas mais longas na primeira transação após falhas.

## Alternativas Consideradas

- **Sempre buscar topologia fresh a cada transação:** garantido, porém insustentável em latência e custo.
- **Nunca atualizar até reiniciar o app/dispositivo:** simples, mas perigoso (pode usar topologia obsoleta por longos períodos).

## Referências

- Padrões de caching com TTL e refresh assíncrono.
- Estratégias de fallback em clientes resilientes (state machines light-weight).
