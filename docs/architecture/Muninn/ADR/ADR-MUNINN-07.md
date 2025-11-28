---
id: ADR-MUNINN-07
title: Proteção Anti-Thundering Herd em Fallback (Jitter e Exponential Backoff)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

Em falhas massivas de CDN ou serviços centrais, milhões de dispositivos podem tentar fallback simultaneamente para os Seed Nodes, transformando o mecanismo de resiliência em um DDoS involuntário.

O Muninn.md define, de forma normativa, que o SDK **DEVE** aplicar **wait aleatório (jitter)** e **exponential backoff** ao chamar os Seeds.

## Decisão

Padronizar a proteção anti-thundering herd no Muninn:

1. **Jitter obrigatório:** antes de qualquer requisição a um Seed Node, o SDK deve:
   - Dormir um intervalo aleatório entre `0` e `5000ms`.
2. **Exponential backoff com jitter:** em caso de erro no Seed:
   - Usar `Delay = min(Base * (2 ^ Attempt), MaxDelay) + RandomJitter` (ex.: 2s → 4s → 8s → 16s).

Essa lógica é obrigatória em todos os ports do SDK (Kotlin, Swift, C++, etc.).

## Consequências

### Positivas

- Espalha a carga de tentativas de fallback no tempo, reduzindo risco de colapso dos Seeds.
- Fornece comportamento previsível de recuperação em massa.
- Ajuda a manter integridade da plataforma em cenários de “tudo deu errado ao mesmo tempo”.

### Negativas

- Aumenta o tempo de recuperação individual em incidentes severos (o usuário pode experimentar esperas maiores).
- Introduz mais uma peça de lógica temporal no SDK, sujeita a erros de implementação cross-platform.

## Alternativas Consideradas

- **Tentativas imediatas em loop**: claramente inseguro, gera DDoS autoinfligido.
- **Delay fixo sem jitter**: menos eficaz para distribuir picos de carga.

## Referências

- Google SRE Book – recomendações de retry com backoff + jitter.
- Padrões de clientes resilientes (gRPC retry, circuit breaker strategies).
