# ADR-BIF-007: RabbitMQ como backbone de mensageria inter-componentes

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering

## Contexto

Os 11 módulos do Bifrost precisam se comunicar de forma assíncrona para garantir desacoplamento e resiliência. O padrão de orquestração de transações (Huginn) e eventos de domínio (Domain Events) exige uma infraestrutura de mensageria robusta.

Requisitos:

1.  **Confiabilidade:** Garantia de entrega (at-least-once).
2.  **Roteamento Flexível:** Capacidade de rotear mensagens para múltiplas filas basedo em tópicos (Fanout, Topic).
3.  **Padronização:** Um único middleware para simplificar a operação.
4.  **AMQP 0.9.1:** Suporte maduro.

## Decisão

Adotamos **RabbitMQ** como o backbone padrão para comunicação assíncrona entre componentes do Bifrost.

- Uso de Exchanges do tipo `Topic` para eventos de domínio.
- Uso de Dead Letter Exchanges (DLX) para mensagens com falha de processamento.
- Uso de `Quorum Queues` para alta disponibilidade e consistência de dados críticos.
- Bibliotecas clientes: Quarkus SmallRye Reactive Messaging (RabbitMQ connector).

## Consequências

### Positivas

- **Maturidade:** RabbitMQ é extremamente estável e amplamente conhecido.
- **Flexibilidade:** Topologias complexas de roteamento são fáceis de implementar.
- **Observabilidade:** Interface de gerenciamento e métricas Prometheus nativas.
- **Ack Manual:** Controle fino sobre o processamento de mensagens críticas.

### Negativas

- **Escalabilidade Vertical:** RabbitMQ escala melhor verticalmente; clusters muito grandes podem ser difíceis de operar se comparados a Kafka (para stream puro).
- **Throughput:** Menor vazão bruta que Kafka, mas latência individual menor para mensagens transacionais.

### Riscos

- **Backpressure:** Se consumidores ficarem lentos, filas podem crescer e consumir memória do broker. (Mitigação: TTL nas mensagens, monitoramento de filas, Flow Control).

## Alternativas Consideradas

### Alternativa 1: Apache Kafka

- **Prós:** Throughput massivo, retenção de longo prazo.
- **Contras:** Complexidade operacional maior (ZooKeeper/KRaft), modelo de Consumer Groups menos flexível para certos padrões de roteamento complexos (ACK individual vs Offset commit). Overhead alto para muitos tópicos com pouco tráfego.

### Alternativa 2: NATS JetStream

- **Prós:** Performance extrema, binário único (Go).
- **Contras:** Ecossistema menos maduro que RabbitMQ/Kafka em empresas tradicionais (bancos); tooling de monitoramento e integração (Java/Quarkus) em evolução.

## Referências

- Bifrost/docs/ARCHITECTURE-OVERVIEW.md
- rabbitmq.com/quorum-queues.html
