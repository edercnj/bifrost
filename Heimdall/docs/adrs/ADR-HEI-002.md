# ADR-HEI-002: P2P Gossip — Inclusão ou Remoção do State Machine v1

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder

## Contexto

O diagrama de fallback (state machine) do Heimdall inclui um estado `P2P_Gossip` como terceira camada de fallback:

```
[Cache Local] → [CDN] → [Seed Nodes] → [P2P Gossip] → [Offline]
```

No entanto, a documentação marca P2P Gossip como "Futuro" (não escopo de v1) e não há implementação clara:

- Sem especificação de protocolo (mDNS? BitTorrent? Custom?)
- Sem detalhes de segurança (como validar mapas de peers não-confiáveis?)
- Sem métrica de quando P2P "vence" sobre Seed Nodes
- Sem descrição de como o SDK descobre peers na rede local

A **ambiguidade criada pela inclusão de P2P no state machine v1 sem especificação completa prejudica a clareza arquitetural**.

## Decisão

**Remover P2P Gossip do state machine principal (v1).** Manter como tópico de "Future" em apêndice separado.

### Justificativa para Remoção

1. **Foco em v1:** CDN + Seed Nodes é arquitetura completa e testada para v1 (99.99% de cobertura)
2. **Sem requisito imediato:** P2P só é crítico em cenários edge (regiões sem CDN confiável), não no core
3. **Reduz complexidade:** Sem P2P, o state machine é claro:
   ```
   Cache Local (24h) → CDN (60s) → Seed Nodes (DNS) → Panic Mode
   ```
4. **Segurança:** P2P requer **validação de assinatura de mapas por peers**, o que adiciona complexidade criptográfica

### Direção Futura (v2)

P2P Gossip será revisitado em **v2.0+** como **otimização para regiões com CDN instável**:

- Protocolo: Gossip simples via UDP + validação ECDSA (reusa assinatura Heimdall)
- Peers: SDKs descobrem uns aos outros via mDNS local (RFC 6762)
- Quórum: Um SDK só aceita mapa de P2P se **assinado pelo Heimdall** (reutiliza keyring existente)
- Fallback: P2P é "melhor esforço", sem SLA; Seed Nodes permanecem como garantia

## Consequências

### Arquitetura v1

State machine simplificado:
```
┌──────────────────────┐
│   Cache Local (24h)  │
│   (último mapa OK)   │
└──────────┬───────────┘
           │ Miss/Expirado
           ▼
┌──────────────────────┐
│  CDN (TTL 60s)       │
│  (fast path)         │
└──────────┬───────────┘
           │ 5xx/Timeout
           ▼
┌──────────────────────┐
│  Seed Nodes (DNS)    │
│  (geo-redundant)     │
└──────────┬───────────┘
           │ Stamp down
           ▼
┌──────────────────────┐
│  Panic Mode          │
│  (offline)           │
└──────────────────────┘
```

### Documentação Afetada

- **Remover:** Fig 5.2 (Fallback State Machine) — remover nó P2P_Gossip
- **Atualizar:** § 5.2 (Estratégia de Fallback em Camadas) — descrever 4 camadas (não 5)
- **Novo apêndice:** "Future Enhancements" — explicar P2P Gossip v2 como conceito futuro

### Testes

- **Remover:** Testes de P2P Gossip (se existirem)
- **Manter:** Testes de Seed Nodes (garantia de fallback)
- **SLO:** Seed Nodes devem ter uptime ≥ 99.95% (compensar ausência de P2P)

## Alternativa Considerada

**Incluir P2P parcialmente em v1 (com spec incompleta):** Rejeitado, pois:
- Deixa código "fantasma" nunca executado em produção
- Aumenta carga cognitiva em revisões arquiteturais
- Gera débito técnico (refatoração em v2)

## Relacionado

- ADR-HEI-001: TTL vs Freshness (Seed Nodes é garantia de freshness)
- ADR-HEI-007: Jitter & Backoff (protege Seed Nodes de thundering herd)
- EPIC-001: Definição de escopo v1

## Referências

- Heimdall/docs/ARCHITECTURE-OVERVIEW.md § 5 (Resiliência)
- Heimdall/docs/ARCHITECTURE-OVERVIEW.md § 5.2 (Fallback)
