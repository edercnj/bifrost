---
id: heimdall-discovery
title: Heimdall
type: Component-Architecture
version: 2.1.0
compatibility: ["muninn-v2.1", "brokkr-v2.1"]
tech_stack: ["Go 1.21", "Cloudflare CDN", "AWS S3", "ECDSA P-256"]
domain: Edge-Networking
owners: ["Bifrost Platform Team"]
status: Draft
---

# 🦅 Heimdall

**Tipo:** Documento de Arquitetura de Componente (CAD)
**Versão:** 2.1.0
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo               | Definição                                                                                                                                          |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Heimdall**        | O "Vigia". Serviço de descoberta responsável por manter e distribuir o mapa da topologia de rede para os clientes.                                 |
| **Topology Map**    | Artefato JSON assinado contendo a lista de Células (UBCs) ativas e seus endereços, personalizado por Merchant.                                     |
| **Publisher**       | Worker do Control Plane que escuta eventos de infraestrutura (do Brokkr) e gera/assina os mapas estáticos.                                         |
| **Seed Node**       | Endereço DNS de "último recurso" (ex: `seed-br.bifrost.io`) que aponta para um cluster de emergência, usado para bootstrapping quando a CDN falha. |
| **Keyring**         | Conjunto de chaves públicas embarcadas no SDK ou obtidas dinamicamente, usadas para validar a assinatura dos mapas.                                |
| **Sticky Strategy** | Política de roteamento que fixa um cliente a uma Célula específica para maximizar a eficiência do cache L1/L2.                                     |
| **Sinkhole**        | Técnica de mitigação de ataques onde o tráfego malicioso é desviado via DNS para um "buraco negro" ou cluster de análise.                          |
| **UBC**             | **Unified Business Cell**. A unidade atômica de escala do Bifrost, contendo toda a infraestrutura necessária para um Tenant.                       |
| **Merchant**        | O cliente final (Lojista/Tenant) que utiliza a plataforma. Cada Merchant possui um ID único e é roteado para uma Célula específica.                |
| **Muninn SDK**      | Biblioteca cliente inteligente (disponível para iOS, Android e Web/JS) que implementa a lógica de descoberta e roteamento _client-side_.           |
| **Brokkr**          | Operador Kubernetes responsável pelo ciclo de vida das Células. Ele notifica o Heimdall sobre a criação ou destruição de infraestrutura.           |
| **Control Plane**   | Cluster de gerenciamento centralizado onde rodam os componentes globais (Sindri, Heimdall Publisher) e não processa transações de negócio.         |
| **Cold Boot**       | Inicialização do App sem cache prévio. O SDK precisa buscar o mapa na CDN ou Seed Nodes.                                                           |
| **Warm Boot**       | Inicialização com cache válido em disco. O SDK usa o mapa local imediatamente, verificando atualizações em background (stale-while-revalidate).    |

---

## 1. Sumário Executivo

O **Heimdall** é o componente que materializa a visão de "Inteligência na Borda" do Bifrost. Na mitologia nórdica, Heimdall é o guardião que tudo vê, vigiando a ponte Bifrost contra invasores. Analogamente, este serviço possui a **onisciência da infraestrutura**: ele sabe exatamente onde cada Célula (UBC) está, se está saudável e qual é a melhor rota para alcançá-la.

Diferente de arquiteturas tradicionais que dependem de Load Balancers de Hardware (F5, ALB) — que introduzem latência, custo e Pontos Únicos de Falha (SPOF) —, o Heimdall habilita o padrão **Client-Side Load Balancing**. Ele entrega ao **Muninn SDK** um "mapa do tesouro" (Topology Map) assinado criptograficamente.

A arquitetura é **Híbrida e Assimétrica**:

1. **Leitura Massiva (The Edge):** Os mapas são arquivos estáticos JSON distribuídos via CDN Global, garantindo latência de milissegundos e custo próximo a zero para bilhões de requisições.
2. **Escrita Controlada (The Core):** A atualização é gerada centralmente pelo **Publisher**, reagindo a eventos de provisionamento do orquestrador **Brokkr**.

Esta abordagem remove o "Middleman" da transação crítica, permitindo que o App do cliente conecte diretamente na Célula de processamento, reduzindo hops de rede e aumentando a disponibilidade global.

---

## 2. Stack Tecnológico

O Heimdall prioriza tecnologias de distribuição estática e criptografia padrão de mercado para garantir segurança e escala infinita.

| Domínio          | Componente           | Tecnologia / Padrão         | Justificativa Arquitetural                                                                           |
| :--------------- | :------------------- | :-------------------------- | :--------------------------------------------------------------------------------------------------- |
| **Core**         | **Publisher Worker** | **Go (Golang) 1.21**        | Alta concorrência para processar eventos de milhares de células e regenerar JSONs rapidamente.       |
| **Distribution** | **Primary Layer**    | **Cloudflare CDN (API v4)** | Cache agressivo na borda. O mapa é tratado como conteúdo estático com TTL curto.                     |
|                  | **Origin Storage**   | **AWS S3 (SDK v2)**         | Armazenamento durável e barato para a "Fonte da Verdade" dos arquivos gerados.                       |
| **Security**     | **Signing**          | **ECDSA P-256 (SHA-256)**   | Curva elíptica para assinaturas digitais rápidas e pequenas, verificáveis em dispositivos móveis.    |
|                  | **Key Mgmt**         | **AWS KMS** (Padrão)        | Gestão do ciclo de vida das chaves privadas (Rotação e Auditoria). HashiCorp Vault como alternativa. |
| **Resilience**   | **Fallback**         | **Seed Nodes (GeoDNS)**     | Infraestrutura DNS pura para garantir o "Ovo e a Galinha" (Bootstrapping inicial).                   |
| **Messaging**    | **Event Bus**        | **RabbitMQ 3.13.x**         | Transporte de eventos de infraestrutura (`CellUp`, `CellDown`) do Brokkr para o Publisher.           |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A construção do Heimdall é guiada por três decisões fundamentais (ADRs) que moldam sua estrutura:

1. **Integridade sobre Confidencialidade ([ADR-02]):** Não nos importamos se alguém ler o mapa de IPs (é público), mas é catastrófico se alguém _alterá-lo_. Por isso, focamos em Assinatura Digital e não em Encriptação do payload.
2. **Disponibilidade sobre Consistência ([ADR-09]):** É preferível que o cliente use um mapa "velho" (de 1 minuto atrás) e consiga transacionar, do que falhar porque o serviço de Discovery está fora. O uso de CDN e Cache Local reflete isso.
3. **Segregação de Blast Radius ([ADR-07]):** O compromisso de uma chave de assinatura não pode afetar o sistema global. Usamos chaves regionais isoladas.

### 3.2 Diagrama de Contexto (C4 Nível 1)

O Heimdall atua como o desacoplador entre a volatilidade da infraestrutura (Células nascendo e morrendo) e a estabilidade necessária ao Cliente.

```mermaid
C4Context
    title Diagrama de Contexto - Heimdall Discovery

    Person(shopper, "Portador/Device", "App com Muninn SDK")

    System_Boundary(heimdall_boundary, "Heimdall Discovery") {
        System(cdn, "Global CDN", "Distribuição de Mapas Estáticos")
        System(publisher, "Heimdall Publisher", "Gerador de Topologia")
        System(seeds, "Seed Nodes", "DNS Fallback Cluster")
    }

    System_Ext(brokkr, "Brokkr Operator", "Orquestrador de Infra")
    System_Ext(kms, "KMS", "Gestão de Chaves")
    System_Ext(storage, "Object Storage", "S3 Bucket")

    Rel(shopper, cdn, "1. Busca Mapa", "HTTPS/GET")
    Rel(shopper, seeds, "2. Fallback", "HTTPS/GET")

    Rel(brokkr, publisher, "Notifica Mudança", "gRPC/Event")
    Rel(publisher, kms, "Assina JSON", "API")
    Rel(publisher, storage, "Grava Mapa", "S3 API")
    Rel(publisher, cdn, "Purge Cache", "API")
```

### 3.4 Arquitetura de Segurança

A segurança do Heimdall é baseada na premissa de que a rede de distribuição (CDN) é não-confiável e pública. A confiança reside na criptografia, não no transporte.

#### Modelo de Assinatura

- **Algoritmo:** ECDSA P-256 com SHA-256. Escolhido por oferecer segurança equivalente a RSA-3072 com chaves muito menores (64 bytes vs 384 bytes), ideal para mobile.
- **Payload:** O JSON inteiro é hasheado e assinado. A assinatura é anexada no campo `integrity.signature`.

#### Gestão de Chaves (Key Management)

- **Isolamento Regional:** Cada região geográfica (ex: `us-east-1`, `sa-east-1`) possui seu próprio par de chaves. O comprometimento da chave da América do Sul não afeta a Europa.
- **Chain of Trust:** O SDK possui embarcado ("pinned") apenas a chave raiz ou um conjunto inicial de chaves públicas.
- **Rotação:** Quando o Publisher rotaciona uma chave, ele assina a nova chave pública com a chave antiga. O SDK, ao ver um `kid` (Key ID) desconhecido, busca a nova chave e valida essa "cadeia de confiança" antes de aceitá-la.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.0 Visão Geral do Fluxo de Dados

O fluxo de informação flui do "Centro" (Control Plane) para a "Borda" (CDN/Clientes). Não existe fluxo reverso; o Heimdall não recebe dados dos clientes.

```mermaid
graph LR
    subgraph Control_Plane ["🧠 Control Plane"]
        Brokkr[🔨 Brokkr] -- "Event: Cell Created" --> Queue[Kafka/Queue]
        Queue --> Publisher[🦅 Heimdall Publisher]
        Publisher -- "Sign(Hash)" --> KMS[🔑 KMS Regional]
    end

    subgraph Storage_Layer ["💾 Storage Layer"]
        Publisher -- "Upload JSON" --> S3[Bucket S3]
    end

    subgraph Edge_Layer ["🌍 Edge Layer"]
        S3 -.-> Origin_Fetch
        CDN[☁️ Cloudflare] -- "Cache Hit" --> SDK[📱 Muninn SDK]
    end

    Publisher -- "Invalidate" --> CDN
```

### 4.1 Fluxo de Publicação de Topologia (The Publisher)

Este processo ocorre sempre que o **Brokkr** escala a infraestrutura (ex: cria uma nova Célula para Black Friday). O objetivo é propagar a nova rota em segundos.

```mermaid
sequenceDiagram
    autonumber
    participant Brokkr as 🔨 Brokkr
    participant Pub as 🦅 Publisher
    participant KMS as 🔑 KMS
    participant S3 as 💾 S3
    participant CDN as ☁️ CDN

    Note over Brokkr: Nova Célula UBC-99 provisionada
    Brokkr->>Pub: Event(CellUp, Region="us-east-1")

    Note right of Brokkr: Schema do Evento (Kafka/gRPC):<br/>{<br/>  "event_type": "CELL_UP",<br/>  "cell_id": "UBC-99",<br/>  "region": "us-east-1",<br/>  "endpoint": "https://ubc99.api.bifrost.io",<br/>  "timestamp": "2023-10-27T10:00:00Z"<br/>}

    Note over Pub: 1. Recálculo
    Pub->>Pub: Carrega Topologia Atual
    Pub->>Pub: Adiciona UBC-99 à lista
    Pub->>Pub: Gera JSON v56

    Note over Pub: 2. Segurança (ADR-02)
    Pub->>KMS: Sign(Hash(JSON), KeyID="us-key-v1")
    KMS-->>Pub: Signature (Base64)

    Note over Pub: 3. Publicação (ADR-08)
    par Publicação e Invalidação
        Pub->>S3: PUT /maps/merchant-A.json
    and
        Pub->>CDN: Purge Cache
        Note right of CDN: Cache invalidado.<br/>Próximo request buscará do S3.
    end
```

#### Detalhe da Assinatura Digital

```mermaid
sequenceDiagram
    autonumber
    participant Pub as "🦅 Publisher"
    participant Hash as "⚙️ Hasher (SHA256)"
    participant KMS as "🔑 KMS (Signer)"
    participant SDK as "📱 SDK (Verifier)"

    Note over Pub: 1. Preparação
    Pub->>Hash: ComputeHash(JSON Payload)
    Hash-->>Pub: Digest (32 bytes)

    Note over Pub: 2. Assinatura (ADR-02)
    Pub->>KMS: Sign(Digest, KeyID="us-v1")
    KMS-->>Pub: Signature (R, S values)

    Note over Pub: 3. Empacotamento
    Pub->>Pub: Anexa Signature + KeyID ao JSON

    Note over SDK: 4. Verificação no Cliente
    SDK->>SDK: Separa Payload e Signature
    SDK->>SDK: Hash(Payload)
    SDK->>SDK: Verify(Hash, Signature, PublicKey)

    alt Assinatura Válida
        SDK->>SDK: Aceita Topologia
    else Inválida
        SDK->>SDK: 🚨 Security Alert (Tampering)
    end
```

### 4.2 Fluxo de Bootstrapping do Cliente (Smart SDK)

Como o SDK descobre onde conectar na primeira vez que o App é aberto ("Cold Boot")? E como ele se recupera se a CDN falhar?

```mermaid
flowchart TD
    Start(App Launch) --> CheckCache{Cache Válido?}

    CheckCache -- "Sim (TTL OK)" --> UseCache[Usa Mapa Local]
    CheckCache -- "Não / Expirado" --> FetchCDN[GET CDN]

    FetchCDN -- "200 OK" --> VerifySig{Assinatura Válida?}
    FetchCDN -- "Erro / 5xx" --> Jitter[Wait Random 0-5s]

    Jitter --> FetchSeed["GET Seed Node - seed.bifrost.io"]

    FetchSeed -- "Sucesso" --> VerifySig
    FetchSeed -- "Falha" --> Panic["🔥 Panic Mode<br/>(Sem Rede)"]

    VerifySig -- "OK (Keyring Check)" --> SaveCache[Atualiza Cache]
    VerifySig -- "Inválida" --> SecurityAlert[🚨 Alerta de Segurança]

    SaveCache --> Ready(Pronto para Transacionar)
    UseCache --> Ready
```

---

## 5. Resiliência e Continuidade

### 5.1 Seed Nodes: O Último Recurso ([ADR-06])

O problema do "Ovo e a Galinha" (preciso de um IP para buscar o mapa de IPs) é resolvido pelos **Seed Nodes**.

- **O que são:** Endereços DNS hardcoded no SDK (ex: `seed-us.bifrost.io`).
- **Infraestrutura:** Apontam para um cluster minimalista e isolado, separado da CDN principal.
- **GeoDNS:** O DNS resolve para o IP do Seed Node mais próximo geograficamente, garantindo resiliência contra falhas de fibra transoceânica.

### 5.2 Estratégia de Fallback em Camadas

1. **Memória/Disco Local:** O SDK sempre tenta usar o que já sabe.
   - **TTL Cache Local:** 24 horas (com revalidação em background).
2. **CDN Global:** Caminho feliz, otimizado para performance.
   - **TTL CDN:** 60 segundos (propagação rápida de mudanças).
3. **Seed Nodes:** Caminho de emergência, otimizado para disponibilidade.
   - **TTL DNS:** 60 segundos.
   - **Réplicas:** Mínimo de 3 réplicas por região.
   - **Health Check:** HTTP `/health` a cada 10s.
4. **Direct Cell (Gossip):** _Futuro:_ O SDK pode perguntar para uma Célula conhecida se ela conhece outras (P2P).

### Diagrama de Fallback (State Machine)

```mermaid
stateDiagram-v2
    [*] --> MemoriaLocal

    MemoriaLocal --> CDNGlobal : "Cache Miss / Expired"
    MemoriaLocal --> [*] : "Cache Hit"

    CDNGlobal --> SeedNodes : "5xx Error / Timeout"
    CDNGlobal --> [*] : "200 OK"

    SeedNodes --> P2P_Gossip : "Cluster Down"
    SeedNodes --> [*] : "200 OK"

    P2P_Gossip --> Offline : "Network Partition"
    P2P_Gossip --> [*] : "Peer Found"

    Offline --> [*] : "Retry Later"
```

---

## 6. Governança e Operação

### 6.1 Gestão de Chaves e Blast Radius ([ADR-07, ADR-10])

Para evitar que o vazamento de uma chave comprometa toda a plataforma global:

- **Chaves Regionais:** A região `BR` usa uma chave diferente da região `EU`. O SDK do Brasil só confia na chave `BR`.
- **Rotação sem Update:** O JSON de topologia contém o `kid` (Key ID). O SDK pode baixar novas chaves públicas de uma URL segura (Key Distribution Center) se encontrar um `kid` desconhecido, validando a nova chave com a antiga (Chain of Trust).

### Sequência de Rotação de Chaves

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn SDK
    participant CDN as ☁️ CDN (Mapas)
    participant KDC as 🔐 Key Dist. Center

    SDK->>CDN: GET /topology.json
    CDN-->>SDK: 200 OK (Payload + Signature + KID="key-v2")

    SDK->>SDK: Check Keyring (Has "key-v2"?)

    alt Chave Desconhecida
        SDK->>KDC: GET /keys/key-v2.pub
        KDC-->>SDK: 200 OK (PublicKey + SignedBy("key-v1"))

        SDK->>SDK: Verify Trust Chain (v2 signed by v1?)
        SDK->>SDK: Update Keyring (Add v2)
    end

    SDK->>SDK: Verify Topology Signature (using v2)
```

### 6.2 Comandos de Emergência

O operador possui ferramentas de CLI para intervir manualmente em crises:

```bash
# Força a regeneração de mapas para um merchant específico
bifrost-cli topology rebuild --merchant=M-12345 --reason="Corruption suspected"

# Invalida cache globalmente (Cuidado: Thundering Herd)
bifrost-cli topology purge-all --region=us-east-1

# Rotaciona chaves de assinatura emergencialmente
bifrost-cli keys rotate --region=br --grace-period=24h
```

---

## 7. Observabilidade e Telemetria

O Heimdall é monitorado tanto pelo lado do servidor (Publisher) quanto pelo lado do cliente (SDK), garantindo visibilidade ponta a ponta da distribuição de topologia.

### 7.1 Métricas do Publisher (Server-Side)

| Métrica                                | Tipo      | Descrição                                           | Labels                  |
| :------------------------------------- | :-------- | :-------------------------------------------------- | :---------------------- |
| `heimdall_topology_generation_seconds` | Histogram | Tempo para gerar e serializar o JSON de topologia.  | `region`                |
| `heimdall_signing_errors_total`        | Counter   | Falhas na assinatura digital via KMS.               | `key_id`, `error_type`  |
| `heimdall_cdn_purge_latency`           | Histogram | Tempo de propagação da invalidação de cache na CDN. | `provider` (cloudflare) |

### 7.2 Métricas do SDK (Client-Side)

O Muninn SDK reporta métricas anonimizadas para monitorar a eficácia da distribuição na "última milha".

| Métrica                            | Descrição                                                   |
| :--------------------------------- | :---------------------------------------------------------- |
| `sdk_topology_fetch_latency`       | Tempo total para baixar o mapa (CDN ou Seed).               |
| `sdk_fallback_trigger_count`       | Quantas vezes o SDK precisou recorrer aos Seed Nodes.       |
| `sdk_signature_validation_failure` | Tentativas de _tampering_ ou corrupção de dados detectadas. |

### 7.3 Logs Estruturados (Publisher)

```json
{
  "level": "info",
  "ts": "2023-10-27T10:00:00Z",
  "component": "publisher",
  "msg": "Topology published",
  "region": "us-east-1",
  "version": "v56",
  "size_bytes": 1024,
  "cdn_status": "purged"
}
```

---

## 8. Especificações de Interfaces (Contratos)

O contrato é definido via **JSON Schema**, priorizando legibilidade e compatibilidade web.

### 8.1 Modelo de Topologia (Response)

```json
{
  "$schema": "http://bifrost.io/schemas/topology-v2.json",
  "meta": {
    "version": "v56-2025-11-27", // Format: v{seq}-{YYYY-MM-DD}
    "ttl": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "UBC-01",
    "region": "us-east-1",
    "endpoint": "https://ubc01.bifrost.api",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "UBC-02",
      "endpoint": "https://ubc02.bifrost.api",
      "role": "failover"
    }
  ],
  "integrity": {
    "alg": "ES256",
    "kid": "key-us-v1", // Pattern: ^[a-z]{2}-key-v\d+$
    "signature": "MEUCIQ..."
  }
}
```

### 8.2 Headers HTTP Relevantes

| Header             | Direção  | Descrição                                                            |
| ------------------ | -------- | -------------------------------------------------------------------- |
| `If-None-Match`    | Request  | O SDK envia o hash da versão atual para permitir `304 Not Modified`. |
| `X-Bifrost-Region` | Request  | Dica geográfica para o Seed Node otimizar a resposta.                |
| `Cache-Control`    | Response | Define o tempo de vida do mapa na CDN e no Cliente.                  |

### 8.3 Endpoints e Contratos

#### A. CDN (Primary)

- **Pattern:** `GET /topology/{region}/{merchant_id}.json`
- **Exemplo:** `https://cdn.bifrost.io/topology/us-east-1/M-12345.json`
- **Status Codes:**
  - `200 OK`: Sucesso.
  - `304 Not Modified`: Cache válido (via ETag).
  - `404 Not Found`: Merchant ou Região inválidos.

#### B. Seed Nodes (Fallback)

- **Pattern:** `GET /topology?hint={geo}&merchant={id}`
- **Exemplo:** `https://seed-us.bifrost.io/topology?hint=br&merchant=M-12345`
- **Status Codes:**
  - `200 OK`: Sucesso (retorna JSON idêntico à CDN).
  - `503 Service Unavailable`: Cluster sobrecarregado.

---

## 9. Dependências Explícitas

O Heimdall depende de serviços externos para operar, mas é desenhado para degradar graciosamente.

| Componente   | Dependência             | Criticidade | Impacto da Falha                              | Mitigação                                                                         |
| :----------- | :---------------------- | :---------- | :-------------------------------------------- | :-------------------------------------------------------------------------------- |
| **Heimdall** | **Brokkr**              | **Alta**    | Novos mapas não são gerados (Stale Topology). | **Degradação Graciosa:** Clientes usam mapa antigo (TTL longo).                   |
| **Heimdall** | **Object Storage (S3)** | **Alta**    | Falha na persistência de novos mapas.         | **CDN Cache:** Serve conteúdo expirado se configurado (`stale-while-revalidate`). |
| **Heimdall** | **KMS**                 | **Crítica** | Incapacidade de assinar novos mapas.          | N/A. O Publisher falha e alerta.                                                  |
| **Heimdall** | **CDN Global**          | **Crítica** | Indisponibilidade de leitura para clientes.   | **Seed Nodes:** Fallback para DNS cluster.                                        |

### Mapa de Dependências

```mermaid
graph LR
    Heimdall(("🦅 Heimdall"))

    style Heimdall fill:#fff,stroke:#333,stroke-width:4px

    %% Dependencies
    Brokkr["🔨 Brokkr Operator"]
    S3["💾 AWS S3"]
    KMS["🔑 AWS KMS"]
    CDN["☁️ Cloudflare CDN"]

    %% Styles
    style Brokkr fill:#ffe0b2,stroke:#e65100
    style S3 fill:#ffe0b2,stroke:#e65100
    style KMS fill:#ffcdd2,stroke:#b71c1c
    style CDN fill:#ffcdd2,stroke:#b71c1c

    %% Relations
    Heimdall -- "Events" --> Brokkr
    Heimdall -- "Storage" --> S3
    Heimdall -- "Sign" --> KMS
    Heimdall -- "Purge" --> CDN
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

Abaixo estão as decisões formais que fundamentam a arquitetura do Heimdall.

### ADR-01: Arquitetura Híbrida (CDN + P2P)

**Status:** Aceito
**Contexto:** Depender apenas de um servidor central de Discovery cria um SPOF e gargalo de latência.
**Decisão:** Usar CDN para distribuição em massa e Seed Nodes para fallback.
**Consequências:**

- (+) Alta disponibilidade e baixa latência global.
- (-) Consistência eventual (atraso na propagação do cache).

### ADR-02: Topologia Assinada (Integrity)

**Status:** Aceito
**Contexto:** Se um atacante alterar o IP do destino no mapa, pode desviar tráfego financeiro (Man-in-the-Middle).
**Decisão:** Assinar digitalmente o JSON com ECDSA P-256. O SDK valida a assinatura antes de usar.
**Consequências:**

- (+) Garante integridade e autenticidade.
- (-) Complexidade de gerenciamento de chaves no cliente.

### ADR-03: Client-Side Load Balancing

**Status:** Aceito
**Contexto:** Load Balancers de hardware (L4/L7) introduzem latência e custo.
**Decisão:** Remover o LB central e delegar a decisão de roteamento ao SDK (Muninn), que escolhe a célula de destino.
**Consequências:**

- (+) Menor latência (conexão direta).
- (-) Lógica complexa no cliente (SDK).

### ADR-04: Sticky Strategy

**Status:** Aceito
**Contexto:** Caches locais nas células (L1/L2) são frios se o cliente ficar trocando de célula a cada request.
**Decisão:** Fixar o cliente a uma célula específica ("Home Cell") sempre que possível.
**Consequências:**

- (+) Maximiza hit ratio de cache e performance.
- (-) Risco de "Hot Spots" se não houver rebalanceamento.

### ADR-05: Formato JSON

**Status:** Aceito
**Contexto:** Precisamos de um formato de serialização para os mapas de topologia.
**Decisão:** Usar JSON padrão.
**Consequências:**

- (+) Legibilidade humana e compatibilidade universal.
- (-) Payload maior que Protobuf (mitigado por compressão GZIP na CDN).

### ADR-06: Seed Nodes

**Status:** Aceito
**Contexto:** Se a CDN cair ou o DNS principal falhar, o App não consegue descobrir onde conectar ("Ovo e a Galinha").
**Decisão:** Manter um cluster minimalista de "Seed Nodes" com DNS separado e hardcoded no App.
**Consequências:**

- (+) Resiliência extrema para bootstrapping.
- (-) Custo extra de infraestrutura ociosa.

### ADR-07: Chaves Regionais

**Status:** Aceito
**Contexto:** Vazamento de uma chave privada global comprometeria toda a plataforma.
**Decisão:** Usar pares de chaves distintos por região geográfica.
**Consequências:**

- (+) Blast radius contido em caso de vazamento.
- (-) Complexidade na gestão de múltiplos keyrings.

### ADR-08: Publisher Worker

**Status:** Aceito
**Contexto:** A geração de mapas pode ser pesada se feita on-demand.
**Decisão:** Gerar mapas assincronamente via eventos (Worker), desacoplando a leitura da escrita.
**Consequências:**

- (+) Escalabilidade de leitura infinita (arquivos estáticos).
- (-) Atraso na propagação de mudanças (consistência eventual).

### ADR-09: HTTP Caching (ETag)

**Status:** Aceito
**Contexto:** Baixar o mapa completo a cada start do App consome dados e bateria.
**Decisão:** Usar headers HTTP (`ETag`, `If-None-Match`) para validar cache.
**Consequências:**

- (+) Economia de banda e bateria.
- (-) Dependência da implementação correta de cache na CDN e Cliente.

### ADR-10: Rotação sem Update

**Status:** Aceito
**Contexto:** Rotacionar chaves não deve exigir atualização do binário do App na Store.
**Decisão:** Implementar mecanismo de _Chain of Trust_ onde a chave antiga assina a nova, ou busca em endpoint seguro.
**Consequências:**

- (+) Agilidade na resposta a incidentes de segurança.
- (-) Lógica de validação de cadeia de confiança no SDK.

---

## Changelog de Reorganização

- **Seções Renumeradas:** Seção 8 (Interfaces) padronizada para 8.1, 8.2, 8.3.
- **Conteúdo Movido:**
  - "Topologia de Publicação" movido de 3.3 para 4.0 (Visão Geral do Fluxo).
  - Detalhes de Segurança (Assinatura, Chaves) consolidados em 3.4 Arquitetura de Segurança.
- **Novas Subseções:**
  - 3.4 Arquitetura de Segurança (Consolidada).
  - 4.0 Visão Geral do Fluxo de Dados.
- **ADRs:** Expandidos para o formato completo (Contexto/Decisão/Consequências).
