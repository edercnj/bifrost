---
id: heimdall-discovery
title: Heimdall
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["muninn-v3.0", "bifrost-v3.0", "brokkr-v3.0", "vanir-v3.0"]
tech_stack:
  [
    "Go 1.22",
    "MinIO Global (S3 Compatible, Kubernetes/Stamp‑MGMT)",
    "Cloudflare CDN (opcional)",
    "ECDSA P-256",
  ]
domain: Edge-Networking
owners: ["Bifrost Platform Team"]
status: Final
---

# 🦅 Heimdall

**Tipo:** Componente de Borda (Discovery)
**Versão:** 3.0.0 (Bifrost Chain Architecture)
**Status:** Final

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo               | Definição                                                                                                                                          |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Heimdall**        | O "Vigia". Serviço de descoberta responsável por manter e distribuir o mapa da topologia de rede para os clientes.                                 |
| **Topology Map**    | Artefato JSON assinado contendo a lista de Cells ativas e seus endereços, personalizado por Merchant.                                              |
| **Publisher**       | Worker do Control Plane que escuta eventos de infraestrutura (do Brokkr) e de placement (do Vanir) para gerar/assinar os mapas estáticos.          |
| **Seed Node**       | Endereço DNS de "último recurso" (ex: `seed-br.bifrost.io`) que aponta para um cluster de emergência, usado para bootstrapping quando a CDN falha. |
| **Keyring**         | Conjunto de chaves públicas embarcadas no SDK ou obtidas dinamicamente, usadas para validar a assinatura dos mapas.                                |
| **Sticky Strategy** | Política de roteamento que fixa um cliente a uma Cell específica para maximizar a eficiência do cache L1/L2.                                       |
| **Sinkhole**        | Técnica de mitigação de ataques onde o tráfego malicioso é desviado via DNS para um "buraco negro" ou cluster de análise.                          |
| **Cell**            | **Business Cell**. A unidade atômica de escala do Bifrost, contendo toda a infraestrutura necessária para um Tenant.                               |
| **Merchant**        | O cliente final (Lojista/Tenant) que utiliza a plataforma. Cada Merchant possui um ID único e é roteado para uma Cell específica.                  |
| **Muninn SDK**      | Biblioteca cliente inteligente (disponível para iOS, Android e Web/JS) que implementa a lógica de descoberta e roteamento _client-side_.           |
| **Brokkr**          | Operador Kubernetes responsável pelo ciclo de vida das Cells. Ele notifica o Heimdall sobre a criação ou destruição de infraestrutura.             |
| **Vanir**           | Master Data & Placement Hub. Define qual é o "Home Stamp" de cada Merchant.                                                                        |
| **Control Plane**   | Stamp de gerenciamento centralizado onde rodam os componentes globais (Sindri, `heimdall-publisher`) e não processa transações de negócio.         |

---

## 1. Sumário Executivo

O **Heimdall** é o componente que materializa a visão de "Inteligência na Borda" do Bifrost. Na mitologia nórdica, Heimdall é o guardião que tudo vê, vigiando a ponte Bifrost contra invasores. Analogamente, este serviço possui a **onisciência da infraestrutura**: ele sabe exatamente onde cada Cell está, se está saudável e qual é a melhor rota para alcançá-la.

Diferente de arquiteturas tradicionais que dependem de Load Balancers de Hardware (F5, ALB) — que introduzem latência, custo e Pontos Únicos de Falha (SPOF) —, o Heimdall habilita o padrão **Client-Side Load Balancing ([ADR-HEIMDALL-01])**. Ele entrega ao **Muninn SDK** um "mapa do tesouro" (Topology Map) assinado criptograficamente.

A arquitetura é **Híbrida e Assimétrica**:

1.  **Leitura Massiva (The Edge):** Os mapas são arquivos estáticos JSON distribuídos via CDN Global, garantindo latência de milissegundos e custo próximo a zero para bilhões de requisições.
2.  **Escrita Controlada (The Core):** A atualização é gerada centralmente pelo **Publisher**, reagindo a eventos de provisionamento do orquestrador **Brokkr** e decisões de placement do **Vanir**.

Esta abordagem remove o "Middleman" da transação crítica, permitindo que o App do cliente conecte diretamente na Cell de processamento, reduzindo hops de rede e aumentando a disponibilidade global.

---

## 2. Stack Tecnológico

O Heimdall prioriza tecnologias de distribuição estática e criptografia padrão de mercado para garantir segurança e escala infinita. A origem dos mapas é 100% Kubernetes-native: o Publisher sempre publica em MinIO Global rodando no Stamp‑MGMT, e a CDN, quando presente, atua apenas como camada de cache na borda.

| Domínio          | Componente                     | Tecnologia / Padrão                                         | Justificativa Arquitetural                                                                                                                             |
| :--------------- | :----------------------------- | :---------------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Core**         | **`heimdall-publisher`**       | **Go (Golang) 1.22**                                        | Alta concorrência para processar eventos de milhares de Cells e regenerar JSONs rapidamente.                                                           |
| **Distribution** | **Origin Layer (Obrigatório)** | **MinIO Global (S3 Compatible) em Kubernetes (Stamp‑MGMT)** | Armazenamento durável (`topology-bucket`) e origin HTTP canônico dos arquivos, exposto via Ingress no Stamp‑MGMT. Heimdall funciona mesmo sem CDN.     |
|                  | **Edge Cache (Opcional)**      | **Cloudflare CDN (API v4) ou equivalente**                  | Camada de cache na borda para reduzir latência e custo de leitura. Se ausente ou indisponível, o SDK consulta diretamente o Heimdall Origin/Seed Node. |
|                  | **Metadata DB**                | **YugabyteDB (Global)**                                     | Armazena metadados de chaves (`heimdall-meta-db`) e histórico de publicações.                                                                          |
| **Security**     | **Signing**                    | **ECDSA P-256 (SHA-256)**                                   | Curva elíptica para assinaturas digitais rápidas e pequenas, verificáveis em dispositivos móveis.                                                      |
|                  | **Key Mgmt**                   | **HashiCorp Vault** (Transit)                               | Gestão de chaves de assinatura e rotação. Substitui AWS KMS para evitar lock-in.                                                                       |
| **Resilience**   | **Fallback**                   | **Seed Nodes (GeoDNS)**                                     | Infraestrutura DNS pura para garantir o "Ovo e a Galinha" (Bootstrapping inicial).                                                                     |
| **Messaging**    | **Event Bus**                  | **RabbitMQ 3.13.x**                                         | Transporte de eventos de infraestrutura (`CellUp`, `CellDown`) e placement.                                                                            |

> Ambiente dev/CI: usar **LocalStack** como endpoint S3 compatível para publicação/consumo dos mapas (mock AWS) conforme [ADR-BIFROST-23](../Bifrost/ADR/ADR-BIFROST-23.md); CDN pode ser mock/noop local.

### 2.1 Componentes do Control Plane

O Heimdall é composto por serviços de gerenciamento centralizados e componentes de borda distribuídos:

| Nome Técnico           | Tipo                     | Stack      | Responsabilidade                                                                                                                                                                   | Origem / ADR      |
| :--------------------- | :----------------------- | :--------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------- |
| `heimdall-publisher`   | **Worker** (Deployment)  | Go 1.21+   | Escuta eventos do Brokkr (via fila), consolida o estado das Cells, assina o JSON e publica em MinIO Global (origin no Stamp‑MGMT); quando configurada, também aciona purge da CDN. | `ADR-HEIMDALL-03` |
| `heimdall-api`         | **Service** (Deployment) | Go 1.21+   | API de Gestão (Backoffice) para forçar rebuild de mapas, rotação de chaves e consulta de status.                                                                                   | `ADR-HEIMDALL-10` |
| `heimdall-seed-server` | **Service** (Deployment) | Nginx / Go | Servidor HTTP leve (Nginx/Go) deployado em cada região para servir a topologia estática em caso de falha da CDN ou como origin direto em ambientes sem CDN.                        | `ADR-HEIMDALL-07` |

### 2.2 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro do ecossistema Heimdall:

#### 1. Heimdall Publisher (The Architect)

- **Nome Técnico:** `heimdall-publisher`
- **Papel:** Orquestrador de Topologia.
- **Responsabilidade:** Escuta eventos de infraestrutura (do Brokkr) e regras de negócio (do Vanir). Regera os mapas estáticos, assina criptograficamente e publica no Origin.
- **Por que existe:** Transforma o estado dinâmico e caótico da infraestrutura em arquivos estáticos e seguros para consumo em massa.

#### 2. Heimdall Origin (The Source)

- **Nome Técnico:** `heimdall-origin`
- **Papel:** Fonte da Verdade HTTP.
- **Responsabilidade:** Stamp MinIO + Ingress no Stamp‑MGMT. Armazena os mapas JSON e as CRLs, servindo como a "Origin" canônica para a CDN e fallback.
- **Por que existe:** Garante que haja um local centralizado e durável para buscar a topologia, independente de caches de borda.

#### 3. Heimdall API (The Manager)

- **Nome Técnico:** `heimdall-api`
- **Papel:** Plano de Controle (Backoffice).
- **Responsabilidade:** Permite intervenção humana e automação de CI/CD. Força rebuild de mapas, invalidação de cache (Purge) e rotação de chaves.
- **Por que existe:** Para governança e operação de emergência, permitindo correções manuais na topologia.

#### 4. Heimdall Seed Server (The Survival Kit)

- **Nome Técnico:** `heimdall-seed-server`
- **Papel:** Infraestrutura de Último Recurso.
- **Responsabilidade:** Servidor HTTP minimalista deployado globalmente via GeoDNS. Serve uma cópia da topologia quando a CDN falha.
- **Por que existe:** Resolve o problema do "Ovo e a Galinha" (Bootstrapping) e garante resiliência catastrófica.

### 2.3 Bibliotecas e SDKs Internos

| Nome da Lib             | Linguagem            | Propósito                                                                                 | Origem            |
| :---------------------- | :------------------- | :---------------------------------------------------------------------------------------- | :---------------- |
| `heimdall-signer-lib`   | Go                   | Lib compartilhada para assinar payloads JSON (usada pelo Publisher e CLI).                | `ADR-HEIMDALL-05` |
| `heimdall-verifier-lib` | C++ / Kotlin / Swift | Lib cliente para verificar assinaturas e validar integridade do mapa (usada pelo Muninn). | `ADR-HEIMDALL-05` |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A construção do Heimdall é guiada por três decisões fundamentais (ADRs) que moldam sua estrutura:

1.  **Integridade sobre Confidencialidade ([ADR-HEIMDALL-02]):** Não nos importamos se alguém ler o mapa de IPs (é público), mas é catastrófico se alguém _alterá-lo_. Por isso, focamos em Assinatura Digital e não em Encriptação do payload.
2.  **Disponibilidade sobre Consistência ([ADR-HEIMDALL-09]):** É preferível que o cliente use um mapa "velho" (de 1 minuto atrás) e consiga transacionar, do que falhar porque o serviço de Discovery está fora. O uso de CDN e Cache Local reflete isso.
3.  **Segregação de Blast Radius ([ADR-HEIMDALL-07]):** O compromisso de uma chave de assinatura não pode afetar o sistema global. Usamos chaves regionais isoladas.

### 3.2 Diagrama de Contexto (C4 Nível 1)

O Heimdall atua como o desacoplador entre a volatilidade da infraestrutura (Cells nascendo e morrendo) e a estabilidade necessária ao Cliente.

```mermaid
C4Context
    title Diagrama de Contexto - Heimdall Discovery

    Person(shopper, "Portador/Device", "App com Muninn SDK")

    System_Boundary(heimdall_boundary, "Heimdall Discovery") {
        System(origin, "Heimdall Origin (Ingress + MinIO Global)", "Origem HTTP em Kubernetes no Stamp‑MGMT")
        System(cdn, "Global CDN (Opcional)", "Camada de cache na borda para mapas estáticos")
        System(publisher, "heimdall-publisher", "Gerador de Topologia")
        System(seeds, "heimdall-seed-server", "DNS Fallback Stamp / Origin de Emergência")
    }

    System_Ext(brokkr, "Brokkr Operator", "Orquestrador de Infra")
    System_Ext(vanir, "Vanir", "Master Data & Placement")
    System_Ext(kms, "Vault", "Gestão de Chaves (Transit)")
    System_Ext(minio, "MinIO Global (Stamp‑MGMT)", "Object Storage em Kubernetes (Origin)")

    Rel(shopper, cdn, "1a. Busca Mapa via CDN (se configurada)", "HTTPS/GET")
    Rel(shopper, origin, "1b. Sem CDN: GET direto no heimdall-origin", "HTTPS/GET")
    Rel(shopper, seeds, "2. Fallback", "HTTPS/GET")

    Rel(brokkr, publisher, "Notifica Infra (CellUp)", "gRPC/Event")
    Rel(vanir, publisher, "Notifica Placement (HomeStamp)", "gRPC/Event")
    Rel(publisher, kms, "Assina JSON", "API")
    Rel(publisher, minio, "Grava Mapa", "S3 API")
    Rel(origin, minio, "Serve Mapa como origin HTTP", "S3/HTTP")
    Rel(publisher, cdn, "Purge Cache (opcional)", "API")
```

### 3.4 Arquitetura de Segurança ([ADR-HEIMDALL-05])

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
        Brokkr[🔨 Brokkr] -- "Event: Cell Created" --> Queue[RabbitMQ]
        Vanir[🔮 Vanir] -- "Event: Home Assigned" --> Queue
        Queue --> Publisher[🦅 heimdall-publisher]
        Publisher -- "Sign(Hash)" --> KMS[🔑 Vault Regional]
    end

    subgraph Storage_Layer ["💾 Origin & Storage (Stamp‑MGMT)"]
        Publisher -- "Upload JSON" --> MinIO[MinIO Global (K8s/Stamp‑MGMT)]
    end

    subgraph Edge_Layer ["🌍 Edge Layer"]
        SDK[📱 Muninn SDK]
        Origin["heimdall-origin (Ingress K8s)"]
        CDN[☁️ Cloudflare (Opcional)]
        Seed["Seed Node (Fallback)"]
    end

    MinIO --> Origin
    SDK -- "GET /map (com CDN)" --> CDN
    CDN -- "Cache Hit" --> SDK
    CDN -- "Cache Miss" --> Origin
    SDK -- "GET /map (sem CDN)" --> Origin
    SDK -- "Fallback" --> Seed
    Seed -- "Serve mapa" --> SDK

    Publisher -- "Invalidate (se CDN configurada)" --> CDN
```

### Diagrama: Publicação de Mapa (Evento → Assinatura → Purge)

```mermaid
flowchart LR
    Brokkr["Brokkr (CellUp)"]
    Vanir["Vanir (HomeAssigned)"]
    Pub["heimdall-publisher"]
    Vault["Vault (Signer)"]
    MinIO["MinIO (Origin)"]
    CDN["CDN/Seed"]

    Brokkr -- "CellUp" --> Pub
    Vanir -- "HomeAssigned" --> Pub
    Pub -- "Hash + Sign" --> Vault
    Vault -- "Signature" --> Pub
    Pub -- "Upload JSON" --> MinIO
    Pub -- "Purge" --> CDN
    CDN -- "Serve Map" --> Pub
```

### 4.1 Fluxo de Publicação de Topologia (The Publisher) ([ADR-HEIMDALL-03])

Este processo ocorre quando o **Brokkr** escala a infraestrutura ou quando o **Vanir** muda o Home Stamp de um Merchant. A publicação sempre acontece em **MinIO Global** no **Stamp‑MGMT** (StatefulSet em Kubernetes), que atua como origin HTTP canônico do Heimdall. A **CDN**, se configurada, faz cache desse origin; o fallback em caso de falha ocorre via Seed Node controlado pelo próprio Heimdall.

```mermaid
sequenceDiagram
    autonumber
    participant Brokkr as 🔨 Brokkr
    participant Vanir as 🔮 Vanir
    participant Pub as 🦅 Publisher
    participant KMS as 🔑 Vault
    participant MinIO as 💾 MinIO
    participant CDN as ☁️ CDN (Opcional)

    par Eventos de Entrada
        Brokkr->>Pub: Event(CellUp, ID="Cell-99")
        Vanir->>Pub: Event(HomeAssigned, Merchant="M1", Cell="Cell-99")
    end

    Note over Pub: 1. Recálculo
    Pub->>Pub: Carrega Topologia Atual
    Pub->>Pub: Atualiza Rota M1 -> Cell-99
    Pub->>Pub: Gera JSON v57

    Note over Pub: 2. Segurança (ADR-HEIMDALL-02)
    Pub->>Vault: Sign(Hash(JSON), KeyID="us-key-v1")
    Vault-->>Pub: Signature (Base64)

    Note over Pub: 3. Publicação (ADR-HEIMDALL-08)
    par Publicação e Invalidação
        Pub->>MinIO: PUT /maps/M1.json
    and
        Pub->>CDN: Purge Cache /maps/M1.json
        Note right of CDN: Cache invalidado.<br/>Próximo request buscará do MinIO.
    end
```

> [!NOTE]
> Este fluxo é etapa obrigatória do onboarding de tenant: Brokkr envia `CellUp` e Vanir envia `HomeAssigned` para que o Publisher reconstrua e publique o mapa antes do tenant operar.

#### Detalhe da Assinatura Digital

```mermaid
sequenceDiagram
    autonumber
    participant Pub as "🦅 Publisher"
    participant Hash as "⚙️ Hasher (SHA256)"
    participant Vault as "🔑 Vault (Signer)"
    participant SDK as "📱 SDK (Verifier)"

    Note over Pub: 1. Preparação
    Pub->>Hash: ComputeHash(JSON Payload)
    Hash-->>Pub: Digest (32 bytes)

    Note over Pub: 2. Assinatura (ADR-HEIMDALL-02)
    Pub->>Vault: Sign(Digest, KeyID="us-v1")
    Vault-->>Pub: Signature (R, S values)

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

### 4.3 Distribuição de CRLs (Integração com Svalinn)

As **CRLs (Certificate Revocation Lists)** são geradas periodicamente pelo **Svalinn** e publicadas no **MinIO Global** do Stamp‑MGMT, usando o mesmo padrão de origin HTTP que o `topology-bucket`. O Heimdall não interpreta o conteúdo da CRL, mas atua como **canal de distribuição**:

- o `svalinn-crl-distributor` grava os arquivos de CRL em um prefixo dedicado dentro do bucket (`crl/region/*.pem`), versionado por `issued_at`;
- o **Heimdall Origin** expõe esses objetos via HTTP(S) sob caminhos bem conhecidos, e a CDN (quando configurada) apenas os cacheia, assim como faz com os mapas de topologia;
- **Yggdrasil Sidecars** e gateways na borda podem buscar a CRL no boot, em intervalos configuráveis e durante _handshakes_ críticos (por exemplo, ao validar sessões mTLS de longa duração).

> [!NOTE]
> Do ponto de vista de contrato, a CRL é um artefato estático adicional publicado no mesmo domínio e plano de versionamento dos mapas (`topology-bucket`). A decisão de bloquear ou não um certificado permanece no domínio do **Svalinn** e dos consumidores (Sidecars/SDKs), não do Heimdall.

---

## 5. Resiliência e Continuidade

### 5.1 Seed Nodes: O Último Recurso ([ADR-HEIMDALL-06])

O problema do "Ovo e a Galinha" (preciso de um IP para buscar o mapa de IPs) é resolvido pelos **Seed Nodes**.

- **Componente:** `heimdall-seed-server` (Nginx/Go).
- **O que são:** Endereços DNS hardcoded no SDK (ex: `seed-us.bifrost.io`).
- **Infraestrutura:** Apontam para um cluster minimalista e isolado, separado da CDN principal.
- **GeoDNS:** O DNS resolve para o IP do Seed Node mais próximo geograficamente, garantindo resiliência contra falhas de fibra transoceânica.

### 5.2 Estratégia de Fallback em Camadas

1.  **Memória/Disco Local:** O SDK sempre tenta usar o que já sabe.
    - **TTL Cache Local:** 24 horas (com revalidação em background).
2.  **CDN Global:** Caminho feliz, otimizado para performance.
    - **TTL CDN:** 60 segundos (propagação rápida de mudanças).
3.  **Seed Nodes:** Caminho de emergência, otimizado para disponibilidade.
    - **TTL DNS:** 60 segundos.
    - **Réplicas:** Mínimo de 3 réplicas por região.
    - **Health Check:** HTTP `/health` a cada 10s.
    - **Acesso:** Sempre via HTTP GET iniciado pelo SDK (pull) para `seed.bifrost.io`; os Seed Nodes nunca iniciam conexões com o cliente.
4.  **Direct Cell (Gossip):** _Futuro:_ O SDK pode perguntar para uma Cell conhecida se ela conhece outras (P2P).

### 5.3 SLIs/SLAs de Publicação e Cache

| Indicador                  | Meta / Threshold              | Observação                                                |
| :------------------------- | :---------------------------- | :-------------------------------------------------------- |
| **Latência de Publicação** | < 2s (Publisher → MinIO/CDN)  | Inclui assinatura e purge.                                |
| **TTL CDN**                | 60s                           | Propagação rápida de mudanças de rota.                    |
| **Cache Local (SDK)**      | 24h (revalidação em bg)       | Garante operação offline; invalida em erro de assinatura. |
| **Erro de Assinatura**     | 0%; alerta imediato           | Falha invalida publicação; SDK rejeita mapa.              |
| **Key Rotation Grace**     | 24h de coexistência de chaves | Nova chave assinada pela antiga; SDK atualiza keyring.    |

### Diagrama de Fallback (State Machine)

```mermaid
stateDiagram-v2
    [*] --> MemoriaLocal

    MemoriaLocal --> CDNGlobal : "Cache Miss / Expired"
    MemoriaLocal --> [*] : "Cache Hit"

    CDNGlobal --> SeedNodes : "5xx Error / Timeout"
    CDNGlobal --> [*] : "200 OK"

    SeedNodes --> P2P_Gossip : "Stamp Down"
    SeedNodes --> [*] : "200 OK"

    P2P_Gossip --> Offline : "Network Partition"
    P2P_Gossip --> [*] : "Peer Found"

    Offline --> [*] : "Retry Later"
```

#### Fluxo de Fallback em Camadas (Visão Linear)

```mermaid
flowchart LR
    Cache["Cache Local (24h)"]
    CDN["CDN (TTL 60s)"]
    Seed["Seed Nodes (TTL DNS 60s)"]
    Panic["Panic Mode"]

    Cache -- "Miss/Expirado" --> CDN
    Cache -- "Hit" --> Cache
    CDN -- "5xx/Timeout" --> Seed
    CDN -- "200 OK" --> Cache
    Seed -- "Sucesso" --> Cache
    Seed -- "Stamp Down" --> Panic
```

---

## 6. Governança e Operação

### 6.1 Gestão de Chaves e Blast Radius ([ADR-HEIMDALL-07, ADR-HEIMDALL-10])

Para evitar que o vazamento de uma chave comprometa toda a plataforma global:

- **Chaves Regionais:** A região `BR` usa uma chave diferente da região `EU`. O SDK do Brasil só confia na chave `BR`.
- **Rotação sem Update:** O JSON de topologia contém o `kid` (Key ID). O SDK pode baixar novas chaves públicas de uma URL segura (Key Distribution Center) se encontrar um `kid` desconhecido, validando a nova chave com a antiga (Chain of Trust).

### Sequência de Rotação de Chaves

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn SDK
    participant CDN as ☁️ CDN (Opcional) (Mapas)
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

#### Cadeia de Confiança na Rotação de Chaves

```mermaid
flowchart LR
    Old["Chave Antiga (kid=v1)"]
    New["Chave Nova (kid=v2)"]
    KDC["KDC / Key Store"]
    SDK["Muninn SDK"]

    Old -- "Assina chave nova" --> New
    New -- "Publicada" --> KDC
    SDK -- "Busca /keys/v2" --> KDC
    SDK -- "Valida assinatura v1" --> New
    SDK -- "Atualiza keyring" --> SDK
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

### 7.4 SLIs/SLOs

| Categoria           | SLI                                    | SLO         | Janela  |
| :------------------ | :------------------------------------- | :---------- | :------ |
| **Disponibilidade** | Taxa de requests de mapa com sucesso   | **99.99%**  | 30 dias |
| **Latência CDN**    | Tempo de resposta do CDN (P95)         | **< 100ms** | 5 min   |
| **Latência Seed**   | Tempo de resposta dos Seed Nodes (P95) | **< 500ms** | 5 min   |
| **Freshness**       | Idade máxima do mapa na borda (TTL)    | **< 5min**  | 5 min   |
| **Integridade**     | Taxa de assinaturas válidas            | **100%**    | 24h     |

### 7.5 Alertas Críticos

| Alerta                       | Severidade | Condição                              | Ação                      |
| :--------------------------- | :--------- | :------------------------------------ | :------------------------ |
| `HeimdallPublishFailed`      | **P1**     | Falha de publicação por > 5 min       | Verificar KMS, CDN, MinIO |
| `HeimdallSignatureErrors`    | **P1**     | Erros de assinatura > 0               | Verificar chaves KMS      |
| `HeimdallCDNLatencyHigh`     | **P2**     | Latência CDN P95 > 500ms por > 10 min | Escalar CDN / investigar  |
| `HeimdallMapStale`           | **P2**     | Mapa não atualizado por > 15 min      | Verificar Publisher       |
| `HeimdallSeedNodesUnhealthy` | **P2**     | < 50% dos Seed Nodes saudáveis        | Verificar disponibilidade |

---

## 8. Especificações de Interfaces (Contratos)

O contrato é definido via **JSON Schema**, priorizando legibilidade e compatibilidade web.

### 8.1 Modelo de Topologia (Response) ([ADR-HEIMDALL-11])

```json
{
  "$schema": "http://bifrost.io/schemas/topology-v2.json",
  "meta": {
    "version": "v56-2025-11-27", // Format: v{seq}-{YYYY-MM-DD}
    "ttl": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "Cell-01",
    "region": "us-east-1",
    "endpoint": "https://cell01.bifrost.api",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "Cell-02",
      "endpoint": "https://cell02.bifrost.api",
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

### 8.3 Endpoints e Contratos ([ADR-HEIMDALL-04])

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
  - `503 Service Unavailable`: Stamp sobrecarregado.

#### C. Topology Registry (gRPC)

- **Port:** `50051` (TCP)
- **Service:** `TopologyRegistry`
- **Clients:** Brokkr (Registration), Vanir (Placement).
- **Protocol:** Protobuf (Internal).

### 8.4 Topology Registry API (Protobuf)

```protobuf
syntax = "proto3";
package bifrost.heimdall.registry.v1;

service TopologyRegistry {
  // Notifica o Heimdall que uma nova Cell está online (chamado pelo Brokkr)
  rpc RegisterCell(CellUpEvent) returns (RegisterResponse);

  // Notifica mudança de domicílio de um Merchant (chamado pelo Vanir)
  rpc AssignHome(HomeAssignedEvent) returns (AssignResponse);
}

message CellUpEvent {
  string cell_id = 1;
  string region = 2;
  string ingress_endpoint = 3; // "https://cell-01.bifrost.io"
  map<string, string> capacity = 4;
}
```

### 8.4 APIs de Controle e Distribuição

| Endpoint/Serviço                                | Método/Protocolo | Payload/Parâmetros                                                                               | Segurança            | Timeout/Retry                       | Códigos de Erro                                            |
| :---------------------------------------------- | :--------------- | :----------------------------------------------------------------------------------------------- | :------------------- | :---------------------------------- | :--------------------------------------------------------- |
| `POST /publisher/rebuild`                       | HTTPS            | `{ merchant_id, cell_id, reason }`                                                               | mTLS (SPIFFE) + RBAC | 5s; 3 retries com backoff           | 400, 401, 403, 409, 500                                    |
| `POST /publisher/purge`                         | HTTPS            | `{ path, region }`                                                                               | mTLS (SPIFFE) + RBAC | 3s; retry 1                         | 400, 401, 404, 429, 500                                    |
| `GET /topology/{region}/{id}.json` (CDN)        | HTTPS (GET)      | Path params (`region`, `merchant_id`); headers `If-None-Match`, `X-Bifrost-Region`               | Assinatura ECDSA     | 3s; retries no SDK com jitter       | 200, 304, 404, 429                                         |
| `GET /topology?hint={geo}&merchant={id}` (Seed) | HTTPS (GET)      | Query `hint`, `merchant`; headers `If-None-Match`                                                | Assinatura ECDSA     | 5s; retries no SDK com jitter       | 200, 304, 404, 503                                         |
| `GET /keys/{kid}.pub` (KDC)                     | HTTPS (GET)      | Path `kid`; resposta inclui assinatura da nova chave pela chave anterior (chain of trust)        | TLS + pinning        | 3s; retry 1                         | 200, 404, 409 (assinatura inválida)                        |
| TopologyRegistry.Register (gRPC)                | gRPC/Protobuf    | `CellUp` (`cell_id`, `region`, `endpoints`, `health`), `HomeAssigned` (`merchant_id`, `cell_id`) | mTLS (SPIFFE)        | 2s; retries com backoff exponencial | gRPC codes: InvalidArgument, Unavailable, PermissionDenied |

### 8.5 Políticas de Rotação de Chaves e TTLs

- **TTL CDN:** 60s; **TTL Cache Local (SDK):** 24h (revalidação em background).
- **Grace-period de rotação:** 24h com coexistência das chaves `old` + `new`; nova chave sempre assinada pela anterior.
- **Rollback:** Em caso de assinatura inválida, Publisher rejeita e mantém chave anterior; SDK mantém keyring até expirar grace.

---

## 9. Dependências Explícitas

### 9.1 Compatibilidade de Versão (Baseline 2.2)

Heimdall 2.3.0 é compatível com SDKs Muninn 2.2+ e com o contrato de Control Plane Bifrost 2.2+. Evoluções posteriores do Bifrost, Brokkr e Vanir são tratadas como **backwards‑compatible** enquanto mantiverem o mesmo formato lógico do `topology-bucket` (layout dos mapas e semântica dos campos). Quebras de compatibilidade nesse formato devem sempre resultar em uma nova linha de compatibilidade (por exemplo, `heimdall-v3.x / muninn-v3.x`) e em migração coordenada de SDKs.

O Heimdall depende de serviços externos para operar, mas é desenhado para degradar graciosamente.

| Componente   | Dependência                                | Criticidade | Impacto da Falha                                                                                    | Mitigação                                                                                                         | Origem            |
| :----------- | :----------------------------------------- | :---------- | :-------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------- | :---------------- |
| **Heimdall** | **Brokkr**                                 | **Alta**    | Novos mapas não são gerados (Stale Topology).                                                       | **Degradação Graciosa:** Clientes usam mapa antigo (TTL longo).                                                   | `ADR-HEIMDALL-03` |
| **Heimdall** | **Vanir**                                  | **Alta**    | Novos merchants não recebem rota (No Route).                                                        | **Fallback:** Roteamento para cell default.                                                                       | `ADR-HEIMDALL-03` |
| **Heimdall** | **MinIO Global (Stamp‑MGMT, K8s)**         | **Crítica** | Falha na persistência e na origem HTTP canônica dos mapas de topologia.                             | Sem MinIO Global não há publicação de novas topologias; operação fica restrita ao cache já distribuído (CDN/SDK). | `ADR-HEIMDALL-02` |
| **Heimdall** | **Vault (KMS)**                            | **Crítica** | Incapacidade de assinar novos mapas.                                                                | N/A. O Publisher falha e alerta.                                                                                  | `ADR-HEIMDALL-09` |
| **Heimdall** | **CDN Global (Cloudflare ou equivalente)** | **Baixa**   | Impacto apenas em latência/custo de leitura; mapas continuam disponíveis via origin (Ingress/Seed). | **Fallback nativo:** SDK consulta diretamente o Heimdall Origin/Seed Nodes.                                       | `ADR-HEIMDALL-02` |

Em ambientes mínimos (lab, dev ou edge privado), é suficiente expor o Heimdall Origin via Ingress; a CDN pode ser completamente omitida sem afetar a correção funcional, apenas a latência/custo de leitura.

### Mapa de Dependências

```mermaid
graph LR
    Heimdall(("🦅 Heimdall"))

    style Heimdall fill:#fff,stroke:#333,stroke-width:4px

    %% Dependencies
    Brokkr["🔨 Brokkr Operator"]
    Vanir["🔮 Vanir"]
    MinIO["💾 MinIO Stamp"]
    Vault["🔑 HashiCorp Vault"]
    CDN["☁️ Cloudflare CDN (Opcional)"]

    %% Styles
    style Brokkr fill:#ffe0b2,stroke:#e65100
    style Vanir fill:#ffe0b2,stroke:#e65100
    style MinIO fill:#ffe0b2,stroke:#e65100
    style Vault fill:#ffcdd2,stroke:#b71c1c
    style CDN fill:#ffcdd2,stroke:#b71c1c

    %% Relations
    Heimdall -- "Events" --> Brokkr
    Heimdall -- "Events" --> Vanir
    Heimdall -- "Storage" --> MinIO
    Heimdall -- "Sign" --> Vault
    Heimdall -- "Purge" --> CDN
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

Abaixo estão as decisões formais que fundamentam a arquitetura do Heimdall.

| ID                    | Título                         | Resumo da Decisão                                                                 | Impacto neste Componente                                   |
| :-------------------- | :----------------------------- | :-------------------------------------------------------------------------------- | :--------------------------------------------------------- |
| **[ADR-HEIMDALL-01]** | **Client-Side Load Balancing** | Heimdall atua como Discovery, delegando o roteamento ao Muninn SDK (CSLB).        | Elimina SPOF de Load Balancers centrais.                   |
| **[ADR-HEIMDALL-02]** | **Arquitetura Híbrida**        | Combina CDN (Static First) para escala e P2P/Cells para fallback.                 | Garante disponibilidade mesmo sem CDN.                     |
| **[ADR-HEIMDALL-03]** | **Automated Publishing**       | Publisher reage a eventos do Brokkr/Vanir para gerar mapas automaticamente.       | Mantém topologia sempre atualizada sem intervenção humana. |
| **[ADR-HEIMDALL-04]** | **JSON Assinado via HTTP**     | Topologia distribuída como documento JSON estático consumido via GET.             | Facilita cache em CDN e consumo por múltiplos SDKs.        |
| **[ADR-HEIMDALL-05]** | **Integrity First**            | Validação criptográfica obrigatória da assinatura do mapa no SDK.                 | Protege contra adulteração de rotas (tampering).           |
| **[ADR-HEIMDALL-06]** | **Cache State Machine**        | Define estados (COLD, WARM, IDLE, PANIC) e uso de ETag no SDK.                    | Comportamento previsível e eficiente de rede.              |
| **[ADR-HEIMDALL-07]** | **Seed Nodes (DNS)**           | Stamp de fallback com DNS rotativo para bootstrapping e mitigação de ataques.     | Resolve o problema do "Ovo e a Galinha".                   |
| **[ADR-HEIMDALL-08]** | **Jitter & Backoff**           | Uso de atraso aleatório e exponencial em retries para evitar Thundering Herd.     | Protege a infraestrutura durante recuperação de falhas.    |
| **[ADR-HEIMDALL-09]** | **Chaves Regionais**           | Uso de pares de chaves distintos por região para conter Blast Radius.             | Comprometimento de chave afeta apenas uma região.          |
| **[ADR-HEIMDALL-10]** | **Rotação sem Update**         | Mecanismo de Chain of Trust para rotacionar chaves sem atualizar binários do SDK. | Agilidade em resposta a incidentes de segurança.           |
| **[ADR-HEIMDALL-11]** | **Sticky Strategy**            | Priorizar sempre a "Home Cell" do merchant para maximizar cache hit e localidade. | Melhora performance e reduz latência de dados.             |
