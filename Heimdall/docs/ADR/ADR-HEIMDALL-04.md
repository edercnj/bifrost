---
id: ADR-HEIMDALL-04
title: Representar Topologia como Documento JSON Assinado Consumido via HTTP GET
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

O contrato que descreve topologia (Cell Map) precisa ser:

- Simples de distribuir globalmente.
- Cacheável por CDNs.
- Fácil de consumir por SDKs em múltiplas linguagens e plataformas (Mobile, POS, Backend).

Era preciso escolher entre formatos binários (ex.: Protobuf/gRPC), APIs REST dinâmicas ou objetos estáticos (JSON) servidos por HTTP. fileciteturn5file0L96-L137

## Decisão

Representar a topologia como um **documento JSON assinado** consumido via HTTP GET:

- **Endpoint primário (CDN):**  
  `GET https://cdn.bifrost.io/v1/topology/{merchant_id}.json`

- **Endpoint de fallback (Cell):**  
  `GET https://{any-cell-endpoint}/v1/topology?merchantId={merchant_id}`

- O JSON contém metadados (versão, TTL, estratégia), Home Cell, Spare Cells e bloco de **integrity** com `alg`, `key_id` e `signature`. fileciteturn5file0L96-L137

> Dev/CI: armazenar/servir o JSON via **LocalStack** (mock S3) conforme [ADR-BIFROST-23](../../Bifrost/ADR/ADR-BIFROST-23.md); CDN pode ser mock/noop.

A segurança foca em **integridade**, não em confidencialidade (os endpoints de Cell não são considerados segredos de Estado).

## Consequências

### Positivas

- Fácil de cachear em CDNs e proxies HTTP (suporte nativo a ETag, TTL, etc.).
- SDKs em qualquer linguagem conseguem consumir o contrato sem dependência de runtime gRPC.
- Se integra bem ao modelo de publicação via Object Storage (arquivos estáticos).

### Negativas

- JSON é menos eficiente em tamanho e parsing que formatos binários como Protobuf.
- A versão do contrato deve ser gerida cuidadosamente (alterações de campos exigem compatibilidade retroativa).

## Alternativas Consideradas

- **API gRPC com métodos de discovery:** mais eficiente, porém não se encaixa tão bem no modelo CDN Static First.
- **Configuração embarcada no SDK (sem HTTP):** não atenderia o requisito de dinamismo e auto-atualização da topologia.

## Referências

- Padrões de entrega de configuração via JSON em CDNs (LaunchDarkly, Firebase Remote Config-like).
- Boas práticas de versionamento de contratos JSON.
