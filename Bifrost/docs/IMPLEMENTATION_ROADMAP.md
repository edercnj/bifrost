# Roteiro de Implementação e Dependências do Bifrost

Este documento detalha a ordem recomendada de implementação dos serviços do Bifrost, baseada em suas dependências críticas. Inclui visualizações gráfica (Mermaid) e textual.

## 1. Grafo de Dependências (Visual)

A implementação segue um fluxo "Bottom-Up" (da fundação para o topo).

```mermaid
graph TD
    classDef foundation fill:#f9f,stroke:#333,stroke-width:2px;
    classDef data fill:#bbf,stroke:#333,stroke-width:2px;
    classDef control fill:#bfb,stroke:#333,stroke-width:2px;
    classDef execution fill:#fbf,stroke:#333,stroke-width:2px;
    classDef edge fill:#ff9,stroke:#333,stroke-width:2px;

    %% Nós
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
    subgraph Foundation [Fase 1: Fundação]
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

- **Nível 1 (Fundação Absoluta)**
  - **1. Svalinn (Identity/PKI):** Não depende de ninguém. Fornece mTLS e assinaturas para todos.
- **Nível 2 (Dados e Estado)**
  - **2. Yggdrasil (Data Platform):** Depende de _Svalinn_. Fornece banco de dados e ledger.
- **Nível 3 (Regras e Infraestrutura)**
  - **3. Vanir (Master Data):** Depende de _Yggdrasil_ (para guardar dados) e _Svalinn_ (para identidade).
  - **4. Sindri & Brokkr (Ops):** Dependem de _Svalinn_ e da API do Cloud/K8s.
- **Nível 4 (Descoberta e Core)**
  - **5. Heimdall (Discovery):** Depende de _Vanir_ (para saber a topologia) e _Brokkr_ (para saber o estado da infra).
  - **6. Huginn (Payment Core):** Depende de _Vanir_ (regras), _Yggdrasil_ (dados/ledger) e _Svalinn_ (identidade).
- **Nível 5 (Borda e Retaguarda)**
  - **7. Muninn (SDK):** Depende de _Heimdall_ (para descobrir endpoints).
  - **8. Forseti (Settlement):** Depende de _Huginn_ (para receber transações) e _Vanir_ (para taxas).

## 3. Resumo Executivo da Ordem

1.  **Svalinn** (Segurança primeiro)
2.  **Yggdrasil** (Dados depois)
3.  **Vanir** (Regras de Negócio)
4.  **Sindri/Brokkr** (Infraestrutura de Execução)
5.  **Heimdall** (Mapa da Rede)
6.  **Huginn** (Processamento de Pagamentos)
7.  **Muninn** (Entrada de Cliente)
8.  **Forseti** (Liquidação Financeira)
