# ADR-HEI-001: TTL de CDN vs Freshness SLO

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder

## Contexto

A documentação de arquitetura do Heimdall apresenta uma contradição aparente entre dois indicadores de performance:

1. **TTL de CDN:** 60 segundos — tempo máximo que um mapa fica em cache nas bordas (CDN/Seed Nodes)
2. **Freshness SLO:** 5 minutos — máxima idade do mapa na borda antes de ser considerado "stale"

Quando a CDN tem TTL de 60s mas o SLO de freshness é 5 minutos, existe uma lacuna temporal (4 minutos) onde um cliente pode receber um mapa desatualizado, contradizendo a expectativa de freshness rápida após mudanças de topologia.

### Exemplo de Cenário Problemático

- **T=0:** Brokkr notifica: uma nova Cell foi criada
- **T=1:** Publisher gera novo mapa (v57) e invalida CDN
- **T=60:** TTL expira, mas mapa em cache local do SDK permanece válido por até 24h
- **T=5min:** SLO de freshness foi violado se o cliente não renovou seu cache

## Decisão

Estabelecemos que **TTL e Freshness SLO medem fenômenos distintos**:

### 1. TTL de CDN = 60 segundos
Controla **quantos tempo um objeto fica em cache nas bordas** (CDN edge nodes e Seed Nodes). Isto é um **controle técnico de eficiência**, não uma garantia de dados frescos ao cliente.

### 2. Freshness SLO = 5 minutos
Garante que **dentro de 5 minutos de uma mudança de topologia, o sistema publicou um novo mapa correto**. Isto é um **SLO operacional**: o Publisher DEVE regenerar e assinar novos mapas em no máximo 5 minutos após eventos do Brokkr/Vanir.

### Distinção Crítica

- **TTL:** Governa invalidação de cache na borda
- **Freshness:** Governa latência de **publicação e propagação** (Publisher → MinIO → CDN)

Um cliente com cache local desatualizado está **fora de escopo** do SLO de freshness. O SLO mede apenas a velocidade da plataforma em reagir a mudanças, não a velocidade em que cada cliente atualiza.

## Consequências

### Implementação Exigida

1. **Staleness Detector** no Heimdall Publisher:
   - Monitora o "age" do último mapa publicado vs. timestamp atual
   - Alerta se um mapa não foi regenerado por > 5 minutos sem justificativa
   - Métrica: `heimdall_topology_staleness_seconds` (gauge)

2. **Cache Invalidation Strategy**:
   - Publisher invalida CDN **imediatamente** após publicação (via Surrogate Key)
   - Seed Nodes servem versão "em cache por até 60s"
   - SDK respeita `Cache-Control: max-age=60` do CDN

3. **Monitoramento**:
   - Alerta P1: Se `heimdall_topology_staleness_seconds > 300` (violação de SLO)
   - Alerta P2: Se Taxa de cache hits em CDN < 80% (indica alta churn)

### Impacto na Operação

- **Clientes não precisam atualizar a cada 60s**
- **Freshness SLO garante novos mapas em ≤ 5 min** (responsabilidade do Publisher)
- **Divergência entre cache do cliente e realidade** é aceitável dentro do SLO se cliente tiver ≤ 5 min de idade

## Relacionado

- ADR-HEI-002: P2P Gossip (fallback após Seed Nodes)
- ADR-HEI-007: Jitter & Backoff (previne thundering herd)
- Regra 07 (Infraestrutura): CDN configuration

## Referências

- Heimdall/docs/ARCHITECTURE-OVERVIEW.md § 5.3 (SLIs/SLAs)
- Heimdall/docs/ARCHITECTURE-OVERVIEW.md § 5.2 (Estratégia de Fallback)
