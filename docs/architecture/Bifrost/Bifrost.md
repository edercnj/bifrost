---
id: bifrost-platform
title: Bifrost
type: Solution-Architecture
version: 2.1.0 (Locality-Aware)
compatibility: [ "huginn-v2.1", "yggdrasil-v2.1", "muninn-v2.1" ]
tech_stack: [ "Kubernetes", "Go 1.21", "gRPC/Protobuf", "ISO8583", "Memcached", "Keycloak", "YugabyteDB"]
domain: Payments-PaaS
owners: [ "Bifrost Platform Team" ]
status: Draft
---

# 🌈 Bifrost

**Tipo:** Documento de Arquitetura de Solução (SAD)  
**Versão:** 2.1.0 (Locality-Aware)  
**Status:** Draft  

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Bifrost** | Plataforma global de _Payments-as-Infrastructure_ multi-tenant. O sistema como um todo. |
| **Huginn** | O "Cérebro". Unidade computacional (Compute Shard) stateless onde roda a lógica de domínio e regras de negócio. |
| **Muninn** | O "Mensageiro". SDK inteligente que roda no dispositivo do cliente, responsável por coleta de dados e roteamento (CSLB). |
| **Yggdrasil** | A "Árvore da Vida". Malha de dados distribuída (_Data Mesh_) que abstrai a complexidade de armazenamento global. |
| **Heimdall** | O "Vigia". Serviço de descoberta que entrega o mapa de topologia para os clientes saberem onde conectar. |
| **Sindri** | O "Arquiteto". Operador Global que provisiona Clusters Físicos (Stamps) na nuvem quando a capacidade regional esgota. |
| **Brokkr** | O "Ferreiro". Operador Local (por Cluster) que gerencia o ciclo de vida lógico das Células (UBCs) dentro de um Stamp. |
| **Infrastructure Stamp** | Unidade física de isolamento contendo 1 Cluster K8s e 1 Cluster de Dados. Uma região pode ter múltiplos Stamps. |
| **Survival Unit** | Conceito arquitetural onde cada Célula é capaz de sobreviver sozinha (modo offline) mesmo se desconectada do resto do mundo. |
| **Sidecar** | Proxy de dados (Data Plane) acoplado ao Pod do Huginn. Resolve cache, mTLS, localização de dados e bufferização (SiP). |
| **Geo-Partitioning** | Estratégia de fixar dados fisicamente em regiões geográficas específicas (ex: Dados BR no Brasil) para conformidade e baixa latência. |
| **Locality-Aware** | Capacidade do sistema de reconhecer a origem da chamada e roteá-la para a infraestrutura física mais próxima dos dados. |
| **CQRS** | _Command Query Responsibility Segregation_. Padrão que separa a via de escrita (rápida, append-only) da via de leitura (projeções otimizadas). |
| **Event Sourcing** | Paradigma onde o estado não é guardado, mas sim derivado de um histórico imutável de eventos (_Event Journal_). |
| **SiP** | _Stand-in Processing_. Modo de contingência onde transações são aceitas e bufferizadas em disco local quando o banco global está indisponível. |
| **Anycast** | Metodologia de rede onde um único IP global roteia o tráfego automaticamente para o Data Center mais próximo do usuário. |

## 1. Sumário Executivo

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_, projetada sob uma **Arquitetura Celular Bio-Inspirada**. Diferente de gateways monolíticos ou de microsserviços tradicionais, o Bifrost opera como um organismo descentralizado, onde a inteligência é empurrada para as pontas e a infraestrutura se autogerencia.

A solução entrega infraestrutura lógica dedicada (Single-Tenant Logic) sobre um substrato físico compartilhado (Multi-Tenant Physical), alicerçada em quatro pilares estratégicos:

1. **Inteligência na Borda (Edge-First):** Eliminamos Load Balancers centralizados (SPOF). O roteamento é resolvido no dispositivo pelo **Muninn SDK**, guiado pelo mapa do **Heimdall**.
2. **Gravidade de Dados (Locality-Aware):** Adotamos o paradigma "Bring Compute to Data". O processamento ocorre na região de domicílio do Merchant, garantindo latência sub-200ms e soberania de dados.
3. **Sobrevivência Autônoma (Survival Units):** Cada Célula (UBC) pode processar vendas localmente (Offline/SiP) mesmo se desconectada do backbone global.
4. **Infraestrutura Orgânica:** O sistema escala via mitose em dois níveis: Células (geridas pelo **Brokkr**) e Clusters Físicos (geridos pelo **Sindri**).

## 2. Stack Tecnológico

A plataforma adota uma estratégia **Polyglot mas Padronizada**, escolhendo a ferramenta certa para cada camada da arquitetura.

| Domínio | Componente | Tecnologia / Padrão | Justificativa |
| :--- | :--- | :--- | :--- |
| **Client & Edge** | **Muninn SDK** | Kotlin, Swift, C++, Java, .NET | Cobertura total de ecossistemas (POS, Mobile, Backend). |
| | **Discovery** | CDN Global (Cloudflare) + DNS Seed | Entrega de topologia estática com latência < 5ms. |
| **Compute** | **Runtime** | **Go (Golang) 1.21+** | Baixo footprint e alta concorrência para Sidecars. |
| | **Orquestração** | **Kubernetes (K8s)** | Abstração de nuvem e gestão de ciclo de vida. |
| | **Comunicação** | gRPC (Interno) / ISO 8583 (Externo) | Performance binária vs. Compatibilidade bancária. |
| **Data Plane** | **Distributed DB** | **YugabyteDB** (LSM-Tree) | Dados Transacionais (Hot) e Config (Replicados). |
| | **Cache** | Redis Cluster (L2) / In-Memory (L1) | Proteção contra hot-spots. |
| **Infra & Ops** | **Automation** | **Sindri** (Global) + **Brokkr** (Local) | Provisionamento de Clusters Físicos e Células Lógicas. |
| **Security** | **Auth** | **Svalinn (PKI)** / Keycloak | mTLS Zero-Trust para máquinas; OIDC para humanos. |

---

## 3. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a filosofia de design e a organização estrutural dos componentes, do nível macro (Global) ao micro (Físico).

### 3.1 Drivers Arquiteturais

A arquitetura do Bifrost resolve o trilema de **Consistência, Latência e Disponibilidade** através de decisões rígidas:

1.  **Locality-Aware (Geo-Partitioning):** O tráfego de entrada é roteado para a região onde os dados residem. Respeitamos a velocidade da luz; não fazemos transações transatlânticas síncronas.
2.  **CQRS & Event Sourcing:** A escrita é sempre um *APPEND* (rápido e imutável). O estado atual (saldo) é uma projeção reconstruída assincronamente ou via cache local.
3.  **Universal Compute Plane:** Todos os componentes, incluindo bancos de dados, rodam em Kubernetes, permitindo portabilidade total entre AWS, Azure, GCP e Bare Metal.

#### Fluxo de Escrita e Projeção (Event Sourcing)

```mermaid
flowchart TD
    classDef compute fill:#fff,stroke:#333,stroke-width:2px,color:#000
    classDef storage fill:#f3e5f5,stroke:#7b1fa2,stroke-width:2px,color:#000
    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000

    subgraph Write_Side ["Write Side (Latency Critical)"]
        direction TB
        style Write_Side fill:#ffebee,stroke:#d32f2f,color:#000
        Huginn[🐦 Huginn Orchestrator]:::compute -->|1. Gera Evento| Sidecar[🧭 Sidecar]:::compute
        Sidecar -->|2. Append Only| Journal[(🐘 YugabyteDB<br/>Table: Journal)]:::storage
    end
    
    subgraph Read_Side ["Read Side (Projeção Async)"]
        direction TB
        style Read_Side fill:#e3f2fd,stroke:#1976d2,color:#000
        Journal -.->|Async Stream / CDC| Projector[🎥 Projector Service]:::compute
        Projector -->|Upsert State| ReadDB[(Redis/Cache L2)]:::storage
        Sidecar -->|3. Update Local Cache| L1_Cache[🧠 L1 Cache RAM]
    end
    
    NoteNode["📝 Read-Your-Own-Writes:<br/>Sidecar atualiza cache local<br/>imediatamente após o Append."]:::note
    Sidecar -.- NoteNode
```

### 3.2 Visão C4 (Contexto e Containers)

Utilizamos o modelo C4 para ilustrar as fronteiras do sistema.

#### 3.2.1 Diagrama de Contexto (Nível 1)

```mermaid
C4Context
    title Diagrama de Contexto - Plataforma Bifrost

    Person(shopper, "Portador do Cartão", "Cliente final")
    Person(merchant, "Lojista / Merchant", "Cliente da plataforma")

    System_Boundary(bifrost_boundary, "Bifrost Payment Platform") {
        System(bifrost, "Bifrost Core", "Plataforma global de pagamentos.")
        System(svalinn, "Svalinn (PKI)", "Autoridade Certificadora Global.")
    }

    System_Ext(idp, "Keycloak (IDP)", "Gestão de Acesso Humano")
    System_Ext(acquirer, "Adquirentes", "Cielo, Rede, Stone")

    Rel(shopper, bifrost, "Pagamento", "NFC/Chip")
    Rel(merchant, idp, "Portal", "OIDC")
    Rel(bifrost, svalinn, "Identidade mTLS", "gRPC")
    Rel(bifrost, acquirer, "Autorização", "ISO 8583")
```

#### 3.2.2 Diagrama de Containers Multi-Cloud (Nível 2)

Visão da distribuição global, separando o Controle (Control Plane) da Execução (Factory Floors).

```mermaid
graph TB
    subgraph Global_CP ["🌍 Global Control Plane"]
        style Global_CP fill:#e8f5e9,stroke:#4caf50
        Sindri["🔥 Sindri"]
        Ygg_Ctrl["🎮 Yggdrasil Ctrl"]
        YB_Global[("🐘 YB Global (Meta)")]
        Sindri --> YB_Global
    end

    subgraph Region_AWS ["☁️ AWS (US)"]
        style Region_AWS fill:#fff3e0,stroke:#ff9800
        Brokkr_US["🔨 Brokkr US"]
        Cells_US["🔹 Células US"]
        YB_US[("🐘 Shard US")]
    end

    subgraph Region_Azure ["☁️ Azure (BR)"]
        style Region_Azure fill:#e1f5fe,stroke:#039be5
        Brokkr_BR["🔨 Brokkr BR"]
        Cells_BR["🔹 Células BR"]
        YB_BR[("🐘 Shard BR")]
    end

    SDK -->|Roteamento| Cells_US
    SDK -->|Roteamento| Cells_BR
    
    Ygg_Ctrl -.->|Sync| Brokkr_US
    Ygg_Ctrl -.->|Sync| Brokkr_BR
```

## 3.3 Topologia de Infraestrutura Física

A infraestrutura organiza-se em três camadas lógicas de defesa e processamento:

- **Nível 1 - Borda (The Edge):** Muninn SDK, CDN (Heimdall) e WAF. Responsável pela velocidade e proteção contra DDoS.
- **Nível 2 - Plano de Controle (The Brain):** Sindri, Yggdrasil Controller, Svalinn. Responsável pela governança e "Fonte da Verdade". Não processa pagamentos.
- **Nível 3 - Regional Stamps (The Factory):** Unidades de força bruta. Cada região possui múltiplos **Stamps** (Cluster K8s + YugabyteDB isolados). Dentro dos Stamps, vivem as **Células (UBCs)**.

```mermaid
graph TB
    subgraph Client_Layer ["📱 Nível 1: Borda"]
        SDK["📦 Muninn SDK"]
        WAF["🛡️ WAF Global"]
    end

    subgraph Global_CP ["🌍 Nível 2: Control Plane"]
        Sindri["🔥 Sindri"]
        Svalinn["🛡️ Svalinn"]
    end

    subgraph Region_AWS ["🏗️ Nível 3: Regional Stamps"]
        subgraph Stamp_01 ["Stamp A"]
            Brokkr1["🔨 Brokkr"]
            subgraph UBC_01 ["🔹 Célula 01"]
                Huginn1["🐦 Huginn"]
            end
        end
    end

    SDK --> WAF --> Stamp_01
    SDK -.->|Onboarding| Svalinn
    Brokkr1 -.->|Reporta| Sindri
```

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

Como a plataforma se comporta durante a execução de uma transação e como os dados fluem entre os componentes.

### 4.1 O Caminho do Dado (Data Routing Path)

Eliminamos a ambiguidade de roteamento:

1. Muninn SDK: Escolhe a Célula (Latência/Disponibilidade).

2. Yggdrasil Sidecar: Escolhe o Shard de Banco (Data Locality).

```mermaid
flowchart LR
    SDK[📱 Muninn SDK] -->|1. Escolhe Célula| Ingress[🚪 Ingress UBC-01]
    Ingress --> Huginn[🐦 Huginn]
    Huginn -->|2. Localhost| Sidecar[🧭 Sidecar]
    
    Sidecar -->|3. Consulta Topologia| Meta[🗺️ Local Meta Store]
    Meta -.->|"Tenant A -> Shard 5"| Sidecar
    
    Sidecar -->|4. Roteia Query| Shard5[("🐘 YB Shard 5")]
```

### 4.2 Fluxo Transacional Seguro (Zero Trust & Failover)

Este fluxo demonstra uma transação completa, enfatizando a **segurança mTLS (via Svalinn)** e a capacidade de **Cross-Cell Routing** em caso de failover.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Smart SDK
    box "Stamp B (Célula de Failover)" #f4f6f7
        participant Ingress as 🛡️ Sidecar/Ingress
        participant Huginn as 🐦 Huginn Logic
        participant LocalYB as 🐘 Local YB (Topology)
    end
    
    participant RemoteYB as 🐘 Remote YB (Data/Stamp A)
    participant Connector as 🔌 Acquirer Conn

    Note over SDK, Ingress: 1. Segurança Zero Trust (Svalinn)
    SDK->>Ingress: Handshake mTLS (Certificado Cliente)
    
    alt Certificado Inválido / Revogado
        Ingress--xSDK: TLS Alert: Bad Certificate (Drop)
    else Certificado Válido
        Ingress->>Ingress: Extrai Merchant-ID do Certificado
        Ingress->>Huginn: Forward(Payload + Header: X-Merchant-ID)
    end
    
    Note over Huginn: 2. Negócio & Contexto
    Huginn->>Ingress: GetContext(Header: X-Merchant-ID)
    
    Note right of Ingress: Cache Miss Local.<br/>Consultando Topologia Local.
    Ingress->>LocalYB: SELECT home_stamp FROM sys_topology WHERE id="M-01"
    LocalYB-->>Ingress: { Home: "Stamp-A" }
    
    Note right of Ingress: Leitura Transversal (Cross-Stamp)
    Ingress->>RemoteYB: SELECT * FROM Merchant WHERE ID="M-01"
    RemoteYB-->>Ingress: {Result (via RPC direto)}
    
    Ingress-->>Huginn: Contexto Enriquecido
    
    Huginn->>Huginn: Executa Regras de Negócio
    Huginn->>Connector: Processar Pagamento (ISO8583)
    Connector-->>Huginn: Aprovado
    
    Note over Huginn, RemoteYB: Event Sourcing (Persistência)
    Huginn->>Ingress: PublishEvent(Type="AUTHORIZED", Payload={...})
    
    Note right of RemoteYB: Dados gravados no Home Stamp<br/>mesmo processados no Stamp B
    Ingress->>RemoteYB: INSERT INTO payment_journal (Tenant...)
    
    Huginn-->>SDK: 200 OK
```

## 5. Resiliência e Continuidade

A sobrevivência do sistema não é um acidente, mas uma característica arquitetural.

### 5.1 Survival Units (Unidades de Sobrevivência)

Cada Célula (UBC) é desenhada para operar em isolamento total. Se o cabo de rede que conecta o Stamp à Internet for cortado, a célula ainda pode:

1. Receber transações da rede local (se houver conectividade de borda).
2. Processar regras de negócio básicas (limites locais).
3. Bufferizar vendas em disco criptografado.

### 5.2 Stand-in Processing (SiP)

Modo de contingência ativado automaticamente pelo Sidecar quando o banco de dados principal está indisponível. Garante disponibilidade (AP) em detrimento da consistência imediata.

- **Mecanismo:** Gravação em PVC (Disco Local) Criptografado.
- **Recuperação:** Processo de "Drenagem" assim que o banco retorna.

### 5.3 Redução de Blast Radius

- **Falha de Célula:** Afeta apenas 1% dos tenants do Stamp.
- **Falha de Stamp:** Afeta apenas uma fração da Região (failover para outro Stamp).
- **Falha de Região:** Afeta apenas clientes daquela geografia (isolamento por Geo-Partitioning).

## 6. Governança e Operação

### 6.1 Matriz de Autenticação (Zero Trust)

| Persona | Método | Provedor | Contexto |
| --- | --- | --- | --- |
| Dispositivo (SDK) | mTLS (X.509) | Svalinn | Transações, Bootstrapping. |
| Microserviço | mTLS + SPIFFE | Svalinn | Comunicação Leste-Oeste (Pod-to-Pod). |
| Operador Humano | OIDC / Bearer | Keycloak | Portal Backoffice, Dashboards. |
| Admin Sistema | Bastion / SSH | Teleport | Acesso de emergência. |

## 6.2 Governança de Tenants

- **Resource Quotas:** Limites de IOPS e CPU impostos por Tenant para evitar o efeito "Vizinho Barulhento".
- **Geo-Rebalancing:** Processo de migração de dados de um Tenant entre regiões (ex: US -> EU) orquestrado pelo Control Plane, garantindo conformidade legal.

## X. Especificações de Interfaces (Contratos)

### X.1 Contrato Público SDK → Huginn

```protobuf
syntax = "proto3";
package bifrost.public.v1;

service PaymentGateway {
  rpc Authorize (AuthorizeRequest) returns (AuthorizeResponse);
  rpc Confirm   (ConfirmRequest)   returns (ConfirmResponse);
  rpc Cancel    (CancelRequest)    returns (CancelResponse);
  rpc Reverse   (ReverseRequest)   returns (ReverseResponse);
}
```

### X.2 Contrato Discovery (SDK → Heimdall)

```protobuf
service CellDiscovery {
  rpc ResolveCell (ResolveCellRequest) returns (ResolveCellResponse);
}
```

## Y. Dependências Explícitas

- Huginn depende do Yggdrasil Sidecar para I/O.
- Yggdrasil depende do YugabyteDB para persistência.
- SDK consome Heimdall (Topologia) e Svalinn (Identidade).
- Conectores dependem de links ISO8583/TCP com adquirentes.
