---
id: ADR-YGGDRASIL-20
title: Estratégia de Tiered Caching com Otter (L1) e Dragonfly (L2)
status: Accepted
date: 2025-12-10
deciders: ["Bifrost Data Team", "Performance Engineering"]
---

## Contexto

Acesso a dados no Bifrost exige latência de leitura sub-milissegundo para o "Hot Path" (ex: Validação de Saldo/Limite). Consultar o YugabyteDB (L3) para cada request gera overhead de rede e pressão desnecessária no storage persistente.
Precisamos de uma estratégia de cache que balanceie velocidade (RAM Local) com eficiência de custo e consistência (Cache Distribuído).

## Decisão

Adotar uma arquitetura de **Tiered Caching (L1 + L2)** no Sidecar:

1.  **L1 Cache (Local):** Utilizar a biblioteca **Otter** (High Performance Go Cache) dentro do processo do Sidecar.
    - **Escopo:** Dados imutáveis ou de altíssima frequência (ex: Feature Flags, Topologia).
    - **Eviction:** TTL agressivo (segundos) e tamanho fixo (Bounded Memory).
2.  **L2 Cache (Regional):** Utilizar **Dragonfly** (Redis-compatible) como cache distribuído por região.
    - **Escopo:** Sessões de usuário, dados de negócio "quentes".
    - **Eviction:** LRU Global.

## Consequências

### Positivas

- **Latência Mínima:** Hits no L1 são resolvidos em nanossegundos (sem I/O de rede).
- **Proteção ao Banco:** O L2 absorve picos de carga ("Thundering Herd") que passarem pelo L1.
- **Eficiência:** Dragonfly oferece performance superior ao Redis tradicional em hardware multi-core.

### Negativas

- **Complexidade de Invalidação:** Manter coerência entre L1, L2 e L3 exige padrão estrito de "Write-Invalidate".
- **Uso de Memória:** O L1 compete por memória RAM com o processo principal do Sidecar, exigindo tuning de limites.

## Alternativas Consideradas

- **Apenas Redis (L2):** Adiciona latência de rede para dados estáticos muito acessados.
- **FreeCache/BigCache:** Otter demonstrou melhores benchmarks de hit ratio e overhead de GC.

## Referências

- [Otter Benchmark](https://github.com/maypok86/otter)
- [Dragonfly Architecture](https://dragonflydb.io/)
