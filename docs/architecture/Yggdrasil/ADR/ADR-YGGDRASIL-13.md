---
id: ADR-YGGDRASIL-13
title: Contratos gRPC Internos (EventStore e ContextLoader) entre Huginn e Sidecar
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Huginn Team" ]
---

## Contexto

Para que o Huginn interaja com o Yggdrasil de forma consistente e independente do banco subjacente, é necessário um contrato bem definido para:

- Publicação de eventos (writes).
- Leitura de projeções (reads).
- Carregamento de contexto de pagamento (Merchant + Terminal + flags).

O documento especifica serviços gRPC `EventStore` e `ContextLoader` em Protobuf, com mensagens como `PublishEvent`, `GetProjection` e `GetPaymentContext`. fileciteturn11file0

## Decisão

Definir a API interna entre Huginn e Sidecar como gRPC/Protobuf, com os serviços principais:

- **EventStore:**
  - `PublishEvent(PublishEventRequest)`: escreve eventos com controle de versão otimista (`expected_version`).
  - `GetProjection(GetProjectionRequest)`: recupera o estado consolidado de uma transação, com opção `consistent_read`.

- **ContextLoader:**
  - `GetPaymentContext(GetContextRequest)`: carrega de uma vez só MerchantConfig, TerminalConfig e flag `is_offline_mode`, evitando N+1 queries do lado do Huginn.

Esses contratos abstraem detalhes de banco, sharding e cache, expondo apenas operações de alto nível orientadas a eventos e contexto.

## Consequências

### Positivas

- Fornece uma interface estável para o Huginn, mesmo se o plano de dados evoluir.
- Facilita geração de clients e uso de tipos fortemente tipados via Protobuf.
- Centraliza lógica de concorrência, idempotência e cache no Sidecar.

### Negativas

- Introduz mais um layer de contratos internos para manter (versões, compatibilidade).
- Requer que times de aplicação pensem em termos de eventos/projeções, não em SQL direto.

## Alternativas Consideradas

- **Expor o banco diretamente via driver SQL**: maior liberdade, porém sem abstração de sharding/caching.
- **API REST interna em vez de gRPC**: mais simples de debugar via HTTP, mas menos eficiente e com contratos menos rígidos.

## Referências

- Padrões de API interna baseada em gRPC/Protobuf em plataformas de alta escala.
- Boas práticas em CQRS/Event Sourcing com serviços de Event Store dedicados.
