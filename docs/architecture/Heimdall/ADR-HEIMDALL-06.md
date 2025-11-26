---
id: ADR-HEIMDALL-06
title: Máquina de Estados de Cache no SDK (COLD/WARM/IDLE/PANIC) e Uso de ETag
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O SDK precisa:

- Minimizar chamadas desnecessárias à CDN.
- Ter comportamento previsível em cenários de falha parcial (CDN lenta, Seed offline).
- Evitar tanto _cache forever_ quanto _fetch em toda inicialização_. fileciteturn5file0L173-L214

Sem uma máquina de estados clara, cada implementação poderia tratar caching e falhas de forma diferente, aumentando imprevisibilidade.

## Decisão

Definir uma **máquina de estados normatizada** no SDK para gerenciamento de topologia:

- **COLD BOOT:** sem cache → chamada bloqueante à CDN; se falhar, tenta fallback.
- **WARM BOOT:** há cache → usa cache, agenda refresh assíncrono se `cache_age > ttl`.
- **IDLE:** TTL expirado → refresh em background usando `If-None-Match` (ETag).
- **PANIC:** assinatura inválida ou falha grave → modo bloqueante, forçando download de origem/seeds ignorando cache. fileciteturn5file0L173-L214

Além disso, o SDK **DEVE** usar cabeçalhos HTTP de cache (ETag / If-None-Match) para evitar transferir o mapa quando não há mudanças.

## Consequências

### Positivas

- Reduz tráfego desnecessário na CDN (304 Not Modified ao invés de 200 com payload completo).
- Define um comportamento uniforme entre implementações em diferentes linguagens/plataformas.
- Dá um caminho claro para situações de falha (PANIC) sem “gambiarras” locais.

### Negativas

- Introduz um pequeno estado interno adicional no SDK, que precisa ser testado cuidadosamente.
- A lógica de transição de estados precisa ser mantida consistente entre versões do SDK.

## Alternativas Consideradas

- **Sem máquina de estados formal (apenas TTL simples):** tende a gerar comportamentos divergentes e difíceis de debugar.
- **Sem uso de ETag:** força transferências completas de JSON mesmo quando não há mudança, elevando custo e latência.

## Referências

- HTTP Caching (ETag, If-None-Match) — RFC 7232.
- Padrões de state machines em clientes resilientes (circuit breakers, retry states).
