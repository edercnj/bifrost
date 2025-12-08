---
id: ADR-BIFROST-13
title: Abordagem Contract-First com gRPC/Protobuf para Pagamentos e Discovery
status: Accepted
date: 2025-11-25
deciders: ["Bifrost Platform Team"]
---

## Contexto

A plataforma envolve diversos times, linguagens e componentes (SDKs, serviços internos, conectores), o que torna fácil surgir acoplamentos frágeis se contratos forem definidos apenas por convenção ou documentação textual.

Para permitir geração de código por IA e por ferramentas tradicionais, os contratos precisam ser formais, versionáveis e estáveis. fileciteturn3file0L330-L372

## Decisão

Adotar uma abordagem **Contract‑First** com **gRPC/Protobuf** para as principais interfaces:

- **PaymentGateway (SDK → Huginn):**
  - Métodos Authorize, Confirm, Cancel, Reverse.
  - Mensagens com campos explicitamente tipados (tenant_id, merchant_id, device_id, amount etc.). fileciteturn3file0L330-L372
- **CellDiscovery (SDK → Control Plane/Heimdall):**
  - ResolveCell retornando URL base do Huginn e identificação da Cell.
    fileciteturn3file0L372-L401

## Consequências

### Positivas

- Geração automática de SDKs e stubs de servidor em múltiplas linguagens.
- Base clara para ferramentas de IA gerarem código e testes.
- Evolução segura via versionamento de contratos (pacotes v1, v2 etc.).

### Negativas

- Introduz disciplina adicional na evolução de contratos (evitar _breaking changes_).
- Requer alinhamento de pipelines de CI/CD para conferir compatibilidade de contratos.

## Alternativas Consideradas

- **APIs REST/JSON ad hoc:** mais flexíveis, porém com menos rigidez de contrato e geração automática.
- **Mensageria pura sem contratos explícitos (ex.: Kafka topics genéricos):** exigiria outra abordagem de schema (Avro, Protobuf em tópicos) e não resolve diretamente os fluxos síncronos de autorização.

## Referências

- gRPC — documentação oficial e guias de design de APIs.
- Padrões de Contract‑First em arquiteturas de microsserviços.
