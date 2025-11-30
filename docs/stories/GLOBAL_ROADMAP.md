# Roadmap de Execução Global - Bifrost

Este documento define a ordem de execução das Histórias de Usuário baseada nas dependências arquiteturais entre os componentes.

---

## 1. Diagrama de Dependências (Mermaid)

```mermaid
graph TD
    %% Estilos
    classDef infra fill:#f9f,stroke:#333,stroke-width:2px;
    classDef core fill:#bbf,stroke:#333,stroke-width:2px;
    classDef local fill:#bfb,stroke:#333,stroke-width:2px;
    classDef biz fill:#fbb,stroke:#333,stroke-width:2px;

    %% Nós - Phase 1: Foundation
    subgraph Phase 1: Foundation
        BIF[Bifrost Infra]:::infra
        SIN[Sindri Operator]:::infra
    end

    %% Nós - Phase 2: Core Services
    subgraph Phase 2: Core Services
        SVA[Svalinn Identity]:::core
        HEIM[Heimdall Topology]:::core
        VAN[Vanir Placement]:::core
    end

    %% Nós - Phase 3: Local Infra
    subgraph Phase 3: Local Infra
        BRO[Brokkr Operator]:::local
        YGG[Yggdrasil Sidecar]:::local
    end

    %% Nós - Phase 4: Business & Edge
    subgraph Phase 4: Business & Edge
        HUG[Huginn Payments]:::biz
        MUN[Muninn SDK]:::biz
    end

    %% Dependências
    BIF --> SIN
    BIF --> SVA
    BIF --> HEIM
    BIF --> VAN

    SIN --> BRO
    SVA --> BRO
    SVA --> HUG
    SVA --> MUN

    HEIM --> BRO
    HEIM --> MUN
    HEIM --> VAN

    BRO --> HUG
    BRO --> YGG

    YGG --> HUG

    VAN --> BRO
```

---

## 2. Lista de Execução (Sequencial)

A execução deve seguir a ordem de **Fases**. Dentro de cada fase, os componentes podem ser desenvolvidos em paralelo, respeitando as dependências internas.

### 🏁 Phase 1: Foundation (Infraestrutura Base)

_O "chão de fábrica". Sem isso, nada roda._

1.  **Bifrost Infrastructure (Global)**
    - `US-BIF-01` (VPC), `US-BIF-02` (K8s Stamps), `US-BIF-07` (Vault), `US-BIF-04` (YugabyteDB).
    - _Dependência:_ Cloud Provider (AWS/GCP).
2.  **Sindri (Control Plane)**
    - `US-SIN-01` (Control Loop), `US-SIN-02` (Provisioning), `US-SIN-09` (Crossplane).
    - _Dependência:_ K8s Management Cluster (Bifrost).

### 🛡️ Phase 2: Core Services (Identidade & Topologia)

_Os serviços globais que dão vida e segurança à plataforma._

3.  **Svalinn (Identity & PKI)**
    - `US-SVA-01` (Emissão), `US-SVA-02` (Vault Integration), `US-SVA-09` (HSM).
    - _Dependência:_ Vault (Bifrost), DB (Bifrost).
4.  **Heimdall (Topology & Discovery)**
    - `US-HEIM-01` (Ingestão), `US-HEIM-02` (Map Gen), `US-HEIM-08` (CDN).
    - _Dependência:_ DB (Bifrost), Object Storage (Bifrost).
5.  **Vanir (Merchant & Placement)**
    - `US-VAN-01` (Lifecycle), `US-VAN-04` (Placement Engine), `US-VAN-09` (Bulk Import).
    - _Dependência:_ DB (Bifrost), Heimdall (para API de Topologia).

### 🌿 Phase 3: Local Infrastructure (Células & Sidecars)

_A infraestrutura que roda dentro de cada Stamp._

6.  **Brokkr (Cell Operator)**
    - `US-BRO-01` (UBC Reconciliation), `US-BRO-03` (Heimdall Reg), `US-BRO-09` (RBAC).
    - _Dependência:_ K8s Stamp (Bifrost), Heimdall (para registro), Sindri (para deploy do operador).
7.  **Yggdrasil (Service Mesh Sidecar)**
    - `US-YGG-01` (Proxy), `US-YGG-04` (Circuit Breaker), `US-YGG-09` (Injection).
    - _Dependência:_ Brokkr (para injeção nas células).

### 💳 Phase 4: Business & Edge (Pagamentos & Clientes)

_O valor de negócio real._

8.  **Huginn (Payment Core)**
    - `US-HUG-01` (Context), `US-HUG-04` (Connector), `US-HUG-07` (SiP).
    - _Dependência:_ Brokkr (para rodar na célula), Yggdrasil (para comunicação), Svalinn (para Auth).
9.  **Muninn (Client SDK)**
    - `US-MUN-01` (Discovery), `US-MUN-06` (mTLS), `US-MUN-09` (Android Keystore).
    - _Dependência:_ Heimdall (para baixar mapa), Svalinn (para certificados), Huginn (para transacionar).

---

## 3. Caminho Crítico (Critical Path)

Para ter a **primeira transação (Hello World)** rodando, o caminho mínimo é:

1.  `US-BIF-01` (Rede)
2.  `US-BIF-02` (K8s)
3.  `US-SVA-01` (PKI Básica)
4.  `US-HEIM-02` (Mapa Estático)
5.  `US-BRO-01` (Célula Simples)
6.  `US-HUG-01` (Processamento Básico)
7.  `US-MUN-01` (SDK Básico)
