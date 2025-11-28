# ADR-BIFROST-18: YugabyteDB como Banco de Dados Global

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost Platform Team
**Impacto:** Camada de Persistência (Data Plane e Control Plane)

## Contexto

O Bifrost precisa de um banco de dados que suporte distribuição geográfica nativa (Geo-Partitioning), consistência forte (CP) para dados financeiros e compatibilidade com o ecossistema PostgreSQL. Soluções tradicionais como PostgreSQL (single-master) não escalam horizontalmente de escrita, e soluções NoSQL (Cassandra/DynamoDB) sacrificam consistência ou SQL joins.

## Decisão

Adotaremos **YugabyteDB (versão 2.20.x LTS)** como o banco de dados padrão para armazenamento transacional (Hot Data) e metadados globais.

## Justificativa

1.  **Geo-Distribution:** Suporte nativo a particionamento geográfico, permitindo fixar dados de usuários brasileiros em servidores no Brasil (compliance LGPD).
2.  **Compatibilidade PostgreSQL:** Suporta o protocolo YSQL, permitindo reuso de ferramentas, drivers e conhecimento de SQL existente.
3.  **Escalabilidade Horizontal:** Arquitetura inspirada no Google Spanner, permitindo escalar escritas e leituras linearmente adicionando nós.
4.  **Resiliência:** Tolerância a falhas de nós e zonas de disponibilidade sem perda de dados (RPO=0).

## Consequências

**Positivas:**

- Eliminação de sharding manual complexo na camada de aplicação.
- Consistência forte global para saldos e transações.
- Simplificação da stack (um único DB para SQL e Documentos, se necessário).

**Negativas:**

- Operação mais complexa que um PostgreSQL standalone.
- Latência de escrita levemente maior devido à replicação síncrona (Raft).

## Conformidade

- O uso de YugabyteDB é obrigatório para dados que exigem consistência forte.
- Monitoramento de latência de replicação e saúde dos tablets via Mimir.

## Referências

- [YugabyteDB Architecture](https://docs.yugabyte.com/preview/architecture/)
- [ADR-BIFROST-01: Arquitetura Locality-Aware](./ADR-BIFROST-01.md)
