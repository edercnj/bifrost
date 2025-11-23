---
id: heimdall-discovery-service 
title: Heimdall Discovery Service (Topology & Routing) 
type: Service-Spec 
version: 1.0.0 
tech_stack: [ "CDN", "Object Storage", "Go", "Edge Computing" ] 
domain: Edge-Integration 
owners: [ "Bifrost Platform Team" ] 
status: Draft
---
# 🦅 Heimdall Discovery Service

Tipo: Serviço de Infraestrutura / Discovery

Arquitetura: Híbrida (CDN Static First + P2P Fallback)

Responsabilidade: Fornecer a topologia de rede atualizada (Cell Map) para os SDKs clientes.

## 1. Visão Geral e Propósito

O Heimdall é o componente responsável por garantir que o Bifrost Smart SDK saiba exatamente para onde rotear as transações.

Em vez de utilizar Load Balancers centralizados (que adicionam latência e SPOF), o Bifrost utiliza Client-Side Load Balancing. O Heimdall é a "Fonte da Verdade" que informa ao cliente qual é a sua Home Cell (Célula Preferencial) e quais são as Spare Cells (Células de Contingência).

### 1.1 Princípios de Design

1. Alta Disponibilidade Extrema: O serviço de discovery deve ser mais resiliente que o serviço transacional. Se o Heimdall cai, novos SDKs não "bootam".
Latência Zero no Hot-Path: A consulta de topologia não deve ocorrer durante a transação financeira.
Zero Human Touch: A atualização da topologia deve ser automática, baseada no estado real da infraestrutura.

## 2. Arquitetura Híbrida (CDN + Fallback)

O Heimdall opera em um modelo de Resiliência em Camadas.

1. Camada Primária (CDN): Arquivos JSON estáticos hospedados em Object Storage (S3/Azure Blob) e distribuídos via Global CDN (Cloudflare/CloudFront/Akamai).
2. Camada de Fallback (Peer-to-Peer): Caso as CDNs globais falhem, as próprias Células (UBCs) possuem um endpoint de contingência (/topology) para servir o mapa.

### 2.1 Fluxo de Publicação Automatizada (The Publisher)

Ninguém edita arquivos JSON manualmente. O Heimdall Publisher é um worker no Control Plane que reage a eventos de infraestrutura.

```mermaid
sequenceDiagram
    autonumber
    participant K8s as Infra Orchestrator
    participant Pub as Heimdall Publisher
    participant Storage as Object Storage (Origin)
    participant CDN as Edge Network
    participant SDK as Bifrost Client

    Note over K8s: Evento: UBC-05 Provisionada (Region: Sul)
    K8s->>Pub: Notify(New_Cell_Active, UBC-05)
    
    Note over Pub: 1. Recálculo de Topologia
    Pub->>Pub: Identifica Merchants afetados
    Pub->>Pub: Gera novos JSONs (v56)
    
    Note over Pub: 2. Publicação (Multi-Cloud)
    par Upload e Purge
        Pub->>Storage: PUT /maps/merchant-{id}.json
        Pub->>CDN: POST /purge (Invalidate Cache)
    end
    
    Note over CDN: 3. Propagação Global (~30s)
    
    SDK->>CDN: GET /maps/merchant-{id}.json
    CDN-->>SDK: 200 OK (Novo Mapa com UBC-05)
```

## 3. Especificação da API (Contrato)

O SDK consome este contrato via HTTP GET.

### 3.1 Endpoint Primário (CDN)

```http
GET https://cdn.bifrost.io/v1/topology/{merchant_id}.json
```

### 3.2 Endpoint de Fallback (UBC Direta)

```http
GET https://{any-ubc-endpoint}/v1/topology?merchantId={merchant_id}
```

### 3.3 Estrutura do JSON (Response)

```json
{
  "meta": {
    "version": "2025-11-23-build.892",
    "generated_at": "2025-11-23T14:00:00Z",
    "ttl_seconds": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "UBC-01",
    "region": "sa-east-1",
    "endpoint": "https://ubc01.bifrost.api",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "UBC-02",
      "endpoint": "https://ubc02.bifrost.api",
      "role": "failover_immediate"
    },
    {
      "id": "UBC-05",
      "endpoint": "https://ubc05.bifrost.api",
      "role": "disaster_recovery"
    }
  ]
}
```

## 4. Comportamento do Cliente (SDK)

O SDK deve implementar a lógica de consumo de forma inteligente para economizar bateria e dados.

### 4.1 Máquina de Estados de Atualização

|Estado|Trigger|Ação do SDK|
|---|---|---|
|COLD BOOT|App Iniciando (Sem cache)|"Bloqueante. Chama CDN. Se falhar, tenta Fallback. Se falhar, Fatal Error."|
|WARM BOOT|App Iniciando (Cache existe)|Usa Cache local. Agenda refresh assíncrono se cache_age > ttl.|
|IDLE|TTL Expirou|Background. Faz chamada à CDN com header If-None-Match.|
|PANIC|Todas as Células retornando 5xx|Bloqueante. Força download ignorando cache e tenta conectar novamente.|

### 4.2 Lógica de Otimização (HTTP Caching)

O SDK DEVE utilizar ETag.

1. SDK envia: GET ... Header: If-None-Match: "v2025-11-23-build.892"
2. Se o mapa não mudou, CDN retorna: 304 Not Modified (Corpo vazio).
3. SDK renova o TTL localmente.

## 5. Resiliência e Bootstrapping

### 5.1 O Problema do "Ovo e Galinha"

Para conectar na UBC de Fallback, o SDK precisa de um endereço IP. Mas quem dá o IP é o Heimdall.

**Solução:** O SDK é compilado com uma lista de Seed Nodes rotativos (DNS Records) que apontam para Load Balancers regionais de baixa capacidade, usados apenas para "primeiro contato".

### 5.2 Diagrama de Fallback Total

```mermaid
flowchart TD
    Start(SDK Precisa de Topologia) --> TryCDN{Tentar CDN?}
    
    TryCDN -->|Sucesso| SaveCache[Salva no Cache Local]
    TryCDN -->|Falha/Timeout| TrySeed{Tentar Seed Node?}
    
    TrySeed -->|Sucesso| GetFromUBC[UBC responde Mapa da RAM]
    GetFromUBC --> SaveCache
    
    TrySeed -->|Falha| Error[Erro Fatal: NO_NET_CONNECTION]
    
    SaveCache --> Ready(SDK Pronto para Transacionar)
```

## 6. Procedimentos Operacionais (DevOps)

Como invalidar um mapa corrompido?
Em caso de emergência (ex: mapa apontando para célula inexistente), o operador executa o comando no Control Plane:

```shell
bifrost-cli topology rebuild --merchant={id} --force-purge
```

Isso dispara o pipeline do Heimdall Publisher instantaneamente.

**Monitoramento**
O SDK deve reportar métricas de discovery_source:

- cdn_hit: Sucesso via CDN.
- cdn_miss: Sucesso via CDN após atualização.
- fallback_usage: Alerta Crítico (Indica que a CDN está fora).
