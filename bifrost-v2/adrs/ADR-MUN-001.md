# ADR-MUN-001: Lógica de Borda e Cache no Muninn SDK

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Edge Team

## Contexto

O `Muninn` é o SDK/Sidecar que roda no PDV ou Gateway do cliente. Ele é a primeira linha de contato.
Ele precisa lidar com falhas de rede e garantir que a transação chegue ao destino.

## Decisão

O Muninn implementará o padrão **Smart Client** com:

1.  **Client-Side Load Balancing (CSLB):** Escolhe a instância da Cell baseado em latência e disponibilidade.
2.  **Circuit Breaker Local:** Para de enviar para Cells mortas.
3.  **Local Validation:** Valida formato ISO 8583 básico antes de enviar (fail fast).
4.  **Fallback:** Em caso de falha total de comunicação, pode negar localmente ou autorizar em modo offline (SAF - Store and Forward) dependendo do risco configurado (Parametrização do Mimir).

## Consequências

- **Resiliência:** O sistema sobrevive a falhas parciais da rede.
- **Performance:** Reduz tráfego inútil (validação na borda).
- **Complexidade:** Lógica distribuída é difícil de debugar. Telemetria (Logs/Metrics) enviada assincronamente é crucial.

## Referências

- Bifrost/docs/components/muninn.md
