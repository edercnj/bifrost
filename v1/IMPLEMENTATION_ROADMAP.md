# Roteiro de Implementação e Dependências do Bifrost

Este documento detalha a ordem recomendada de implementação dos serviços do Bifrost, baseada em suas dependências críticas. Inclui visualizações gráfica (Mermaid) e textual.

## 1. Grafo de Dependências (Visual)

A implementação segue um fluxo "Bottom-Up" (da fundação para o topo).

```mermaid
graph TD
    classDef level0 fill:#eee,stroke:#333,stroke-width:2px,stroke-dasharray: 5 5;
    classDef foundation fill:#f9f,stroke:#333,stroke-width:2px;
    classDef data fill:#bbf,stroke:#333,stroke-width:2px;
    classDef control fill:#bfb,stroke:#333,stroke-width:2px;
    classDef execution fill:#fbf,stroke:#333,stroke-width:2px;
    classDef edge fill:#ff9,stroke:#333,stroke-width:2px;

    %% Nós
    Base(0. Foundation: Obs & Infra):::level0
    Svalinn(1. Svalinn: Identity & PKI):::foundation
    Yggdrasil(2. Yggdrasil: Data & Ledger):::data
    Vanir(3. Vanir: Master Data):::control
    Sindri(4. Sindri: Infra Ops):::control
    Brokkr(Brokkr Operator):::control
    Heimdall(5. Heimdall: Discovery):::execution
    Huginn(6. Huginn: Payment Core):::execution
    Muninn(7. Muninn: SDK Client):::edge
    Forseti(8. Forseti: Settlement):::edge

    %% Dependências Diretas (Quem precisa de Quem)
    Base --> Svalinn

    Svalinn --> Yggdrasil
    Svalinn --> Vanir
    Svalinn --> Heimdall
    Svalinn --> Huginn

    Yggdrasil --> Vanir
    Yggdrasil --> Huginn

    Vanir --> Heimdall
    Vanir --> Huginn

    Sindri --> Brokkr
    Brokkr --> Heimdall
    Brokkr --> Huginn

    Heimdall --> Muninn
    Huginn --> Forseti

    %% Agrupamentos Lógicos
    subgraph Level0 [Fase 0: Alicerce]
        Base
    end

    subgraph Foundation [Fase 1: Segurança & Dados]
        Svalinn
        Yggdrasil
    end

    subgraph ControlPlane [Fase 2: Controle & Infra]
        Vanir
        Sindri
        Brokkr
    end

    subgraph Execution [Fase 3: Execução]
        Heimdall
        Huginn
    end

    subgraph Edge [Fase 4: Valor]
        Muninn
        Forseti
    end
```

## 2. Árvore de Dependências (Texto)

Caso o gráfico acima não renderize, siga esta estrutura hierárquica:

- **Nível 0 (Alicerce)**
  - **0. Foundation (Obs & Infra):** Prometheus, Grafana, Vault, Terraform.
    Sem isso nada roda.
- **Nível 1 (Fundação de Segurança)**
  - **1. Svalinn (Identity/PKI):** Depende de _Foundation_ (Vault/K8s).
    Fornece mTLS.
- **Nível 2 (Dados e Estado)**
  - **2. Yggdrasil (Data Platform):** Depende de _Svalinn_. Fornece banco de dados e ledger.
- **Nível 3 (Regras e Infraestrutura)**
  - **3. Vanir (Master Data):** Depende de _Yggdrasil_ e _Svalinn_.
  - **4. Sindri & Brokkr (Ops):** Dependem de _Svalinn_ e da API do Cloud/K8s.
- **Nível 4 (Descoberta e Core)**
  - **5. Heimdall (Discovery):** Depende de _Vanir_ e _Brokkr_.
  - **6. Huginn (Payment Core):** Depende de _Vanir_, _Yggdrasil_ e _Svalinn_.
- **Nível 5 (Borda e Retaguarda)**
  - **7. Muninn (SDK):** Depende de _Heimdall_.
  - **8. Forseti (Settlement):** Depende de _Huginn_ e _Vanir_.

## 3. Resumo Executivo da Ordem

0. **Foundation** (Observabilidade, Logs, Métricas, IaC)
1. **Svalinn** (Segurança Zero Trust)
2. **Yggdrasil** (Dados Distribuídos)
3. **Vanir** (Regras de Negócio)
4. **Sindri/Brokkr** (Orquestração)
5. **Heimdall** (Descoberta)
6. **Huginn** (Processamento)
7. **Muninn** (Cliente)
8. **Forseti** (Liquidação)
