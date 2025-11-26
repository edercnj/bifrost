---
id: heimdall-discovery-service 
title: Heimdall 
type: Service-Spec 
version: 2.1.0 
tech_stack: [ "CDN (Cloudflare/AWS)", "Object Storage", "Go", "Crypto/Signing" ] 
domain: Edge-Integration 
owners: [ "Bifrost Platform Team" ] 
status: Draft
---
# 🦅 Heimdall

**Tipo:** Serviço de Infraestrutura / Discovery  
**Arquitetura:** Híbrida (CDN Static First + P2P Fallback)  
**Responsabilidade:** Fornecer a topologia de rede atualizada (Cell Map) de forma segura e assinada para os SDKs clientes.

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Cell Map / Topologia** | Arquivo JSON contendo endereços IPs/DNS das células (UBCs) ativas para um Merchant. |
| **Publisher** | Worker do Control Plane que escuta eventos do Brokkr e gera/assina os arquivos JSON. |
| **Seed Node** | Endereço DNS Rotativo (ex: seed-br.bifrost.io) gerenciado via GeoDNS, permitindo alteração dinâmica de IPs em caso de ataque. |
| **Map Signing** | Processo criptográfico onde o Publisher assina o JSON com uma chave privada para garantir que o mapa não foi adulterado na CDN. |
| **Sticky Strategy** | Estratégia de roteamento que tenta manter o cliente conectado à mesma célula para maximizar o cache local. |

---

## 1. Visão Geral e Propósito

O **Heimdall** é o componente responsável por garantir que o **Muninn SDK** saiba exatamente para onde rotear as transações.

Em vez de utilizar Load Balancers centralizados (que adicionam latência e SPOF), o Bifrost utiliza **Client-Side Load Balancing**. O Heimdall é a "Fonte da Verdade" que informa ao cliente qual é a sua Home Cell (Célula Preferencial) e quais são as Spare Cells (Células de Contingência).

### 1.1 Princípios de Design

1. **Alta Disponibilidade Extrema:** O serviço de discovery deve ser mais resiliente que o serviço transacional. Se o Heimdall cai, novos SDKs não "bootam".
2. **Segurança de Borda:** O mapa de rede não pode ser falsificado. Todo arquivo entregue deve possuir verificação de integridade (Anti-Tampering).
3. **Zero Human Touch:** A atualização da topologia é disparada automaticamente pelo **Brokkr**.

---

## 2. Arquitetura Híbrida (CDN + Fallback)

O Heimdall opera em um modelo de Resiliência em Camadas.

1. **Camada Primária (CDN):** Arquivos JSON estáticos hospedados em Object Storage (S3/Azure Blob) e distribuídos via Global CDN (Cloudflare/CloudFront). Esta camada absorve 99.9% do tráfego de leitura.
2. **Camada de Fallback (Peer-to-Peer):** Caso as CDNs globais falhem, as próprias Células (UBCs) possuem um endpoint de contingência (`/topology`) para servir o mapa.

### 2.1 Fluxo de Publicação Automatizada (The Publisher)

>Nota: Heimdall Publisher se beneficia de "Follower Reads" para agilizar a publicação. Como o cluster é esticado, uma instância do Heimdall Publisher rodando na Europa pode ler os dados de topologia diretamente do nó local do YugabyteDB Global (Europa), sem pagar latência de ir aos EUA, desde que aceite uma staleness de milissegundos (o que é aceitável para topologia DNS).

Ninguém edita arquivos JSON manualmente. O **Heimdall Publisher** é um worker no Control Plane que reage a eventos do Operador **Brokkr**.

```mermaid
sequenceDiagram
    autonumber
    participant BrokkrA as Brokkr (Stamp A - BR)
    participant BrokkrB as Brokkr (Stamp B)
    participant Pub as Heimdall Publisher
    participant KMS as Key Management (Private Key)
    participant Storage as Object Storage (Origin)
    participant CDN as Edge Network
    participant SDK as Muninn SDK

    %% MUDANÇA: Múltiplos Brokkrs reportam ao mesmo tempo
    Note over BrokkrA: UBC-05 Criada (Stamp A)
    BrokkrA->>Pub: Notify(Active, UBC-05, Region="sa-east-1")

    Note over Pub: Seleciona Chave: key-br-v1
    Pub->>KMS: Sign(JSON, KeyID="key-br-v1")

    Note over BrokkrB: UBC-51 Criada (Stamp B)
    BrokkrB->>Pub: Notify(Active, UBC-51)
    
    Note over Pub: 1. Agregação, Recálculo e Segurança
    Pub->>Pub: Consolida Células de todos os Stamps
    Pub->>Pub: Gera novo JSON Unificado (v56)
    
    Pub->>KMS: Sign(JSON_Hash)
    KMS-->>Pub: Assinatura Digital (Base64)
    Pub->>Pub: Anexa assinatura ao JSON
    
    Note over Pub: 2. Publicação (Multi-Cloud)
    par Upload e Purge
        Pub->>Storage: PUT /maps/merchant-{id}.json
        Pub->>CDN: POST /purge (Invalidate Cache)
    end
    
    Note over CDN: 3. Propagação Global (~30s)
    
    SDK->>CDN: GET /maps/merchant-{id}.json
    CDN-->>SDK: 200 OK (Novo Mapa Assinado)
    SDK->>SDK: VerifySignature(Public_Key)
```

## 3. Especificação da API (Contrato)

O SDK consome este contrato via HTTP GET. A segurança é baseada em integridade (assinatura), não em confidencialidade (o mapa de IPs não é segredo de estado, mas não pode ser alterado).

### 3.1 Endpoint Primário (CDN)

```http
GET [https://cdn.bifrost.io/v1/topology/](https://cdn.bifrost.io/v1/topology/){merchant_id}.json
```

### 3.2 Endpoint de Fallback (UBC Direta)

```http
GET https://{any-ubc-endpoint}/v1/topology?merchantId={merchant_id}
```

### 3.3 Estrutura do JSON (Response)

O payload inclui uma assinatura digital para evitar ataques de Man-in-the-Middle ou compromisso da CDN.

```json
{
  "meta": {
    "version": "2025-11-23-v55",
    "generated_at": "2025-11-23T14:00:00Z",
    "ttl_seconds": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "UBC-01",
    "region": "sa-east-1",
    "endpoint": "[https://ubc01.bifrost.api](https://ubc01.bifrost.api)",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "UBC-02",
      "endpoint": "[https://ubc02.bifrost.api](https://ubc02.bifrost.api)",
      "role": "failover_immediate"
    },
    {
      "id": "UBC-05",
      "endpoint": "[https://ubc05.bifrost.api](https://ubc05.bifrost.api)",
      "role": "disaster_recovery"
    }
  ],
  "integrity": {
    "alg": "ECDSA-SHA256",
    "key_id": "kid-2025-a",
    "signature": "MEUCIQD..." // Assinatura do conteúdo acima
  }
}
```

## 4. Comportamento do Cliente (SDK)

O SDK deve implementar a lógica de consumo de forma inteligente e segura.

### 4.1 Validação de Integridade (Security Check)

Antes de usar qualquer endereço IP listado no JSON, o SDK DEVE:

1. Calcular o hash do objeto JSON (excluindo o campo integrity).
2. Verificar a signature usando a Chave Pública do Bifrost (embarcada/hardcoded no SDK).
3. Se a assinatura for inválida, descartar o arquivo e acionar o modo Panic.

### 4.2 Máquina de Estados de Atualização

|Estado|Trigger|Ação do SDK|
|---|---|---|
|COLD BOOT|App Iniciando (Sem cache)        |"Bloqueante. Chama CDN. Valida Assinatura. Se falhar, tenta Fallback." |
|WARM BOOT|App Iniciando (Cache existe)     |"Usa Cache local. Agenda refresh assíncrono se cache_age > ttl."       |
|IDLE     |TTL Expirou                      |"Background. Faz chamada à CDN com header If-None-Match."              |
|PANIC    |5xx ou Assinatura Inválida       |"Bloqueante. Força download da origem ou Seeds, ignorando cache."      |

### 4.3 Lógica de Otimização (HTTP Caching)

O SDK DEVE utilizar ETag.

1. SDK envia: GET ... Header: If-None-Match: "v2025-11-23-build.892"
2. Se o mapa não mudou, CDN retorna: 304 Not Modified (Corpo vazio).
3. SDK renova o TTL localmente.

## 5. Resiliência e Bootstrapping

### 5.1 O Problema do "Ovo e Galinha"

Para conectar na UBC de Fallback, o SDK precisa de um endereço IP. Mas quem dá o IP é o Heimdall.

**Solução (Seed Nodes):** O SDK é compilado com uma lista de Seed Nodes (DNS Records, ex: seed-us.bifrost.io, seed-br.bifrost.io). Estes endereços apontam para Load Balancers regionais de baixa capacidade que servem apenas o endpoint /topology. Eles não processam transações.

**Arquitetura DNS-First:** Utilizamos registros DNS A rotativos com TTL curto (60s). Isso nos permite mudar o IP de destino dos Seed Nodes dinamicamente em caso de ataque, realizando um 'Sinkhole' do tráfego malicioso sem precisar atualizar o binário do app.

### 5.2 Diagrama de Fallback Total

```mermaid
flowchart TD
    Start(SDK Precisa de Topologia) --> TryCDN{Tentar CDN?}
    
    TryCDN -->|Sucesso 200 + Assinatura OK| SaveCache[Salva no Cache Local]
    TryCDN -->|Falha Rede / Assinatura Inválida| TrySeed{Tentar Seed Node?}
    
    TrySeed -->|Sucesso| GetFromUBC[UBC responde </br>Mapa Assinado]
    GetFromUBC --> SaveCache
    
    TrySeed -->|Falha| Error[Erro Fatal: </br>NO_NET_CONNECTION]
    
    SaveCache --> Ready(SDK Pronto para Transacionar)
```

### 5.3 Diagrama de cliente com Jitter

```mermaid
flowchart TD
    Start(App Start) --> TryCDN{GET CDN Success?}
    
    TryCDN -->|Yes 200 OK| Validate[Valida Assinatura Regional]
    Validate -->|OK| Ready(Pronto)
    
    TryCDN -->|No 5xx / Timeout| JitterLogic[🎲 Calcular Jitter]
    
    JitterLogic --> Wait{Sleep Random<br/>0..5000ms}
    Wait --> TrySeed{GET Seed Node?}
    
    TrySeed -->|Success| Validate
    TrySeed -->|Fail| Backoff[Exponential Backoff<br/>Wait 2s, 4s, 8s...]
    Backoff --> TrySeed
    
    style JitterLogic fill:#f9f,stroke:#333,stroke-width:2px
    style Wait fill:#fff3e0,stroke:#ff9800
```

## 6. Procedimentos Operacionais (DevOps)

### 6.1 Estratégia de Chaves (Blast Radius Containment)

Para mitigar o risco de comprometimento da Chave Privada do Publisher, abandonamos a "Chave Mestra Global" em favor de **Chaves Regionais Isoladas**.

* **Segregação:** O Publisher usa uma chave KMS distinta para cada região (ex: `signing-key-br`, `signing-key-eu`).
* **Mapas Locais:** O mapa de topologia da região `sa-east-1` é assinado *apenas* pela chave `signing-key-br`.
* **Verificação:** O SDK possui um *Keyring* (Chaveiro) de chaves públicas. Ao receber o mapa, ele verifica o header `kid` (Key ID) e usa a chave pública correspondente.
* **Cenário de Ataque:** Se um atacante roubar a chave do Brasil, ele só consegue falsificar rotas para usuários do Brasil. Usuários na Europa rejeitarão a assinatura (pois esperam a chave EU), contendo o dano.

### 6.2 Rotação de Chaves (Key Rotation)

O processo de rotação não exige atualização do App (Binary Update):

1. SRE gera novo par de chaves no KMS (`v2`).
2. O Publisher passa a assinar novos mapas com `v2`.
3. O JSON de Topologia inclui, durante um período de transição, a URL para buscar a nova Chave Pública (assinada pela chave antiga ou via canal seguro Seed).

### 6.3 Comandos de Emergência

Como invalidar um mapa corrompido ou sob ataque? O operador executa o comando no Control Plane:

```shell
bifrost-cli topology rebuild --merchant={id} --force-purge --rotate-keys
```

Isso dispara o pipeline do Heimdall Publisher instantaneamente, gerando novos mapas e invalidando o cache da CDN.

### 6.4 Monitoramento

O SDK deve reportar métricas de discovery_source:

* cdn_hit: Sucesso via CDN.
* cdn_miss: Sucesso via CDN após atualização.
* integrity_error: Alerta Crítico de Segurança (Possível ataque Man-in-the-Middle ou arquivo corrompido).
* fallback_usage: Alerta Crítico de Infraestrutura (CDN fora do ar).
