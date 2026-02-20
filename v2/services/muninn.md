---
service: muninn
version: v5.0
runtime: Kotlin (Android), Swift (iOS), C++ (embedded), Node.js (web)
location: Device (client-side)
domain: Edge
---

# Muninn — Client SDK

## Objetivo

SDK inteligente que roda no dispositivo do cliente (terminal POS, app mobile). Responsável por roteamento client-side (CSLB), validação de mapas de topologia assinados, e estabelecimento de mTLS.

## Responsabilidades

- Client-Side Load Balancing (CSLB) — resolve o destino da transação no dispositivo.
- Consulta e cache local de mapas de topologia do [Heimdall](heimdall.md).
- Validação de assinatura dos mapas (ES256, chave pública do [Svalinn](svalinn.md) embarcada).
- Estabelecimento de mTLS com o Home Cell (certificado emitido pelo [Svalinn](svalinn.md)).
- Failover automático da Home Cell para Spare Cells (header `x-failover-origin`).
- Coleta de dados de telemetria (geo, device, network) para enriquecimento.
- Fallback: se Heimdall indisponível, usa último mapa cacheado localmente. Se TTL expirou, tenta Anycast DNS.

## Stack Tecnológico

| Componente         | Tecnologia                        | Detalhes                                            |
| :----------------- | :-------------------------------- | :-------------------------------------------------- |
| **Plataformas**    | Kotlin (Android), Swift (iOS), C++ (embedded), Node.js (web) | Cobertura multi-plataforma                          |
| **Segurança**      | mTLS + Secure Enclave             | Par de chaves gerado no Secure Enclave do dispositivo |
| **Cache local**    | Storage nativo do dispositivo     | Mapas de topologia cacheados com TTL                 |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Edge-First:** toda inteligência de roteamento está no SDK, não em load balancers centralizados.
- **CSLB (Client-Side Load Balancing):** SDK decide para qual Cell enviar a transação.
- **Failover automático:** se Home Cell não responde, SDK redireciona para Spare Cells.

## Interfaces

### Expõe (Provides)

Nada (é um SDK client-side).

### Consome (Requires)

| Origem   | Endpoint                                   | Protocolo  | Propósito                        |
| :------- | :----------------------------------------- | :--------- | :------------------------------- |
| [Heimdall](heimdall.md) | `GET /api/v1/topology/merchants/{id}`       | HTTPS GET  | Mapa de topologia assinado       |
| [Svalinn](svalinn.md)  | Certificado X.509 (ativação do dispositivo) | mTLS       | Device Identity                  |
| [Huginn](huginn.md)   | `POST /api/v1/authorize` (via Gateway)      | HTTPS+mTLS | Transação de pagamento            |

## Fluxo Principal

1. SDK consulta [Heimdall](heimdall.md) → recebe mapa de topologia (Home Cell + Spare Cells, assinado ES256).
2. SDK valida assinatura com chave pública embarcada.
3. SDK envia transação para Home Cell via mTLS.
4. Se Home Cell falha → failover para Spare Cells com `x-failover-origin`.
5. Se Heimdall indisponível → usa mapa cacheado (respeitando TTL) → último recurso: Anycast DNS.

## Dependências

### Hard (Obrigatórias)

- [Heimdall](heimdall.md) (descoberta de topologia)
- [Svalinn](svalinn.md) (certificado para mTLS)

### Soft (Degradáveis)

- [Heimdall](heimdall.md) (usa cache local de mapas)

## Localização

No **dispositivo do cliente** (terminal POS, app mobile, web). Não roda em infraestrutura Bifrost.
