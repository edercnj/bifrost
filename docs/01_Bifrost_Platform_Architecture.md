---
id: bifrost-platform
title: Bifrost Payment Platform
type: Solution-Architecture
version: 2.1.0
compatibility: [ "huginn-v2.1", "yggdrasil-v2.1", "bifrost-sdk-v2.1" ]
tech_stack: [ "Kubernetes", "Go 1.21", "Rust (sidecars)", "gRPC/Protobuf", "ISO8583", "FoundationDB", "Memcached", "Keycloak", "YugabyteDB"]
domain: Payments-PaaS
owners: [ "Bifrost Platform Team" ]
status: Draft
---

# 🌈 Bifrost Payment Platform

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

### 3.3 Event Consistency & Projections

- **Definição:** A escrita é sempre um APPEND (Insert) de um evento. O estado (Status) é uma projeção de leitura.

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

---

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
 C4Container
    title Diagrama de Containers - Bifrost Multi-Cloud (Corrigido V3)

    Person(device, "Payment Device", "Smart Client SDK")

    Boundary(aws_region, "Cloud A (AWS) - Home Region", "us-east-1") {

        Boundary(pod, "Pod: Compute Unit", "K8s") {
            Container(huginn, "Huginn App", "Go/Node", "Orquestração de Pagamentos. Stateless.")
            Container(sidecar, "Yggdrasil Sidecar", "Rust Proxy", "Data Plane. Gerencia Cache, SiP, e Conexão SQL.")
        }

        Container(connectors, "Acquirer Connectors", "Gateway", "Mantém túneis TCP persistentes.")

        ContainerDb(shards_hot, "Hot Data Shards", "YugabyteDB", "Tablet Leader Geo-pinned na região.")
    }

    Boundary(control_plane, "Global Control Plane", "Multi-Region") {
        Container(yggdrasil_ctrl, "Yggdrasil Controller", "K8s Operator", "Gerencia topologia global.")
        ContainerDb(fdb, "Topology Store", "FoundationDB", "Mapa de Tenants e Shards.")
    }

    %% Fluxo de Transação
    Rel(device, huginn, "1. Transação (HTTPS)", "JSON/Protobuf")
    
    %% Comunicação Interna no Pod (A Correção Chave)
    Rel(huginn, sidecar, "2. GetProjection / PublishEvent", "gRPC (localhost)")
    Rel(huginn, connectors, "3. Authorize", "gRPC")
    
    %% Acesso a Dados (Feito pelo Sidecar)
    Rel(sidecar, shards_hot, "4. Persistência (mTLS)", "SQL/YSQL")
    
    %% Plano de Controle (Fala com o Sidecar)
    Rel(yggdrasil_ctrl, sidecar, "Push Topologia", "gRPC Stream")
```

```mermaid
flowchart TD
    subgraph "Write Side (Latency Critical)"
        Huginn[🐦 Huginn Orchestrator] -->|1. Gera Evento| Sidecar[🧭 Sidecar]
        Sidecar -->|2. Append Only| Journal[(🐘 YugabyteDB<br/>Table: Journal)]
    end
    
    subgraph "Read Side (Projections)"
        Journal -.->|Async Stream / CDC| Projector[🎥 Projector Service]
        Projector -->|Upsert State| ReadDB[(Redis/Cache L2<br/>State View)]
        Sidecar -->|3. Update Local Cache| L1_Cache[🧠 L1 Cache RAM]
    end
    
    NoteNode["Read-Your-Own-Writes:<br/>Sidecar atualiza cache local<br/>imediatamente após o Append."]
    Sidecar -.- NoteNode
    L1_Cache -.- NoteNode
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

## Fim do Documento
