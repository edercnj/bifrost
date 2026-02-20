---
service: heimdall
version: v5.0
runtime: Java 21 / Quarkus 3.x
location: Stamp-MGMT
domain: Control Plane
---

# Heimdall — Discovery Service

## Objetivo

Serviço de descoberta que expõe mapas de topologia via API REST. É a ponte entre [Vanir](vanir.md) (fonte de verdade) e [Muninn](muninn.md) (SDK). Mapas são assinados pelo [Svalinn](svalinn.md) para garantir integridade.

## Responsabilidades

- Servir mapas de topologia (Home Cell + Spare Cells) para o [Muninn](muninn.md) SDK.
- Consultar [Vanir](vanir.md) para dados de topologia atualizados.
- Cachear mapas em Dragonfly do Stamp para performance (instância compartilhada com [Huginn](huginn.md)).
- Solicitar assinatura dos mapas ao [Svalinn](svalinn.md) (ES256).
- Consumir eventos de topologia do Kafka (`bifrost.topology.*`) para atualizar cache proativamente.
- Suportar versionamento de mapas (`version`, `ttl_seconds`) com rollback.

## Stack Tecnológico

| Componente    | Tecnologia                | Detalhes                                             |
| :------------ | :------------------------ | :--------------------------------------------------- |
| **Runtime**   | Java 21 / Quarkus 3.x     | Serviço REST stateless.                              |
| **Cache**     | Dragonfly (RESP, por Stamp) | Mesma instância do Stamp (compartilhada com Huginn). Mapas de topologia cacheados. TTL configurável. |
| **Mensageria** | Kafka Global (KRaft)     | Consome `bifrost.topology.*`: `CellUp`, `CellDown`, `HomeAssigned`. |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Cache de topologia:** Heimdall mantém uma versão cacheada e assinada dos dados de topologia do Vanir.
- **Cache-aside:** consulta Dragonfly primeiro, fallback para Vanir, cachea resultado.
- **Signed Maps:** integridade dos mapas garantida por assinatura ES256 do Svalinn.

## Interfaces

### Expõe (REST/JSON)

| Endpoint                                     | Método | Descrição                        | SLO Latência (p95) | SLO Disponibilidade |
| :------------------------------------------- | :----- | :------------------------------- | :------------------ | :------------------ |
| `/api/v1/topology/merchants/{merchant_id}`   | GET    | Mapa de topologia assinado       | < 50ms (global)     | 99.99%              |

Payload: JSON assinado com `home_cell`, `spare_cells`, `ttl_seconds`, `strategy`, `integrity` (alg, kid, signature, issued_at, expires_at).

### Consome (Requires)

| Origem    | Interface                       | Propósito                          |
| :-------- | :------------------------------ | :--------------------------------- |
| [Vanir](vanir.md)     | REST API                        | Dados de topologia (fonte de verdade) |
| [Svalinn](svalinn.md)   | REST API                        | Assinatura ES256 dos mapas         |
| Kafka     | `bifrost.topology.*` events     | Atualização proativa de cache      |
| Dragonfly | RESP                            | Cache de mapas                     |

## Métricas e Alertas

| Métrica                               | Warning | Critical | Ação                            |
| :------------------------------------ | :------ | :------- | :------------------------------ |
| `dragonfly_keyspace_hits / (h + m)`   | < 70%   | < 50%    | TTL muito curto ou cache pequeno |

## Dependências

### Hard (Obrigatórias)

- [Vanir](vanir.md) (fonte de verdade)
- [Svalinn](svalinn.md) (assinatura)
- Dragonfly do Stamp (cache compartilhado)

### Soft (Degradáveis)

- Kafka Global (atualização proativa — sem ele, funciona por polling/TTL)

## Localização

**Stamp-MGMT** (Nível 2 — Control Plane Global). CDN opcional como camada de edge.
