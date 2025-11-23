---
id: bifrost-platform
title: Bifrost
type: Solution-Architecture
version: 2.1.0
compatibility: [ "huginn-v2.1", "yggdrasil-v2.1", "muninn-v2.1" ]
tech_stack: [ "Kubernetes", "Go 1.21", "gRPC/Protobuf", "ISO8583", "FoundationDB", "Memcached", "Keycloak", "YugabyteDB"]
domain: Payments-PaaS
owners: [ "Bifrost Platform Team" ]
status: Draft
---

# 🌈 Bifrost

**Tipo:** Documento de Arquitetura de Solução (SAD)  
**Versão:** 2.1.0 (Locality-Aware)  
**Status:** Draft  

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Bifrost** | Plataforma global de Payments-as-Infrastructure multi-tenant. |
| **Huginn Node** | Unidade computacional (Compute Shard) stateless onde roda lógica de domínio. |
| **Yggdrasil Data Mesh** | Plataforma distribuída de dados (Data Shard) com roteamento global e CQRS. |
| **Célula / UBC** | Unidade Básica de Capacidade: shard lógico com isolamento e limites finos de escala. |
| **Sidecar** | Data Plane local ao Pod que resolve localização, cache, TLS, SiP e acesso ao shard. |
| **Home Region / Tablet Leader** | Região/célula que contém o primário de dados de um tenant/merchant. |
| **SiP** | Stand‑in Processing: modo offline com buffer em PV e reconciliação posterior. |
| **Adquirente** | Rede/processadora que fala ISO8583 com o Huginn via conectores dedicados. |
| **Event Sourcing** | Paradigma de persistência onde eventos imutáveis são armazenados em um Journal e projetões são reconstruídos a partir desses eventos. Histórico imutável como fonte da verdade|
| **Event Journal** | Tabela append-only que armazena todos os eventos de negócio emitidos pelo sistema. |
| **Projection** | Projeção é uma representação materializada de um estado atualizado de um modelo de negócio. |

---

## 1. Sumário Executivo

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_, projetada para oferecer infraestrutura lógica dedicada (Single-Tenant Logic) sobre um substrato físico compartilhado e distribuído (Multi-Tenant Physical).

Diferente da versão anterior (agnóstica à infraestrutura), a V2.0 adota o paradigma **"Bring Compute to Data"**. O sistema reconhece a gravidade dos dados e impõe que o processamento transacional síncrono ocorra fisicamente próximo ao local de armazenamento primário, garantindo latência de autorização sub-200ms e conformidade com leis de residência de dados (GDPR/LGPD).

---

## 2. Stack Tecnológico Global

| Domínio             | Tecnologia       | Justificativa                                                                    |
| :------------------ | :--------------- | :------------------------------------------------------------------------------- |
| **Cloud Providers** | AWS, Azure, GCP  | Estratégia agnóstica para evitar _Vendor Lock-in_ e permitir geo-redundância.    |
| **Orquestração**    | Kubernetes (K8s) | Padrão de indústria para gestão de ciclo de vida de containers e _self-healing_. |
| **Identity**        | Keycloak         | Gestão centralizada de identidade (OIDC/OAuth2) para devices e operadores.       |
| **Observabilidade** | OpenTelemetry    | Rastreamento distribuído (Tracing) unificado entre nuvens e componentes.         |

---

## 3. Princípios e Decisões Arquiteturais

### 3.1 Arquitetura "Locality-Aware" (Geo-Partitioning)

**Decisão:** O tráfego de entrada é roteado para a região onde os dados do Tenant residem (_Home Region_).

- **Motivação:** A velocidade da luz é um limite físico. Atravessar o Atlântico (LatAm -> EU) custa ~180ms de RTT, inviabilizando pagamentos em tempo real.
- **Referência:** Documentação oficial do YugabyteDB (Geo-partitioning/Geo-distribution). (Conceito de Geo-Partitioning).

### 3.2 Cell-Based Architecture (Survival Units)

**Decisão:** Cada cluster (UBC - Unidade Básica de Capacidade) é autônomo. Se a conexão global falhar, a célula continua processando localmente via _Stand-in Processing_.

- **Motivação:** Reduzir o _Blast Radius_. A falha de uma região ou do backbone de rede não deve derrubar a plataforma globalmente.
- **Referência:** _Building Evolutionary Architectures_ (Ford/Parsons) - Princípio de desacoplamento de falha.

### 3.3 Event Consistency & Projections (CQRS)

**Decisão:** A plataforma adota o padrão **CQRS** (Command Query Responsibility Segregation). A escrita é sempre um _APPEND_ (Insert) de um evento imutável, enquanto o estado (Status) é uma projeção de leitura reconstruída.

- **Write Side (Crítico):** O foco é a latência de gravação. O Sidecar grava o evento no Journal (Append-Only) e simultaneamente atualiza o cache local (RAM), garantindo a semântica **"Read-Your-Own-Writes"**. O cliente não precisa esperar o processamento assíncrono para ver o resultado da sua ação.
- **Read Side (Projeção):** Processos em background (Projectors) leem o stream de eventos e atualizam visões de leitura otimizadas (ex: Relatórios, Dashboards) em consistência eventual.

#### Figura 3.3.1 - Fluxo de Escrita e Projeção (Event Sourcing)

```mermaid
flowchart TD
    %% --- ESTILOS GERAIS ---
    classDef compute fill:#fff,stroke:#333,stroke-width:2px,color:#000
    classDef storage fill:#f3e5f5,stroke:#7b1fa2,stroke-width:2px,color:#000
    classDef cache fill:#fffde7,stroke:#fbc02d,stroke-width:2px,stroke-dasharray: 5 5,color:#000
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
        Projector -->|Upsert State| ReadDB[(Redis/Cache L2<br/>State View)]:::storage
        Sidecar -->|3. Update Local Cache| L1_Cache[🧠 L1 Cache RAM]:::cache
    end
    
    NoteNode["📝 Read-Your-Own-Writes:<br/>Sidecar atualiza cache local<br/>imediatamente após o Append."]:::note
    Sidecar -.- NoteNode
    L1_Cache -.- NoteNode
```

### 3.4 Banco de Dados Distribuído (YugabyteDB)

**Decisão:** Padronizar o armazenamento distribuído do Bifrost em YugabyteDB (Apache 2.0), substituindo CockroachDB e Postgres shardeado.

**Motivação:** Manter a plataforma 100% free/open-source, sem restrições de licenciamento para recursos críticos de geo-partitioning.

### 3.5 Modelo de Consistência (CAP Theorem)

**Decisão:**

- Saldo/Transação (Eventos): Consistência Forte (CP) dentro da região (Home Region).
- Cadastros/Config (Master Data): Consistência Eventual (AP) com cache agressivo na borda.

**Motivação:** Não é necessário pagar o custo de consenso global para alterar o endereço de uma loja, mas é vital para evitar gasto duplo (Double Spending) no saldo.

### 3.6 Otimização de Escrita (LSM Trees)

**Decisão:** O YugabyteDB será modelado com tabelas otimizadas para Time-Series/Sequential Writes (payment_journal).

**Motivação:** Aproveitar a performance máxima das LSM Trees (Log-Structured Merge-trees), onde Appends são muito mais rápidos que Random Updates.

### 3.7 Estratégia "Everything on Kubernetes" (Universal Compute Plane)

**Decisão:** Todos os componentes da plataforma, incluindo cargas de trabalho stateful (Banco de Dados YugabyteDB, Filas), devem rodar dentro de clusters Kubernetes gerenciados.

- **Motivação (Portabilidade):** O Bifrost deve ser capaz de rodar na AWS, Azure, GCP ou Bare Metal sem reescrever scripts de provisionamento (Terraform de VM proprietário). O Kubernetes atua como o "Sistema Operacional do Data Center", abstraindo a infraestrutura subjacente.
- **Motivação (Operação Unificada):** O **Brokkr** (nosso Operador) gerencia o ciclo de vida da aplicação e do banco da mesma forma (Manifestos YAML, CRDs), simplificando a stack de SRE.
- **Exceção:** Apenas recursos de "Commodity" da nuvem (Load Balancers L4, Object Storage S3/Blob) podem ser consumidos como PaaS externo, pois são interfaces padronizadas.

## 4. Visão Arquitetural (C4 Model)

### 4.1 Diagrama de Contexto (Nível 1)

Visão do ecossistema e atores externos.

```mermaid
C4Context
    title Diagrama de Contexto - Plataforma Bifrost

    Person(shopper, "Portador do Cartão", "Cliente final realizando a compra")
    Person(merchant, "Lojista / Merchant", "Cliente da plataforma")

    System_Boundary(bifrost_boundary, "Bifrost Payment Platform") {
        System(bifrost, "Bifrost Core", "Plataforma global de pagamentos e infraestrutura financeira.")
    }

    System_Ext(idp, "Keycloak (IDP)", "Gestão de Identidade e Acesso (IAM)")
    System_Ext(acquirer, "Adquirentes", "Cielo, Rede, Stone, Getnet (Processamento Financeiro)")
    System_Ext(cloud_provider, "Cloud Providers", "AWS, Azure, GCP (Infraestrutura)")

    Rel(shopper, bifrost, "Realiza Pagamento (Card/Pix)", "HTTPS/ISO")
    Rel(merchant, bifrost, "Gerencia Conta e Vendas", "HTTPS/Portal")
    Rel(bifrost, idp, "Autentica Devices e Usuários", "OIDC/mTLS")
    Rel(bifrost, acquirer, "Autoriza Transações", "ISO 8583 / TCP")
```

### 4.2 Diagrama de Containers (Nível 2)

Visão da distribuição Multi-Cloud e separação de Compute (Huginn) e Data (Yggdrasil).

```mermaid
graph TB
    %% --- CAMADA 1: CLIENTE E BORDA ---
    subgraph Client_Layer ["📱 Dispositivos Globais"]
        style Client_Layer fill:#f9f9f9,stroke:#666,color:#000
        SDK["📦 Muninn SDK"]
    end

    subgraph Edge_Layer ["☁️ Global Edge / CDN"]
        style Edge_Layer fill:#e3f2fd,stroke:#2196f3,color:#000
        Heimdall_CDN["🦅 Heimdall Discovery<br/>(Arquivos de Topologia)"]
        WAF["🛡️ Global Traffic Manager<br/> (Anycast)"]
    end

    %% --- CAMADA 2: CÉREBRO (CONTROL PLANE) ---
    subgraph Global_CP ["🌍 K8s Global (Gestão)"]
        style Global_CP fill:#e8f5e9,stroke:#4caf50,color:#000
        
        FDB[("📚 FoundationDB<br/>Global Map")]
        Ygg_Ctrl["🎮 Yggdrasil Controller<br/>(Orquestrador Mestre)"]
        
        Ygg_Ctrl <--> FDB
        Ygg_Ctrl -->|Publica Topologia| Heimdall_CDN
    end

    %% --- CAMADA 3: FACTORY FLOORS (MULTI-CLOUD) ---
    
    %% REGIÃO 1: AWS (US)
    subgraph Cloud_AWS ["☁️ AWS: us-east-1"]
        style Cloud_AWS fill:#fff3e0,stroke:#ff9800,color:#000
        
        subgraph AWS_Core ["K8s Cluster A"]
            style AWS_Core fill:none,stroke:#333,stroke-dasharray: 5 5,color:#000
            
            Brokkr_AWS["🔨 Brokkr US"]
            Ingress_AWS["🚪 Ingress US"]
            YB_AWS[("🐘 YugabyteDB<br/>Shard US")]
            
            Cells_AWS["🔹 Active UBCs<br/>(Processamento US)"]
        end
    end

    %% REGIÃO 2: AZURE (BR)
    subgraph Cloud_Azure ["☁️ Azure: brazil-south"]
        style Cloud_Azure fill:#e1f5fe,stroke:#039be5,color:#000
        
        subgraph Azure_Core ["K8s Cluster B"]
            style Azure_Core fill:none,stroke:#333,stroke-dasharray: 5 5,color:#000
            
            Brokkr_BR["🔨 Brokkr BR"]
            Ingress_BR["🚪 Ingress BR"]
            YB_BR[("🐘 YugabyteDB<br/>Shard BR")]
            
            Cells_BR["🔹 Active UBCs<br/>(Processamento BR)"]
        end
    end

    %% REGIÃO 3: GCP (EU)
    subgraph Cloud_GCP ["☁️ GCP: europe-west3"]
        style Cloud_GCP fill:#f3e5f5,stroke:#8e24aa,color:#000
        
        subgraph GCP_Core ["K8s Cluster C"]
            style GCP_Core fill:none,stroke:#333,stroke-dasharray: 5 5,color:#000
            
            Brokkr_EU["🔨 Brokkr EU"]
            Ingress_EU["🚪 Ingress EU"]
            YB_EU[("🐘 YugabyteDB<br/>Shard EU")]
            
            Cells_EU["🔹 Active UBCs<br/>(Processamento EU)"]
        end
    end

    %% --- CONEXÕES ---

    %% 1. Cliente acessa Borda
    SDK -->|1. Discovery| Heimdall_CDN
    SDK -->|2. Roteamento Inteligente| WAF

    %% 2. Borda distribui para Regiões (Geo-Routing)
    WAF -->|Latência < 50ms| Ingress_AWS
    WAF -->|Latência < 50ms| Ingress_BR
    WAF -->|Latência < 50ms| Ingress_EU

    %% 3. Fluxo Interno nas Regiões (Simplificado)
    Ingress_AWS --> Cells_AWS --> YB_AWS
    Ingress_BR --> Cells_BR --> YB_BR
    Ingress_EU --> Cells_EU --> YB_EU

    %% 4. Gestão Global (Control Plane -> Regiões)
    Ygg_Ctrl -.->|Sync & Comandos| Brokkr_AWS
    Ygg_Ctrl -.->|Sync & Comandos| Brokkr_BR
    Ygg_Ctrl -.->|Sync & Comandos| Brokkr_EU

    %% 5. Replicação de Dados (Opcional / Async)
    %% As linhas pontilhadas representam a replicação X-Cluster do Yugabyte se configurada
    YB_AWS -.- YB_BR -.- YB_EU
```

## 5. Governança de Tenants

### 5.1 Alocação e "Vizinho Barulhento"

Para evitar que um Tenant sature o banco de dados compartilhado:

Resource Quotas: Limites de IOPS e CPU impostos no nível do banco de dados (via Operator).

Blocklist de Queries: O Yggdrasil Sidecar bloqueia automaticamente queries sem índice (Full Table Scan) antes que cheguem ao banco.

5.2 Migração de Região (Geo-Rebalancing)

Se um Tenant precisar mover da AWS (EUA) para Azure (Europa):

O Control Plane altera a Zone Config do Tenant.

O Banco de Dados inicia a replicação em background dos dados (migração do Tablet Leader).

Apenas após a sincronia, o DNS global vira o tráfego para a nova região, minimizando downtime.

## X. Especificação de Contratos (Contract‑First)

Esta seção complementa o SAD com contratos formais mínimos para geração por IA.  
Os contratos abaixo são normativos e devem ser usados para gerar stubs e validação.

### X.1 Contrato Público SDK → Huginn (Gateway)

```protobuf
syntax = "proto3";
package bifrost.public.v1;

service PaymentGateway {
  rpc Authorize (AuthorizeRequest) returns (AuthorizeResponse);
  rpc Confirm   (ConfirmRequest)   returns (ConfirmResponse);
  rpc Cancel    (CancelRequest)    returns (CancelResponse);
  rpc Reverse   (ReverseRequest)   returns (ReverseResponse);
}

message AuthorizeRequest {
  string tenant_id = 1;
  string merchant_id = 2;
  string device_id = 3;
  string product = 4;      // CREDIT|DEBIT|VOUCHER
  string pan_token = 5;    // E2EE payload/token
  string pan_bin = 6;      // opcional
  string card_brand = 7;   // opcional
  double amount = 8;
  string idempotency_key = 9;
  string correlation_id = 10;
}

message AuthorizeResponse {
  string payment_id = 1;
  bool approved = 2;
  string response_code = 3;
  string processed_by_cell = 4; // Huginn/Cell
  string processed_by_acquirer = 5;
}

message ConfirmRequest { string tenant_id=1; string payment_id=2; string correlation_id=3; }
message ConfirmResponse { string payment_id=1; bool confirmed=2; string response_code=3; }

message CancelRequest { string tenant_id=1; string payment_id=2; string correlation_id=3; }
message CancelResponse { string payment_id=1; bool canceled=2; string response_code=3; }

message ReverseRequest { string tenant_id=1; string payment_id=2; string correlation_id=3; }
message ReverseResponse { string payment_id=1; bool reversed=2; string response_code=3; }
```

### X.2 Contrato Discovery (SDK → Control Plane)

```protobuf
syntax = "proto3";
package bifrost.discovery.v1;

service CellDiscovery {
  rpc ResolveCell (ResolveCellRequest) returns (ResolveCellResponse);
}

message ResolveCellRequest {
  string tenant_id = 1;
  string merchant_id = 2;
  string device_id = 3;
  string region_hint = 4; // opcional
}

message ResolveCellResponse {
  string huginn_base_url = 1;
  string cell_id = 2;
  string ttl_seconds = 3;
}
```

---

## Y. Dependências Explícitas

- Huginn Nodes dependem do Yggdrasil Sidecar para qualquer leitura/escrita.
- Yggdrasil usa FoundationDB como roteamento global.
- SDK consome CellDiscovery e PaymentGateway.
- Conectores de adquirentes usam ISO8583/TCP persistente.

## Diagramas

### Fluxo Completo de Transação em Failover (Cross-Cell)

Este diagrama demonstra a resiliência. O Merchant é da Célula 01, mas está sendo atendido pela Célula 02. O Sidecar da Célula 02 usa o FoundationDB para descobrir onde buscar os dados no Yugabyte global.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Smart SDK
    box "UBC-02 (Célula de Failover)" #f4f6f7
        participant Huginn as 🐦 Huginn Orch
        participant Sidecar as 🧭 Yggdrasil Sidecar
    end
    participant FDB as 📚 FoundationDB (Global Map)
    participant Yugabyte as 🐘 YugabyteDB (Global Data)
    participant Connector as 🔌 Acquirer Conn

    Note over SDK, Huginn: Failover: SDK detecta UBC-01 offline
    SDK->>Huginn: Authorize(Merchant="M-01", UBC="02")
    
    Huginn->>Sidecar: GetContext(Merchant="M-01")
    
    Note right of Sidecar: Cache Miss Local (Dados não são daqui)
    Sidecar->>FDB: GetTopology("M-01")
    FDB-->>Sidecar: { Home: "UBC-01", Region: "us-east" }
    
    Note right of Sidecar: Leitura Transversal (Cross-Region)
    Sidecar->>Yugabyte: SELECT * FROM Merchant WHERE ID="M-01"
    Yugabyte-->>Sidecar: {Result (via RPC interno)}
    
    Sidecar-->>Huginn: Contexto Enriquecido
    
    Huginn->>Huginn: Executa Regras de Negócio
    Huginn->>Connector: Processar Pagamento (ISO8583)
    Connector-->>Huginn: Aprovado
    
    Note over Huginn, Yugabyte: Event Sourcing (Persistência do Fato)
    
    %% CORREÇÃO: Publicação de Evento em vez de Save Genérico
    Huginn->>Sidecar: PublishEvent(Type="AUTHORIZED", Payload={...})
    
    %% CORREÇÃO: Insert no Journal (Append-Only)
    Note right of Yugabyte: Partition Key roteia para<br/>Shard da UBC-01 (Home)
    Sidecar->>Yugabyte: INSERT INTO payment_journal (Tenant, PayID...)
    
    Huginn-->>SDK: 200 OK
```

## 6. Topologia de Infraestrutura Física

A plataforma Bifrost adota uma topologia **Multi-Region & Cell-Based**. A infraestrutura é segregada hierarquicamente para minimizar latência e reduzir o raio de explosão (Blast Radius) de falhas.

A arquitetura física divide-se em três camadas lógicas:

### 6.1 Camadas de Infraestrutura

1. **Nível 1: Borda e Cliente (The Edge)**
    - **Responsabilidade:** Entrada de baixo custo e alta disponibilidade.
    - **Componentes:**
        - **Muninn SDK:** Roda no dispositivo do cliente (não gerenciado).
        - **CDN (Heimdall):** Entrega arquivos estáticos de topologia.
        - **WAF Global:** Proteção contra DDoS e roteamento de borda (Anycast) para a região mais próxima.

2. **Nível 2: Plano de Controle Global (The Brain)**
    - **Responsabilidade:** "Fonte da Verdade" sobre onde estão os dados e inquilinos (Tenants). Não processa transações financeiras.
    - **Características:** Cluster Kubernetes pequeno, porém altamente redundante (Multi-AZ).
    - **Componentes:** FoundationDB (Mapa de Shards), Keycloak (Identidade) e Controladores Globais.

3. **Nível 3: Clusters Regionais (The Factory)**
    - **Responsabilidade:** Processamento pesado, persistência de dados e conexão com adquirentes.
    - **Isolamento:** Cada Região Física (ex: `aws-us-east-1`, `azure-br-south`) possui seu próprio **Cluster Kubernetes independente**.
    - **Subdivisões:**
        - **Núcleo da Região:** Recursos compartilhados gerenciados pelo **Brokkr** (Ingress, Operadores de Banco, Nós de Dados YugabyteDB).
        - **Células (UBCs):** Namespaces isolados contendo a aplicação **Huginn**, **Sidecars** e **Conectores**.

### 6.2 Diagrama de Implantação Física

O diagrama abaixo ilustra a relação entre os componentes globais e regionais, destacando o isolamento das Células (UBCs) dentro de um Cluster Regional.

```mermaid
graph TB
    %% --- NÍVEL 1: CLIENTE E BORDA ---
    subgraph Client_Layer ["📱 Dispositivos & Clientes"]
        style Client_Layer fill:#f9f9f9,stroke:#666,color:#000
        SDK["📦 Muninn SDK"]
    end

    subgraph Edge_Layer ["☁️ Edge Network / CDN"]
        style Edge_Layer fill:#e3f2fd,stroke:#2196f3,color:#000
        Heimdall_CDN["🦅 Heimdall Discovery Files"]
        WAF["🛡️ Web App Firewall"]
    end

    %% --- NÍVEL 2: CONTROL PLANE ---
    subgraph Global_CP ["🌍 K8s Global (Gestão)"]
        style Global_CP fill:#e8f5e9,stroke:#4caf50,color:#000
        
        FDB[("📚 FoundationDB<br/>Topology Map")]
        Ygg_Ctrl["🎮 Yggdrasil Controller"]
        Heimdall_Pub["📢 Heimdall Publisher"]
        Keycloak["🔐 Keycloak Identity"]

        Ygg_Ctrl --> FDB
        Heimdall_Pub -->|Push| Heimdall_CDN
    end

    %% --- NÍVEL 3: CLUSTER REGIONAL ---
    subgraph Region_AWS ["🏗️ K8s AWS: us-east-1"]
        style Region_AWS fill:#fff3e0,stroke:#ff9800,color:#000
        
        subgraph Region_Core ["Núcleo da Região (Shared)"]
            style Region_Core fill:none,stroke:#333,stroke-dasharray: 5 5,color:#000
            
            Brokkr["🔨 Brokkr Operator"]
            Ingress["🚪 Ingress Controller"]
            
            subgraph Data_Nodes ["Data Layer"]
                style Data_Nodes fill:none,stroke:#ffecb3,color:#000
                YB_Op["🤖 Yugabyte Operator"]
                Yuga_TServer[("🐘 YugabyteDB<br/>Tablet Servers (NVMe)")]
            end
        end

        %% CÉLULA 01 (ORIGINAL)
        subgraph UBC_01 ["🔹 UBC-01 (Namespace)"]
            style UBC_01 fill:#f5f5f5,stroke:#333,stroke-dasharray: 5 5,color:#000

            subgraph Pod_Huginn_01 ["Pod: Huginn Unit"]
                style Pod_Huginn_01 fill:#fff,stroke:#999,color:#000
                Huginn1["🐦 Huginn App"]
                Sidecar1["🧭 Yggdrasil Sidecar"]
                SiP1[("💾 PVC: SiP Buffer")]
            end
            
            subgraph Pod_Conn_01 ["Pod: Conectores"]
                style Pod_Conn_01 fill:#fff,stroke:#999,color:#000
                Conn_Cielo1["🔌 Conector Cielo"]
            end
        end

        %% CÉLULA 02 (CLONE COMPLETO)
        subgraph UBC_02 ["🔹 UBC-02 (Namespace)"]
            style UBC_02 fill:#f5f5f5,stroke:#333,stroke-dasharray: 5 5,color:#000
            
            subgraph Pod_Huginn_02 ["Pod: Huginn Unit"]
                style Pod_Huginn_02 fill:#fff,stroke:#999,color:#000
                Huginn2["🐦 Huginn App"]
                Sidecar2["🧭 Yggdrasil Sidecar"]
                SiP2[("💾 PVC: SiP Buffer")]
            end

            subgraph Pod_Conn_02 ["Pod: Conectores"]
                style Pod_Conn_02 fill:#fff,stroke:#999,color:#000
                Conn_Cielo2["🔌 Conector Cielo"]
            end
        end
    end

    %% --- CONEXÕES ---

    %% 1. Discovery & Entrada
    SDK -->|1. Get Topology| Heimdall_CDN
    SDK -->|2. Authorize| WAF
    WAF --> Ingress
    Ingress -->|Roteia p/ Célula| Huginn1
    Ingress -.->|Failover/Scale| Huginn2

    %% 2. Gestão de Dados (Operators)
    YB_Op -.->|Gerencia| Yuga_TServer

    %% 3. Internals UBC-01
    Huginn1 <-->|localhost| Sidecar1
    Sidecar1 <-->|Persistência| SiP1
    Huginn1 -->|gRPC| Conn_Cielo1
```
