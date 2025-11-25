---
id: ADR-YGGDRASIL-07
title: Connection Pooling Inteligente no Sidecar para Proteger o Banco
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team" ]
---

## Contexto

Em arquiteturas de microsserviços, é comum que:

- Cada Pod crie seu próprio pool de conexões ao banco.
- O número total de conexões cresça linearmente com o número de réplicas.

Isso pode saturar rapidamente o banco, mesmo com tráfego modesto por Pod. O Yggdrasil define que o **Sidecar mantém um pool fixo pequeno de conexões quentes** para o YugabyteDB, multiplexando milhares de requisições do Huginn sobre esse conjunto. fileciteturn11file0

## Decisão

Definir que:

- O Sidecar possui um **pool de conexões** para o banco, com tamanho máximo limitado (por ex.: 20 conexões por Sidecar).
- Todas as chamadas do Huginn (gRPC) são traduzidas em requisições SQL que passam por esse pool.
- Controles de fila, timeouts e *backpressure* são implementados no Sidecar para impedir que estouros de tráfego causem tempestades de conexões.

## Consequências

### Positivas

- Protege o cluster YugabyteDB de tempestades de conexão em cenários de auto-scaling.
- Reduz overhead de handshakes TCP/TLS, mantendo conexões quentes.
- Facilita observabilidade e tuning de conexões por Sidecar.

### Negativas

- Filas no Sidecar podem introduzir latência sob pico intenso.
- Requer tuning cuidadoso de tamanho de pool e limites por operação.

## Alternativas Consideradas

- **Pools individuais em cada instância do Huginn**: manteria a complexidade espalhada, sem controle centralizado.
- **Limitar conexões diretamente no banco**: necessário de qualquer forma, mas não resolve o problema de forma tão elegante.

## Referências

- Boas práticas de connection pooling em bancos relacionais e distribuídos.
- Casos de falha clássicos de exaustão de conexões em arquiteturas de microsserviços.
