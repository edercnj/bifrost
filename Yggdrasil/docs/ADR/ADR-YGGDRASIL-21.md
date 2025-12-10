---
id: ADR-YGGDRASIL-21
title: Topology Service como Gateway de Leitura
status: Accepted
date: 2025-12-10
deciders: ["Bifrost Data Team", "Architecture Board"]
---

## Contexto

Conectar milhares de Sidecars diretamente ao cluster YugabyteDB global ("Topology Store") para ler metadados cria um problema de escala:

1.  **Explosão de Conexões:** Cada Sidecar abriria conexões TCP persistentes com o banco, exaurindo limites de file descriptors e memória do banco.
2.  **Acoplamento:** Expor a estrutura do banco global diretamente aos clientes dificulta migrações de schema.

## Decisão

Introduzir o componente **Topology (yggdrasil-topology)** como um **Gateway de Leitura** intermediário.

- **Multiplexação:** O Gateway mantém um pool de conexões eficiente com o banco e serve milhares de clientes via gRPC/HTTP2.
- **Protocolo:** Expõe uma API de alto nível (`GetStamp`, `GetShard`) em vez de SQL direto.
- **Cache:** Implementa cache de resposta (`Cache-Control`) para reduzir carga no banco.

## Consequências

### Positivas

- **Escalabilidade:** O banco global é isolado da quantidade de Sidecars; apenas o Gateway escala horizontalmente.
- **Segurança:** Sidecars não precisam de credenciais diretas do banco global.
- **Desacoplamento:** Schema do banco pode mudar sem quebrar os contratos gRPC dos Sidecars.

### Negativas

- **Latência Adicional:** Introduz um "hop" extra na descoberta de topologia (mitigado por cache no Sidecar).
- **Single Point of Failure:** Se a camada de Topology cair, novos sidecars não conseguem fazer boot (mitigado por HA com múltiplos pods).

## Alternativas Consideradas

- **Conexão Direta (Fat Client):** Descartado por riscos de estabilidade no banco global.
- **Replicação de Arquivo (S3/CDN):** O topologia é dinâmica demais para ser servida estaticamente via arquivos JSON.

## Referências

- Pattern: [API Gateway / Backends for Frontends](https://microservices.io/patterns/apigateway.html)
- [Yggdrasil Topology Docs](../yggdrasil-topology.md)
