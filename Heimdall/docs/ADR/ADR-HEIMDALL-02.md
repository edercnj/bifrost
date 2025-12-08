---
id: ADR-HEIMDALL-02
title: Arquitetura Híbrida CDN Static First com Fallback P2P em Cells
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

O serviço de discovery precisa ser extremamente resiliente: se o Heimdall falha, novos SDKs não conseguem carregar topologia, bloqueando transações de novos dispositivos. Ao mesmo tempo, a grande maioria dos acessos ao mapa de topologia são **leituras idempotentes** e podem ser servidas de forma cacheável.

Era necessário definir a topologia física de distribuição do Cell Map, equilibrando:

- Latência de leitura.
- Tolerância a falhas de provider (CDN, rede, data center).
- Custo operacional. fileciteturn5file0L37-L63

## Decisão

Adotar uma **Arquitetura Híbrida (CDN + Fallback P2P)**:

- **Camada Primária (CDN Static First):**

  - O Cell Map é um arquivo JSON estático armazenado em Object Storage (S3/Azure Blob) e distribuído por CDN global (Cloudflare/CloudFront).
  - Essa camada atende ~99,9% do tráfego de leitura.

- **Camada de Fallback (Peer-to-Peer via Cells):**
  - Cada Cell expõe um endpoint `/topology` capaz de servir o mesmo mapa assinado.
  - Em falhas massivas da CDN, o SDK pode consultar diretamente uma Cell para obter topologia.
    fileciteturn5file0L37-L63

> Ambientes dev/CI: usar **LocalStack** como origem S3 compatível para armazenar o Cell Map (mock AWS), conforme [ADR-BIFROST-23](../../Bifrost/ADR/ADR-BIFROST-23.md). CDN pode ser mock/noop.

## Consequências

### Positivas

- Altíssima disponibilidade: mesmo com falhas em CDN/Storage, a malha de Cells consegue servir topologia.
- Baixo custo e latência na operação normal (CDN cache global de objetos estáticos).
- Reduz carga no Control Plane e no próprio Heimdall, que atua como Publisher, não como servidor de leitura.

### Negativas

- Implementação mais complexa: é preciso garantir consistência entre o mapa servido pela CDN e o mapa servido pelas Cells.
- Fallback P2P aumenta a superfície de operação (as Cells passam a servir também discovery).

## Alternativas Consideradas

- **Somente CDN:** mais simples, mas falhas sistêmicas de CDN deixariam o sistema sem discovery.
- **Somente API dinâmica via Heimdall online:** cada lookup exigiria um serviço sempre online, com custo de latência maior e mais pontos de falha.

## Referências

- Padrões de uso de Object Storage + CDN para configuração distribuída.
- Resiliência em camadas (multi-tier resilience) em sistemas de grande escala.
