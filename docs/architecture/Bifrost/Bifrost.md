---
id: bifrost-platform
title: Bifrost
type: Solution-Architecture
version: 2.1.0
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

---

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
| **Tablet Leader** | O nó físico do YugabyteDB que detém a autoridade de escrita para um determinado grupo de dados (Shard). |
| **Blast Radius** | "Raio de Explosão". O alcance do impacto de uma falha. A arquitetura celular visa reduzir isso a zero (apenas uma célula falha, não a plataforma). |
| **Idempotency Key** | Chave única gerada pelo SDK para garantir que uma transação não seja processada duas vezes em caso de retentativas. |

---

## 1. Sumário Executivo

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_, projetada sob uma **Arquitetura Celular Bio-Inspirada**. Diferente de gateways monolíticos ou de microsserviços tradicionais, o Bifrost opera como um organismo descentralizado, onde a inteligência é empurrada para as pontas e a infraestrutura se autogerencia.

A solução entrega infraestrutura lógica dedicada (Single-Tenant Logic) sobre um substrato físico compartilhado (Multi-Tenant Physical), alicerçada em quatro pilares estratégicos:

### 1.1 Inteligência na Borda (Edge-First)

Eliminamos os Load Balancers centralizados (SPOF). O roteamento é resolvido no dispositivo do cliente pelo **Muninn SDK** (Client-Side Load Balancing), guiado pelo mapa de topologia estático do **Heimdall**. Isso garante que a transação sempre viaje pelo caminho mais curto até o Data Center, sem "saltos" desnecessários.

### 1.2 Gravidade de Dados (Locality-Aware)

Adotamos o paradigma **"Bring Compute to Data"**. O sistema reconhece a soberania dos dados e impõe que o processamento transacional ocorra fisicamente na região de domicílio do Merchant, garantindo latência de autorização **sub-200ms** e conformidade nativa com leis de residência (GDPR/LGPD).

### 1.3 Sobrevivência Autônoma (Survival Units)

Cada Célula (UBC) é uma unidade de sobrevivência isolada. Graças ao **Yggdrasil Sidecar** e ao mecanismo de **Stand-in Processing (SiP)**, uma célula pode continuar processando e bufferizando vendas localmente mesmo se desconectada do Banco de Dados Global ou da Internet, garantindo disponibilidade (AP) em cenários de catástrofe.

### 1.4 Infraestrutura Orgânica (Mitose em Camadas)

Não dependemos de intervenção humana para escalar. O sistema opera em dois níveis de reprodução:

1. **Micro-Escala (Células):** O **Brokkr** cria novas Células (UBCs) dentro dos clusters existentes.
2. **Macro-Escala (Stamps):** O **Sindri** cria novos Clusters Físicos (Stamps) na nuvem quando a capacidade regional se esgota, garantindo escala infinita horizontal.

---

## 2. Stack Tecnológico Global

A plataforma adota uma estratégia **Polyglot mas Padronizada**, escolhendo a ferramenta certa para cada camada da arquitetura.

| Domínio | Componente | Tecnologia / Padrão | Justificativa |
| :--- | :--- | :--- | :--- |
| **Client & Edge** | **Muninn SDK** | **Mobile:** Kotlin (Android), Swift (iOS)<br>**Backend:** Java, .NET, Node.js (TS), Python<br>**Embedded:** C++ | Cobertura total de ecossistemas de pagamento (POS, Mobile, E-commerce e IoT). |
| | **Discovery** | CDN Global (Cloudflare) + DNS Seed Rotation (Fallback) | Entrega de topologia estática com latência de borda (< 5ms). |
| **Compute** | **Runtime** | **Go (Golang) 1.21+** | Baixo footprint de memória e alta concorrência para Sidecars e Gateway. |
| | **Orquestração** | **Kubernetes (K8s)** | Abstração de nuvem e gestão de ciclo de vida (StatefulSets/Operators). |
| | **Comunicação** | gRPC (Interno) / ISO 8583 (Externo) | Performance binária interna vs. Compatibilidade bancária externa. |
| **Data Plane** | **Distributed DB** | **YugabyteDB** (LSM-Tree) | Dados Transacionais (Hot) e Dados de Topologia/Config (Replicados). |
| | **Topology Store** | **YugabyteDB Global** | Metadados globais replicados via xCluster. |
| | **Cache** | Redis Cluster (L2) / In-Memory (L1) | Camadas de proteção para evitar _hot-spots_ no banco de dados. |
| **Infra & Ops** | **Automation** | **Sindri** (Global) + **Brokkr** (Local) | Sindri gerencia Clusters Físicos (Terraform/CAPI); Brokkr gerencia Células Lógicas (K8s Operator). |
| **Security** | Keycloak (Backoffice) / **Svalinn (PKI)** | Keycloak para humanos; Svalinn (mTLS) para autenticação Zero-Trust de dispositivos e serviços. |
| | **Observability** | OpenTelemetry / Prometheus | Rastreamento distribuído e métricas agnósticas de vendor. |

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

**Metadados Globais (Topologia/Leases):** Consistência Forte (CP) em nível global. Sacrificamos latência de escrita (RTT transatlântico) para garantir que dois Sindris nunca provisionem recursos conflitantes (Split-Brain)

**Motivação:** Manter a plataforma 100% free/open-source, sem restrições de licenciamento para recursos críticos de geo-partitioning.

#### 3.4.1 Tuning de Latência Global

- Para viabilizar o Cluster Esticado, os parâmetros de `raft_heartbeat_interval_ms` e `leader_lease_duration_ms` devem ser ajustados para acomodar o pior caso de latência WAN (ex: 300ms).
- Configuração Recomendada: Heartbeat = 1.5s, Election Timeout = 5s. Isso significa que uma falha global leva ~5s para ser recuperada, o que é aceitável para o Control Plane (Metadados).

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
- **Workload Type:** Utilizamos **StatefulSets** para o Huginn/Sidecar (garantindo persistência do SiP Buffer e identidade de rede estável `huginn-0`) e para o Banco de Dados. Deployments stateless são usados apenas para conectores puros.

## 4. Visão Arquitetural (Contexto e Containers Multi-Cloud)

### 4.1 Diagrama de Contexto (Nível 1)

Visão do ecossistema e atores externos.

```mermaid
C4Context
    title Diagrama de Contexto - Plataforma Bifrost

    Person(shopper, "Portador do Cartão", "Cliente final realizando a compra")
    Person(merchant, "Lojista / Merchant", "Cliente da plataforma")

    System_Boundary(bifrost_boundary, "Bifrost Payment Platform") {
        System(bifrost, "Bifrost Core", "Plataforma global de pagamentos e infraestrutura financeira.")
        System(svalinn, "Svalinn (PKI)", "Autoridade Certificadora Global.")
    }

    System_Ext(idp, "Keycloak (IDP)", "Gestão de Acesso Humano (Backoffice)")
    System_Ext(acquirer, "Adquirentes", "Cielo, Rede, Stone")

    Rel(shopper, bifrost, "Realiza Pagamento", "NFC/Chip")
    Rel(merchant, idp, "Autentica no Portal", "OIDC")
    Rel(merchant, bifrost, "Gerencia Vendas", "HTTPS")
    
    %% MUDANÇA: Devices falam com Svalinn para identidade
    Rel(bifrost, svalinn, "Emite/Valida Certificados", "gRPC/mTLS")
    
    Rel(bifrost, acquirer, "Autoriza Transações", "ISO 8583 / TCP")
```

### 4.2 Diagrama de Containers (Nível 2)

Visão da distribuição Multi-Cloud e separação de Compute (Huginn) e Data (Yggdrasil).

```mermaid
graph TB
    %% --- CAMADA 2: CÉREBRO DISTRIBUÍDO (Stretched) ---
    subgraph Global_CP ["🌍 Global Control Plane (Multi-Region)"]
        style Global_CP fill:#e8f5e9,stroke:#4caf50,color:#000

        subgraph CP_Consensus ["Stretched Metadata Store (RF=3)"]
            YB_Global_US[("YB Global (US)")]
            YB_Global_EU[("YB Global (EU)")]
            YB_Global_BR[("YB Global (BR)")]

            YB_Global_US -.- YB_Global_EU -.- YB_Global_BR
        end

        Sindri["🔥 Sindri (Active Leader)"]
        Ygg_Ctrl["🎮 Yggdrasil Controller"]

        %% Sindri usa o cluster global para lock
        Sindri -->|Lease & Lock| CP_Consensus
        Ygg_Ctrl -->|Read Topology| CP_Consensus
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

    %% 5. Replicação de Dados (APENAS MASTER DATA)
    YB_AWS -.- YB_BR -.- YB_EU

    %% NOTAS DE ESCLARECIMENTO
    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000
    Note1["⚠️ xCluster Replication:<br/>Apenas para Configurações (Master Data).<br/>Dados Transacionais (Journal) NÃO são replicados."]:::note
    YB_BR -.- Note1
```

## 5. Topologia de Infraestrutura Física

A plataforma Bifrost adota uma topologia **Multi-Region & Cell-Based**. A infraestrutura é segregada hierarquicamente para minimizar latência e reduzir o raio de explosão (Blast Radius) de falhas.

A arquitetura física divide-se em três camadas lógicas:

### 5.1 Camadas de Infraestrutura

1. **Nível 1: Borda e Cliente (The Edge)**
    - **Responsabilidade:** Entrada de baixo custo e alta disponibilidade.
    - **Componentes:**
        - **Muninn SDK:** Roda no dispositivo do cliente (não gerenciado).
        - **CDN (Heimdall):** Entrega arquivos estáticos de topologia.
        - **WAF Global:** Proteção contra DDoS e roteamento de borda (Anycast) para a região mais próxima.

2. **Nível 2: Plano de Controle Global (The Brain)**
    - **Responsabilidade:** "Fonte da Verdade" sobre onde estão os dados e inquilinos (Tenants). Não processa transações financeiras.
    - **Características:** Cluster Kubernetes pequeno, porém altamente redundante (Multi-AZ).
    - **Componentes:** Yggdrasil Controller (Gestão de Topologia), Keycloak (Identidade) e Heimdall Publisher.

3. **Nível 3: Regional Infrastructure Stamps (The Factory)**
    - **Responsabilidade:** Processamento pesado e persistência.
    - **Isolamento:** Uma Região Física é composta por **N** _Infrastructure Stamps_.
    - **Definição de Stamp:** Um cluster K8s isolado + um cluster YugabyteDB dedicado. Se um Stamp falha, apenas uma fração da região é afetada.
    - **Gestão:** O **Sindri** cria novos Stamps; O **Brokkr** preenche os Stamps com Células.
    - **Subdivisões:**
        - **Núcleo da Região:** Recursos compartilhados gerenciados pelo **Brokkr** (Ingress, Operadores de Banco, Nós de Dados YugabyteDB).
        - **Células (UBCs):** Namespaces isolados contendo a aplicação **Huginn**, **Sidecars** e **Conectores**.

### 5.2 Diagrama de Implantação Física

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
        Heimdall_CDN["🦅 Heimdall Discovery"]
        WAF["🛡️ Web App Firewall"]
    end

    %% --- NÍVEL 2: CONTROL PLANE ---
    subgraph Global_CP ["🌍 K8s Global (Gestão)"]
        style Global_CP fill:#e8f5e9,stroke:#4caf50,color:#000
        
        Sindri["🔥 Sindri (Provisioner)"]
        Ygg_Ctrl["🎮 Yggdrasil Controller"]
        Heimdall_Pub["📢 Heimdall Publisher"]
        Svalinn["🛡️ Svalinn (PKI Authority)"]
        
        Sindri -->|Cria Stamps| Region_AWS
        Ygg_Ctrl -->|Sync Topologia| Heimdall_Pub
        Heimdall_Pub -->|Push| Heimdall_CDN
    end

    %% --- NÍVEL 3: REGIONAL STAMPS ---
    subgraph Region_AWS ["🏗️ Região AWS: us-east-1"]
        style Region_AWS fill:#fff3e0,stroke:#ff9800,color:#000
        
        %% STAMP 01
        subgraph Stamp_01 ["Stamp A (Cluster K8s)"]
            style Stamp_01 fill:#fff,stroke:#333,stroke-dasharray: 5 5,color:#000
            Brokkr1["🔨 Brokkr Local"]
            YB_01[("🐘 YugabyteDB A")]
            KC_01["🔐 Keycloak Local"]
            
            subgraph UBC_01 ["🔹 UBC-01"]
                Huginn1["🐦 Huginn"]
            end
            
            KC_01 --> YB_01
        end

        %% STAMP 02
        subgraph Stamp_02 ["Stamp B (Cluster K8s)"]
            style Stamp_02 fill:#fff,stroke:#333,stroke-dasharray: 5 5,color:#000
            Brokkr2["🔨 Brokkr Local"]
            YB_02[("🐘 YugabyteDB B")]
            KC_02["🔐 Keycloak Local"]
            
            subgraph UBC_51 ["🔹 UBC-51"]
                Huginn51["🐦 Huginn"]
            end
        end
    end

    %% --- CONEXÕES ---
    SDK --> WAF --> Stamp_01
    WAF --> Stamp_02
    
    %% SDK usa Certificados do Svalinn
    SDK -.->|1. Onboarding| Svalinn
    
    Brokkr1 -.->|Reporta Capacidade| Sindri
    Brokkr2 -.->|Reporta Capacidade| Sindri
```

### 5.3 O Caminho do Dado (Data Routing Path)

Para eliminar a ambiguidade de quem decide o roteamento:

1. **Muninn SDK (Cliente):** Decide qual **Célula (UBC)** chamar com base no Mapa do Heimdall (Latência/Disponibilidade).
2. **Yggdrasil Sidecar (Servidor):** Decide qual **Shard de Banco** chamar com base na Topologia Local (Data Locality/Sharding).

```mermaid
flowchart LR
    SDK[📱 Muninn SDK] -->|1. Escolhe Célula| Ingress[🚪 Ingress UBC-01]
    Ingress --> Huginn[🐦 Huginn]
    Huginn -->|2. Localhost| Sidecar[🧭 Sidecar]
    
    Sidecar -->|3. Consulta Topologia Local| Meta[🗺️ Local Meta Store]
    Meta -.->|"Tenant A está no Shard 5"| Sidecar
    
    Sidecar -->|4. Roteia Query| Shard5[("🐘 YB Shard 5")]
```

## 6. Governança de Tenants

### 6.1 Alocação e "Vizinho Barulhento"

Para evitar que um Tenant sature o banco de dados compartilhado:

Resource Quotas: Limites de IOPS e CPU impostos no nível do banco de dados (via Operator).

Blocklist de Queries: O Yggdrasil Sidecar bloqueia automaticamente queries sem índice (Full Table Scan) antes que cheguem ao banco.

### 6.2 Migração de Região (Geo-Rebalancing)

Se um Tenant precisar mover da AWS (EUA) para Azure (Europa):

O Control Plane altera a Zone Config do Tenant.

O Banco de Dados inicia a replicação em background dos dados (migração do Tablet Leader).

Apenas após a sincronia, o DNS global vira o tráfego para a nova região, minimizando downtime.

## 7. Visão Dinâmica (Fluxos Críticos)

### 7.1 Fluxo Completo de Transação em Failover (Cross-Cell)

Este diagrama demonstra a resiliência. O Merchant é do **Stamp A** (Offline), mas está sendo atendido pelo **Stamp B**.

Graças à estratégia de _Topology-as-Master-Data_, o Sidecar não precisa consultar o Control Plane Global. Ele consulta sua réplica local da topologia para descobrir onde rotear a transação.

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

## 8. Matriz de Autenticação (Auth Personas)

| Persona | Método | Provedor | Contexto |
|---|---|---|---|
| **Dispositivo (SDK)** | mTLS (X.509) | **Svalinn** | Transações, Bootstrapping. |
| **Microserviço** | mTLS + SPIFFE | **Svalinn** | Comunicação Leste-Oeste (Pod-to-Pod). |
| **Operador Humano** | OIDC / Bearer Token | **Keycloak** | Portal Backoffice, Dashboards. |
| **Admin Sistema** | Bastion / SSH | **Teleport** | Acesso de emergência à infraestrutura. |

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
- Yggdrasil usa YugabyteDB Local como cache de roteamento global (Topologia Replicada).
- SDK consome CellDiscovery e PaymentGateway.
- Conectores de adquirentes usam ISO8583/TCP persistente.
