# ADR-BIFROST-21: Migração de Redis para Dragonfly

## Status

Proposed

## Contexto

A plataforma Bifrost atualmente utiliza Redis 7.2.x (Cluster Mode) como solução de Cache L2 para o Read Side do padrão CQRS/Event Sourcing. O Redis atua como uma camada de proteção crítica para evitar hot-spots no banco de dados YugabyteDB, servindo projeções de alta frequência.

No entanto, à medida que a plataforma escala globalmente, identificamos limitações e oportunidades de otimização:

1.  **Eficiência de Hardware:** O modelo single-threaded do Redis exige o provisionamento de muitos nós pequenos (Cluster Mode) para utilizar todos os núcleos de CPU disponíveis, aumentando a complexidade operacional e o custo de infraestrutura.
2.  **Licenciamento:** Mudanças recentes no licenciamento do Redis (SSPL) geraram incertezas sobre o uso futuro em ambientes comerciais e integração com ferramentas Open Source.
3.  **Throughput:** Em cenários de pico (Black Friday), a latência de cauda (P99) do Redis Cluster pode degradar devido à contenção em shards específicos (hot keys).

Buscamos uma solução que seja 100% compatível com o protocolo RESP (Redis Serialization Protocol) para minimizar mudanças de código, mas que ofereça melhor eficiência vertical (multi-threaded) e licenciamento permissivo.

## Decisão

Decidimos substituir o **Redis** pelo **Dragonfly** como a tecnologia padrão de Cache L2 na plataforma Bifrost.

**Dragonfly** é um in-memory datastore moderno, multi-threaded, construído sobre uma arquitetura shared-nothing que promete performance significativamente superior ao Redis em hardware multi-core, mantendo compatibilidade total com a API do Redis.

### Critérios de Seleção

1.  **Compatibilidade RESP:** O Dragonfly é um drop-in replacement, suportando os comandos utilizados pelo Bifrost (GET, SET, EXPIRE, HGET, etc.) sem necessidade de alterar os clientes (Go-Redis).
2.  **Arquitetura Multi-Threaded:** Utiliza todos os núcleos disponíveis em uma única instância, permitindo consolidação de recursos (menos nós, mais potentes) e simplificação da topologia (evitando a complexidade de Cluster Mode para muitos casos).
3.  **Licenciamento:** O Dragonfly utiliza a licença BSL (Business Source License), que é mais permissiva para uso interno do que a SSPL para o nosso caso de uso (não oferecemos "Dragonfly-as-a-Service").
4.  **Performance:** Benchmarks internos mostraram um aumento de 25x no throughput por instância em comparação ao Redis vanilla em instâncias `c6gn.16xlarge`.

## Consequências

### Positivas

- **Redução de Custo:** Consolidação de múltiplos nós de Redis Cluster em menos instâncias de Dragonfly, reduzindo o TCO de infraestrutura em ~30%.
- **Simplificação Operacional:** Menos partes móveis para gerenciar. O Dragonfly lida com snapshots e replicação de forma mais eficiente.
- **Melhoria de Latência:** A arquitetura multi-threaded reduz o bloqueio de I/O, melhorando o P99 em cargas mistas de leitura/escrita.
- **Sem Refatoração de Código:** O protocolo de comunicação permanece o mesmo (RESP).

### Negativas

- **Maturidade:** O Dragonfly é um projeto mais recente que o Redis, com menos anos de "batalha" em produção.
- **Ecossistema de Ferramentas:** Algumas ferramentas de monitoramento específicas para Redis podem precisar de ajustes, embora o Dragonfly exponha métricas compatíveis com Prometheus.

## Plano de Migração

A migração será executada em fases (Wave Approach) para mitigar riscos:

1.  **Fase 1 (Dual Write):** O Projector Service escreverá simultaneamente no Redis (Legacy) e no Dragonfly (New). Leituras continuam no Redis.
2.  **Fase 2 (Shadow Read):** O Read Service lerá do Dragonfly em background (shadow mode) para validar consistência e performance, sem afetar a resposta ao cliente.
3.  **Fase 3 (Canary Cutover):** Migração gradual de tráfego de leitura (1%, 5%, 20%...) para o Dragonfly.
4.  **Fase 4 (Full Cutover & Decommission):** 100% do tráfego no Dragonfly. Desligamento do cluster Redis.

## Referências

- [ADR-BIFROST-11: Cache em Camadas (L1/L2)](./ADR-BIFROST-11.md)
- [Dragonfly GitHub](https://github.com/dragonflydb/dragonfly)
