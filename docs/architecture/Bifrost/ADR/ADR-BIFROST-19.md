# ADR-BIFROST-19: RabbitMQ para Mensageria Assíncrona

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost Platform Team
**Impacto:** Comunicação entre Write Side e Read Side (CQRS)

## Contexto

Para implementar o padrão CQRS e desacoplar a escrita da leitura, precisamos de um message broker robusto. Avaliamos Kafka e RabbitMQ. O Kafka é excelente para streaming de alto throughput, mas o RabbitMQ oferece melhor suporte para padrões de roteamento complexos e garantias de entrega individuais que precisamos para a orquestração de transações.

## Decisão

Adotaremos **RabbitMQ (versão 3.13.x)** como o barramento de eventos padrão para propagação de domínio e integração assíncrona.

## Justificativa

1.  **Roteamento Flexível:** O modelo de Exchanges (Topic) permite rotear eventos com base em chaves complexas (ex: `region.tenant.event_type`), facilitando a subscrição seletiva.
2.  **Confiabilidade:** Suporte maduro a ACKs, Dead Letter Queues (DLQ) e retries, essenciais para não perder eventos financeiros.
3.  **Simplicidade Operacional:** Mais fácil de gerenciar em clusters menores (por Stamp) do que o Kafka.
4.  **Latência:** Latência de ponta a ponta muito baixa para mensagens individuais.

## Consequências

**Positivas:**

- Desacoplamento efetivo entre produtores e consumidores.
- Garantia de entrega (At-Least-Once).
- Visibilidade clara de filas e mensagens travadas (DLQ).

**Negativas:**

- Menor throughput bruto comparado ao Kafka (mas suficiente para nossa volumetria transacional).
- Risco de acúmulo de mensagens se consumidores forem lentos (backpressure).

## Conformidade

- Todos os eventos de domínio devem ser publicados no RabbitMQ.
- O uso de DLQs é obrigatório para todos os consumidores.

## Referências

- [RabbitMQ Reliability Guide](https://www.rabbitmq.com/reliability.html)
- [ADR-BIFROST-03: Event Sourcing + CQRS](./ADR-BIFROST-03.md)
