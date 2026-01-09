---
id: huginn-orchestrator
title: Huginn
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["yggdrasil-v3.0", "muninn-v3.0", "vanir-v3.0", "svalinn-v3.0"]
tech_stack: ["Go 1.22", "gRPC", "ISO8583", "Kubernetes"]
domain: Payments-Core
owners: ["Bifrost Platform Team"]
status: Final
---

# 🐦 Huginn

**Tipo:** Componente Core (Orquestrador)
**Versão:** 3.0.0 (Bifrost Chain Architecture)
**Dependência:** Yggdrasil Sidecar (Localhost)
**Status:** Final

## Sumário

- [0. Glossário Ubíquo](#0-glossário-ubíquo-domain-dictionary)
- [1. Sumário Executivo](#1-sumário-executivo)
- [2. Stack Tecnológico](#2-stack-tecnológico)
- [3. Princípios e Arquitetura (Visão Estática)](#3-princípios-e-arquitetura-visão-estática)
- [4. Fluxos e Ciclos de Vida (Visão Dinâmica)](#4-fluxos-e-ciclos-de-vida-visão-dinâmica)
- [5. Resiliência e Continuidade](#5-resiliência-e-continuidade)
- [6. Governança e Operação](#6-governança-e-operação)
- [7. Observabilidade](#7-observabilidade-e-telemetria)
- [8. Interfaces, Contratos e Protobuf](#8-especificações-de-interfaces-contratos)
- [9. Dependências](#9-dependências-explícitas)
- [10. ADRs](#10-registros-de-decisão-arquitetural-adrs)

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                                                                        |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Huginn**            | O "Pensamento". Orquestrador de pagamentos stateless responsável pela lógica de domínio e regras de negócio.                                                     |
| **Yggdrasil Sidecar** | Proxy de dados local (Yggdrasil) que resolve cache, persistência e comunicação com o banco de dados.                                                             |
| **Cell**              | **Unidade de Falha**. Se uma Cell cair, apenas os merchants daquela cell são afetados.                                                                           |
| **Blind Reversal**    | Técnica de estornar uma transação baseada na prova criptográfica do cliente, sem consultar o banco de dados (que pode estar offline).                            |
| **Ghost Transaction** | Transação que deu timeout lógico (cliente foi embora), mas foi aprovada tardiamente pela adquirente. Exige estorno automático.                                   |
| **Context Deadline**  | Tempo limite de negócio (ex: 15s) para o Huginn desistir da transação, independente do socket TCP.                                                               |
| **Bulkhead**          | Padrão de isolamento onde falhas em um componente (ex: Conector Cielo) não derrubam o vizinho (Conector Rede).                                                   |
| **SiP**               | _Stand-in Processing_. Modo de contingência onde transações são aceitas e bufferizadas localmente quando o banco global está indisponível.                       |
| **Cell-01 / Cell-02** | **Cell**. Instâncias isoladas da infraestrutura (ex: Blue/Green ou Active/Active) para failover.                                                                 |
| **Svalinn**           | Componente de segurança responsável pela emissão de certificados mTLS, tokens de identidade e **Identidades de Validador** (para selagem de blocos).             |
| **Keycloak**          | Identity Provider (IdP) federado usado para autenticação de operadores e serviços externos.                                                                      |
| **CRL**               | **Certificate Revocation List**. Lista de certificados revogados usada pelo Sidecar para bloquear acessos de componentes comprometidos.                          |
| **Write-Behind**      | Estratégia de escrita onde o dado é gravado na memória/disco local e sincronizado assincronamente com o banco de dados.                                          |
| **Journal**           | Tabela de eventos imutáveis (Append-Only) no YugabyteDB que armazena o histórico de todas as transações.                                                         |
| **L1 Cache**          | Cache em memória RAM (Ristretto dentro do processo do Yggdrasil Sidecar) para dados de altíssima frequência e baixa volatilidade (ex: Configuração de Merchant). |

---

## 1. Sumário Executivo

O **Huginn** evoluiu de um simples "Orquestrador de Pagamentos" para um **Executor de Contratos Inteligentes (Smart Contract Executor)**. Na mitologia nórdica, Huginn é o "Pensamento", e nesta nova arquitetura, o pensamento é desconectado do corpo físico.

Em vez de conter regras hardcoded (como if/else de roteamento), o Huginn agora baixa e executa **Scripts de Regras (Contracts)** assinados pela engenharia e armazenados no Yggdrasil. Isso garante que a lógica de negócio seja versionada, imutável e verificável na blockchain do Bifrost.

Principais Mudanças:

1.  **Code-as-Data**: A lógica de roteamento e decisão é um dado armazenado no ledger.
2.  **Signed Execution**: O Huginn recusa-se a executar qualquer regra que não tenha uma assinatura criptográfica válida de um Engenheiro Autorizado (via Svalinn).
3.  **Determinismo**: Dada a mesma entrada e o mesmo contrato, o resultado é matematicamente garantido e reproduzível.

---

## 2. Stack Tecnológico

O Huginn é construído sobre tecnologias que priorizam performance, concorrência e contratos rígidos.

| Domínio             | Componente            | Tecnologia / Padrão            | Justificativa Arquitetural                                                             |
| :------------------ | :-------------------- | :----------------------------- | :------------------------------------------------------------------------------------- |
| **Runtime**         | **Core Logic**        | **Go (Golang) 1.22**           | Alta concorrência (Goroutines) e baixo footprint de memória para milhares de réplicas. |
| **Comunicação**     | **Protocolo Interno** | **gRPC (v1.58+) / Protobuf**   | Comunicação binária eficiente e tipada com o Sidecar e Conectores.                     |
|                     | **Protocolo Externo** | **ISO 8583 (1987) / TCP**      | Sockets persistentes e multiplexados para comunicação bancária legado.                 |
| **Persistência**    | **Database**          | **YugabyteDB 2.20.x (LTS)**    | Banco SQL distribuído compatível com Postgres, usado para o Journal de eventos.        |
| **Observabilidade** | **Telemetry**         | **OpenTelemetry SDK (v1.21+)** | Instrumentação padrão para Tracing, Metrics e Logs.                                    |
| **Segurança**       | **Auth**              | **mTLS / JWT Stateless**       | Zero-Trust entre Pods; Validação de Token local via JWKS (sem call-home).              |
| **Resiliência**     | **Isolamento**        | **Bulkheads**                  | Conectores rodam em processos separados para evitar contaminação de falhas.            |

### 2.1 Componentes Deployáveis

A arquitetura lógica é materializada nos seguintes artefatos Kubernetes:

| Nome Técnico             | Tipo                      | Stack             | Responsabilidade                                                                                                                | Origem / ADR    |
| :----------------------- | :------------------------ | :---------------- | :------------------------------------------------------------------------------------------------------------------------------ | :-------------- |
| `huginn-gateway`         | **Service** (Deployment)  | Go 1.22 / gRPC    | **Ingress Gateway**. Terminação mTLS com terminais, validação de segurança e conversão de protocolo (ISO/JSON -> gRPC interno). | `ADR-HUGINN-11` |
| `huginn-core`            | **Service** (StatefulSet) | Go 1.22 / gRPC    | **Core Orchestrator**. Orquestrador de regras de negócio. Valida transações, calcula taxas e decide roteamento. Stateless.      | `ADR-HUGINN-01` |
| `huginn-connector-cielo` | **Service** (Deployment)  | Go 1.22 / ISO8583 | Gateway específico para Cielo. Mantém túnel TCP persistente e isolamento de falha.                                              | `ADR-HUGINN-09` |
| `huginn-connector-rede`  | **Service** (Deployment)  | Go 1.22 / ISO8583 | Gateway específico para Rede.                                                                                                   | `ADR-HUGINN-09` |
| `huginn-connector-stone` | **Service** (Deployment)  | Go 1.22 / ISO8583 | Gateway específico para Stone.                                                                                                  | `ADR-HUGINN-09` |
| `yggdrasil-sidecar`      | **Sidecar** (Container)   | Go 1.22           | Proxy de dados injetado no Pod do `huginn-core`. Gerencia cache, acesso ao banco e buffer offline (`sip-buffer-pvc`).           | `ADR-HUGINN-02` |

### 2.2 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro do ecossistema Huginn:

#### 1. Huginn Gateway (Ingress & Protection)

- **Papel:** Porteiro e Tradutor.
- **Responsabilidade:** Recebe o tráfego bruto ("Borda") dos terminais via mTLS. Realiza a terminação TLS, validação de segurança inicial e saneamento de protocolo (convertendo JSON/ISO para o gRPC interno limpo).
- **Trust Anchor (Svalinn):** Utiliza a **Bifrost Root CA** injetada via ConfigMap/Secret para validar os certificados clientes (Muninn).
- **Revogação:** Consulta a CRL atualizada disponibilizada pelo **Yggdrasil Sidecar** (que a consome do Heimdall/MinIO).
- **Por que existe:** Protege o Core de tráfego sujo, ataques DDOS e complexidade de rede externa.

#### 2. Huginn Core (The Brain)

- **Papel:** Orquestrador Stateless.
- **Responsabilidade:** É a unidade de computação pura. Executa regras de negócio, cálculos de taxas e roteamento inteligente (decide para qual adquirente enviar). Gerencia o ciclo de vida da transação (Timeouts, Reversals).
- **Por que existe:** Centraliza a lógica de decisão de forma agnóstica a bancos de dados ou protocolos de adquirentes, permitindo evolução rápida do negócio.

#### 3. Yggdrasil Sidecar (The Memory)

- **Papel:** Plano de Dados Local (Persistence Layer).
- **Responsabilidade:** Fornece "memória" ao Huginn. Gerencia Cache L1 (RAM), comunicação com o YugabyteDB, e o mecanismo de sobrevivência offline (SiP).
- **Por que existe:** Garante Zero-Latency (trazendo o dado para o localhost) e permite que o Huginn seja totalmente stateless.

#### 4. Huginn Connectors (The Arms)

- **Papel:** Adaptadores e Isolamento (Egress).
- **Responsabilidade:** Traduzem o gRPC interno para os protocolos legados das adquirentes (ISO8583/TCP). Mantêm os sockets persistentes e gerenciam a instabilidade externa.
- **Por que existe:** Atuam como **Bulkheads**. Se a Cielo cair, apenas o `huginn-connector-cielo` é afetado, preservando o Core e os outros conectores.

### 2.3 Bibliotecas e SDKs Internos

| Nome da Lib             | Linguagem | Propósito                                                                                             | Origem            |
| :---------------------- | :-------- | :---------------------------------------------------------------------------------------------------- | :---------------- |
| `bifrost-iso8583-lib`   | Go        | Parser/Packer de mensagens ISO 8583 otimizado e compatível com dialetos de adquirentes locais.        | `ADR-HUGINN-02`   |
| `huginn-grpc-contracts` | Protobuf  | Definições de serviço `Authorize`, `Capture`, `Cancel` usadas pelo Muninn (via Gateway) e Conectores. | `Huginn.md` (8.1) |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A construção do Huginn é guiada por decisões fundamentais (ADRs) que garantem sua robustez e velocidade:

1. **Statelessness Puro ([ADR-HUGINN-01]):** O Huginn não guarda estado. Qualquer dado necessário para processar uma transação deve ser injetado ou buscado no Sidecar. Isso permite escala horizontal infinita.
2. **Simbiose com Sidecar ([ADR-HUGINN-02]):** O Huginn delega _todas_ as operações de I/O de dados (DB, Cache, Eventos) para o Yggdrasil Sidecar via gRPC Localhost.
3. **Isolamento de Conectores ([ADR-HUGINN-09]):** Integrações com terceiros (Adquirentes) são instáveis. Elas rodam em Pods separados (Bulkheads) para que um travamento na Cielo não afete a Rede.

### Mapa de Decisões (ADR Mind-Map)

```mermaid
flowchart LR
    subgraph ADRs ["Decisões Arquiteturais"]
        ADR01["ADR-HUGINN-01: <br/>Statelessness"]
        ADR02["ADR-HUGINN-02: <br/>Sidecar Pattern"]
        ADR06["ADR-HUGINN-06: <br/>Ghost Transactions"]
        ADR08["ADR-HUGINN-08: <br/>SiP (Offline)"]
        ADR09["ADR-HUGINN-09: <br/>Bulkheads"]
    end

    subgraph Components ["Componentes Afetados"]
        Huginn["🐦 Huginn Core"]
        Ygg["🧭 Yggdrasil"]
        Conn["🔌 Connectors"]
        Buffer["💾 Disk Buffer"]
        Cell["📦 Cell"]
        Brokkr["🛠️ Brokkr Operator"]
        YB_Cluster["🐘 YugabyteDB Stamp"]
    end

    ADR01 -- "Impõe" --> Huginn
    ADR02 -- "Define" --> Ygg
    ADR06 -- "Monitora" --> Conn
    ADR08 -- "Ativa" --> Buffer
    Brokkr -- "Cria" --> Cell
    Cell -- "Contém" --> Huginn
    Cell -- "Conecta" --> YB_Cluster
    ADR09 -- "Isola" --> Conn
```

### 3.2 Padrões de Design Aplicados

1.  **Smart Contracts Pattern:** Regras de negócio são scripts (Wasm ou Lua) distribuídos pelo Yggdrasil. Se você quer mudar uma regra de fraude, você faz deploy de um novo Contrato, não de um binário Go.
2.  **Verifiable Execution:** Cada passo da execução gera um rastro verificado. O binário do Huginn é apenas um "Runner" genérico de passos definidos contratualmente.
3.  **Aggregated Context Fetch ([ADR-HUGINN-03]):** O Huginn busca o Contrato + Contexto em uma única chamada.
4.  **Idempotência Estrita ([ADR-HUGINN-10]):** Exigimos uma chave de idempotência única.

### 3.3 Smart Contract Specification

> [!IMPORTANT] > **Decisão Arquitetural:** O formato oficial de Smart Contracts é **Lua 5.4** para regras simples (roteamento, validação) e **WebAssembly (Wasm)** para lógica complexa (cálculos de taxa, anti-fraude).

#### 3.3.1 Formato de Contrato

| Tipo     | Formato     | Casos de Uso                            | Limite de Execução |
| :------- | :---------- | :-------------------------------------- | :----------------- |
| **Lua**  | Script Text | Roteamento, validações simples, mapping | 10ms CPU, 1MB RAM  |
| **Wasm** | Binary      | Cálculos complexos, anti-fraude, ML     | 50ms CPU, 10MB RAM |

#### 3.3.2 Estrutura do Contrato

```protobuf
message SmartContract {
  string contract_id = 1;          // Ex: "route-v1.5.0"
  string version = 2;              // SemVer: "1.5.0"
  ContractType type = 3;           // LUA, WASM
  bytes code = 4;                  // Script Lua ou bytecode Wasm
  bytes signature = 5;             // Ed25519 assinatura do código
  string signer_id = 6;            // SPIFFE ID do engenheiro que assinou
  int64 created_at = 7;            // Unix timestamp
  Limits limits = 8;               // Limites de execução
  repeated string required_inputs = 9; // Inputs obrigatórios
}

message Limits {
  int32 max_cpu_ms = 1;            // Tempo máximo de CPU
  int32 max_memory_mb = 2;         // Memória máxima
  int32 max_io_calls = 3;          // Máximo de chamadas externas
}

enum ContractType {
  UNKNOWN = 0;
  LUA = 1;
  WASM = 2;
}
```

#### 3.3.3 Pipeline de Deployment

```mermaid
sequenceDiagram
    autonumber
    participant Eng as "👨‍💻 Engineer"
    participant CI as "🔧 CI/CD"
    participant Svalinn as "🛡️ Svalinn"
    participant Ledger as "⛓️ Yggdrasil Ledger"
    participant Huginn as "🐦 Huginn"

    Note over Eng, CI: 1. Desenvolvimento
    Eng->>CI: Push Contract (Lua/Wasm)
    CI->>CI: Lint + Unit Tests

    Note over CI, Svalinn: 2. Assinatura
    CI->>Svalinn: RequestSignature(code_hash)
    Svalinn->>Svalinn: Validate Engineer Identity
    Svalinn->>Svalinn: Sign(code_hash, engineer_key)
    Svalinn-->>CI: Signature

    Note over CI, Ledger: 3. Publicação
    CI->>Ledger: PublishContract(code + signature)
    Ledger->>Ledger: Verify Signature
    Ledger->>Ledger: Store in Block

    Note over Huginn, Ledger: 4. Ativação
    Huginn->>Ledger: FetchContract(contract_id)
    Huginn->>Huginn: Verify Signature
    Huginn->>Huginn: Load into Sandbox
    Huginn-->>Huginn: Ready to Execute
```

#### 3.3.4 Versionamento e Rollback

| Versão | Status     | Descrição                            |
| :----- | :--------- | :----------------------------------- |
| v1.5.0 | **ACTIVE** | Versão atual em produção             |
| v1.4.2 | PREVIOUS   | Fallback automático se v1.5.0 falhar |
| v1.4.1 | ARCHIVED   | Mantido para auditoria               |

**Rollback Automático:**

- Se um contrato causar > 5% de erros em 5 minutos, o Huginn reverte automaticamente para a versão PREVIOUS.

#### 3.3.5 Sandbox de Execução

O Huginn executa contratos em um ambiente sandboxed para segurança:

1. **Isolamento de Memória:** Cada execução tem memória isolada
2. **Timeout Enforcement:** CPU time é limitado (kill se exceder)
3. **No Network Access:** Contratos não fazem I/O de rede
4. **Read-Only Context:** Dados de contexto são imutáveis

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1. Diagrama de Componentes (Pod Internals)

> [!NOTE]
> O **Yggdrasil Sidecar** abstrai a complexidade do armazenamento. Para dados transacionais quentes (Pagamentos), ele utiliza **YugabyteDB (SQL)** para garantir baixa latência. O consenso DLT (Rust) é reservado para metadados de topologia e não impacta o caminho crítico da transação.

Detalhe interno do Pod do Huginn demonstrando o padrão Sidecar e o isolamento dos Conectores.

```mermaid
C4Component
    title Huginn Pod Internals (Sidecar Pattern)
    Container(gateway, "Huginn Gateway", "Service", "Recebe mTLS do Terminal")

    Container_Boundary(pod, "Kubernetes Pod: Huginn-Payment-Orchestrator") {

        Component(app_logic, "Business Logic", "Go", "Regras de validação, cálculo de taxas e decisão.")

        Boundary(sidecar_boundary, "Yggdrasil Sidecar (Data Plane)", "Go") {
            Component(api_adapter, "Local gRPC API", "Server", "Interface localhost.")
            Component(l1_cache, "L1 Cache", "RAM", "Cache de topologia e dados quentes.")
            Component(sip_manager, "SiP Manager", "Logic", "Detecta falha e ativa buffer offline.")
        }

        ComponentDb(local_buffer, "sip-buffer-pvc", "Persistent Volume", "Fila criptografada para modo offline (SiP).")
    }

    Container(connector_cielo, "huginn-connector-cielo", "Service Separado", "Mantém túnel TCP com Cielo.")
    Container(connector_rede, "huginn-connector-rede", "Service Separado", "Mantém túnel TCP com Rede.")

    Rel(gateway, app_logic, "1. Authorize", "gRPC / mTLS")
    Rel(app_logic, api_adapter, "2. Get Context / 4. Save", "gRPC (localhost)")
    Rel(api_adapter, l1_cache, "Leitura < 1ms")
    Rel(api_adapter, sip_manager, "Fallback em Falha")
    Rel(sip_manager, local_buffer, "Persistência Segura")
    Rel(app_logic, connector_cielo, "3. Route (if Cielo)", "gRPC")
    Rel(app_logic, connector_rede, "3. Route (if Rede)", "gRPC")
```

### 4.2 Fluxo Transacional Completo (End-to-End)

A transação percorre o caminho do Terminal até a Adquirente, passando pelo Gateway de Borda e pelo Orquestrador.

```mermaid
flowchart LR
    SDK[📱 Terminal/SDK] -->|mTLS/HTTP2| Gateway

    subgraph "Ingress Layer (Transport)"
        Gateway[🚪 Huginn Gateway]
    end

    Gateway -->|gRPC| Huginn

    subgraph "Core Layer (Business Logic & State)"
        Huginn[🐦 Huginn Core] -.->|gRPC Local| Sidecar[🧭 Yggdrasil Sidecar]
    end

    Huginn -->|gRPC| ConnCielo
    Huginn -->|gRPC| ConnRede
    Huginn -->|gRPC| ConnStone

    subgraph "Egress Layer (Integration & Bulkheads)"
        ConnCielo[🔌 Huginn Connector Cielo]
        ConnRede[🔌 Huginn Connector Rede]
        ConnStone[🔌 Huginn Connector Stone]
    end

    ConnCielo -->|ISO8583/TCP| AcqCielo[🏛️ Cielo]
    ConnRede -->|ISO8583/TCP| AcqRede[🏛️ Rede]
    ConnStone -->|ISO8583/TCP| AcqStone[🏛️ Stone]
```

> [!IMPORTANT] > **Integração com Dados de Onboarding:**
> Para realizar o roteamento (decidir entre Cielo, Rede ou Stone), o Huginn utiliza dados de **Afiliação** que são originados no **Vanir** (Control Plane) e replicados para o **Yggdrasil Sidecar**.
> O `GetPaymentContext` retorna:
>
> 1. **Afiliações do Merchant:** Lista de adquirentes habilitadas e seus códigos lógicos (Establishment Number).
> 2. **Terminal Lógico:** O ID do terminal específico para aquela adquirente.
> 3. **Regras de Roteamento:** Prioridades e bloqueios de BIN.

### 4.3 Autorização com Contratos Assinados

Neste fluxo, o Huginn valida a autenticidade do código que ele vai rodar antes de executá-lo.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "📱 SDK"
    participant Sidecar as "🧭 Sidecar"
    participant Huginn as "🐦 Huginn (VM)"
    participant Contract as "📜 Contract (Wasm)"
    participant ConnCielo as "🔌 Conn (Cielo)"
    participant AcqCielo as "🏛️ Cielo (Bank)"

    SDK->>Sidecar: POST /authorize (Signed Payload)

    Note over Sidecar, Huginn: Recuperação de Contexto e Regras
    Sidecar->>Huginn: ExecuteTransaction(Payload, ContractID=v1.5)

    Huginn->>Sidecar: LoadContract(v1.5)
    Sidecar-->>Huginn: ContractBin + Signature (Svalinn)

    Note over Huginn: Validação de Segurança
    Huginn->>Huginn: VerifySignature(Contract, PubKey)
    alt Invalid Signature
        Huginn--xSidecar: Panic! Code Tampered
    end

    Note over Huginn: Execução
    Huginn->>Contract: Exec(Payload)
    Contract->>Contract: Apply Rules (Routing=Cielo)
    Contract-->>Huginn: Intent: Call(Cielo)

    Huginn->>ConnCielo: Send(ISO8583)
    ConnCielo->>AcqCielo: TCP Send/Recv
    AcqCielo-->>ConnCielo: 00 Approved
    ConnCielo-->>Huginn: Response(Approved)

    Huginn->>Sidecar: Commit(Transaction + Receipt)
    Sidecar-->>SDK: 200 OK (Approved)
```

### 4.4 Gestão de Latência e "Ghost Transactions" ([ADR-HUGINN-06])

O mercado financeiro tem timeouts físicos longos (30s), mas a UX exige respostas rápidas (15s). Adotamos o padrão **"Reactive Sync with Late Reversal"**.

- **Cenário:** O Huginn desiste aos 15s (Timeout de Negócio) e libera o cliente com erro. A Adquirente responde "Aprovado" aos 25s (Ghost Transaction).
- **Solução:** O Conector detecta que o pai (Huginn) já cancelou o contexto, assume a orfandade e dispara um Estorno Automático (Void) imediato.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK / Client
    participant Huginn as 🐦 Huginn (Orch)
    participant Connector as 🔌 Connector (Iso)
    participant Acquirer as 🏛️ Adquirente

    SDK->>Huginn: 1. Authorize Request
    Huginn->>Connector: 2. gRPC Call (Deadline: 15s)
    Connector->>Acquirer: 3. ISO8583 Msg

    Note right of Huginn: 🕒 Clock at 15s (Expired)
    Huginn-xConnector: 4. CANCEL (Context Deadline Exceeded)
    Huginn-->>SDK: 5. HTTP 504 Gateway Timeout
    Note left of SDK: Cliente vai embora.

    Note right of Acquirer: ... Processamento Lento (25s) ...
    Acquirer-->>Connector: 6. APPROVED (Late)

    rect rgb(255, 230, 230)
        Note right of Connector: ⚠️ GHOST DETECTED ⚠️
        Connector->>Acquirer: 7. AUTO-REVERSAL (0400/Void)
        Acquirer-->>Connector: 8. REVERSAL OK
        Connector->>Huginn: 9. Publish(GHOST_REVERSED_EVENT)
    end
```

### 4.5 Failover e Transações Órfãs (Blind Reversal) ([ADR-HUGINN-07])

**Problema:** Se a Cell-01 morre totalmente (crash) durante uma transação, o SDK migra para a Cell-02 pedindo cancelamento. A Cell-02 não tem acesso aos dados da Cell-01 (Offline).

**Solução (Blind Reversal):**

1. **Trust:** A Cell-02 valida a assinatura criptográfica do Token do SDK (prova de que a transação existiu).
2. **Act:** Se válido, o Conector envia o estorno para a Adquirente "às cegas", sem consultar o banco.
3. **Converge:** O evento de estorno é gravado. Quando a Cell-01 voltar, o extrato final será corrigido pela consistência eventual (Venda + Estorno = Cancelado).

### Sequência de Blind Reversal

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "📱 SDK"
    participant Cell1 as "🔥 Cell-01 (Primary)"
    participant Cell2 as "🚑 Cell-02 (Failover)"
    participant Conn as "🔌 Connector"
    participant Acq as "🏛️ Adquirente"

    Note over SDK, Cell1: 1. Tentativa Inicial
    SDK->>Cell1: POST /authorize
    Cell1--xSDK: 500 Internal Server Error (Crash)

    Note over SDK, Cell2: 2. Failover Automático
    SDK->>Cell2: POST /reverse (Blind Token) + Header(x-failover-origin: Cell-01)

    Note over Cell2: 3. Validação de Confiança (ADR-HUGINN-07)
    Cell2->>Cell2: VerifySignature(Token)

    alt Assinatura Válida
        Cell2->>Conn: Send Reversal (Blind)
        Conn->>Acq: 0400 Reversal Msg
        Acq-->>Conn: 0410 Reversal Accepted
        Conn-->>Cell2: Reversal OK
        Cell2-->>SDK: 200 OK (Estornado)

        Note right of Cell2: 4. Convergência Eventual<br/>Evento gravado para reconciliação futura.
    else Assinatura Inválida
        Cell2--xSDK: 403 Forbidden
    end
```

---

## 5. Resiliência e Continuidade

### 5.1 Modo Offline (Stand-in Processing - SiP) ([ADR-HUGINN-08])

O mecanismo de sobrevivência é gerenciado pelo Sidecar, mas afeta o comportamento do Huginn.

1. Cada **Cell** possui um ou mais pods do Huginn.
   Se o banco global cair, o Sidecar passa a gravar no disco local (PVC).

#### Máquina de Estados SiP

```mermaid
stateDiagram-v2
    [*] --> HEALTHY

    HEALTHY --> DEGRADED : Error > Threshold (3)
    DEGRADED --> DEGRADED : Grava no PVC (Offline)

    DEGRADED --> DRAINING : Probe Success (DB Up)
    DRAINING --> DRAINING : Processa Batch (Rate Limit)

    DRAINING --> HEALTHY : Queue Empty
    DRAINING --> DEGRADED : DB Error (Flapping)
```

| Estado Atual | Gatilho             | Ação                                                  |
| ------------ | ------------------- | ----------------------------------------------------- |
| **HEALTHY**  | `db_error > 3`      | Abre Circuit Breaker. Entra em DEGRADED.              |
| **DEGRADED** | Requisição de Venda | Grava no PVC (Criptografado). Retorna `202 Accepted`. |
| **DEGRADED** | `probe_success`     | Fecha Circuit Breaker. Entra em DRAINING.             |
| **DRAINING** | Background Worker   | Lê do PVC -> Insere no Banco (Rate Limited).          |

### 5.2 Tratamento de Backpressure ([ADR-YGGDRASIL-09])

O Huginn deve estar preparado para receber sinais de rejeição do Sidecar (`503 Service Unavailable` ou `ResourceExhausted`):

- **Comportamento:** Fail Fast. O Huginn não deve fazer retries infinitos em erros de recurso local.
- **Resposta ao Cliente:** Retorna `429 Too Many Requests` ou `503 Service Unavailable`.
- **Fallback:** Em caso de exaustão de memória local, não há fallback seguro; a prioridade é salvar o Pod.

### 5.3 Limites e Quotas do Sistema

Para garantir a estabilidade e previsibilidade, o Huginn opera sob limites estritos:

| Variável               | Valor Recomendado | Descrição                                                        |
| :--------------------- | :---------------- | :--------------------------------------------------------------- |
| `CONTEXT_DEADLINE`     | **15 segundos**   | Tempo máximo absoluto para uma transação antes do timeout.       |
| `DRAIN_RATE_LIMIT_RPS` | **10 req/s**      | Protege o banco contra sobrecarga súbita na volta do SiP.        |
| `DRAIN_BATCH_SIZE`     | **50 registros**  | Controla o consumo de RAM do Sidecar durante a drenagem.         |
| `MAX_CPU_THRESHOLD`    | **70%**           | Pausa a drenagem se o tráfego vivo (clientes reais) subir muito. |

---

## 6. Governança e Operação

O Huginn segue práticas rigorosas de governança para garantir conformidade e auditabilidade.

### 6.1 Auditoria e Compliance

Todas as operações financeiras são imutáveis e registradas no Journal. O acesso aos dados sensíveis (PCI-DSS) é restrito e auditado.

---

## 7. Observabilidade e Telemetria

O Huginn é um sistema de alta frequência, exigindo monitoramento granular para garantir a saúde financeira e técnica.

### 7.1 Métricas de Negócio (Golden Signals)

| Métrica                    | Tipo    | Descrição                                      | Labels               |
| :------------------------- | :------ | :--------------------------------------------- | :------------------- |
| `payment_approval_rate`    | Gauge   | Taxa de aprovação (%) em janela móvel de 5min. | `acquirer`, `brand`  |
| `payment_volume_total`     | Counter | Volume financeiro processado (em centavos).    | `currency`, `status` |
| `ghost_transactions_total` | Counter | Ocorrências de transações órfãs detectadas.    | `reason`             |

### 7.2 Métricas Técnicas

| Métrica                   | Tipo      | Descrição                                     | Labels         |
| :------------------------ | :-------- | :-------------------------------------------- | :------------- |
| `grpc_latency_seconds`    | Histogram | Latência interna do processamento (p95, p99). | `method`       |
| `sip_trigger_count`       | Counter   | Quantas vezes o modo offline foi ativado.     | `cause`        |
| `connector_circuit_state` | Gauge     | Estado do Circuit Breaker (0=Closed, 1=Open). | `connector_id` |

### 7.3 Tracing Distribuído

O Huginn utiliza **OpenTelemetry** para propagar o `TraceContext` desde o SDK (Mobile) até a resposta da Adquirente.

- **Span Principal:** `Huginn.Authorize`
- **Tags:** `merchant_id`, `transaction_amount`, `retry_count`

---

## 8. Especificações de Interfaces (Contratos)

A comunicação entre Huginn e seus satélites é estritamente tipada via Protobuf.

### 8.1 Authorize Service (Internal gRPC)

```protobuf
syntax = "proto3";

package bifrost.huginn.v1;

// Enumeração de Métodos de Pagamento suportados
enum PaymentMethod {
  PAYMENT_METHOD_UNSPECIFIED = 0;
  CREDIT_CARD = 1;
  DEBIT_CARD = 2;
  PIX = 3;
  VOUCHER = 4;
}

service PaymentService {
  // Processa uma autorização síncrona.
  // Chamado EXCLUSIVAMENTE pelo 'huginn-gateway'.
  rpc Authorize (AuthorizeRequest) returns (AuthorizeResponse);
}

message AuthorizeRequest {
  string merchant_id = 1; // UUID
  int64 amount_cents = 2;
  string currency = 3; // ISO 4217
  PaymentMethod method = 4;
  int32 installments = 5; // 1-12
  string capture_mode = 6; // 'CONTACTLESS', 'CHIP', etc.
  string card_token = 7; // Token seguro (Vault)

  // Metadados de segurança injetados pelo Sidecar
  map<string, string> security_context = 10;
}

message AuthorizeResponse {
  enum Status {
    APPROVED = 0;
    DECLINED = 1;
    ERROR = 2;
  }
  Status status = 1;
  string authorization_code = 2; // Código da Adquirente
  string response_message = 3;
}

// Serviço do Sidecar (Yggdrasil) consumido pelo Huginn
service SidecarService {
  // Busca contexto agregado (Merchant + Device + Taxas) em uma única chamada
  rpc GetPaymentContext (GetPaymentContextRequest) returns (PaymentContextResponse);
}

message GetPaymentContextRequest {
  string merchant_id = 1;
}

message PaymentContextResponse {
  bool is_active = 1;
  string acquirer_id = 2;
  map<string, string> feature_flags = 3;

  // Dados de Verificação (Bifrost Chain)
  bytes merkle_proof = 10;          // Prova de inclusão no Global Ledger
  uint64 block_height = 11;         // Bloco de origem da configuração
  bytes contract_signature = 12;    // Assinatura do Contrato de Regras (Svalinn)
}
```

### 8.2 Event Schemas (Domain Events)

#### AuthorizedEvent

Evento emitido quando uma transação é aprovada com sucesso.

```json
{
  "event_type": "AUTHORIZED",
  "event_id": "evt_123456789",
  "timestamp": "2023-10-27T10:00:00Z",
  "payload": {
    "transaction_id": "tx_987654321",
    "merchant_id": "mer_abc123",
    "amount_cents": 1000,
    "currency": "BRL",
    "status": "APPROVED",
    "authorization_code": "123456",
    "installments": 1,
    "payment_type": "CREDIT",
    "nsu_acquirer": "123456789",
    "response_code": "00"
  }
}
```

#### GhostReversedEvent

Evento emitido quando uma transação fantasma é estornada automaticamente.

```json
{
  "event_type": "GHOST_REVERSED",
  "event_id": "evt_999888777",
  "timestamp": "2023-10-27T10:00:25Z",
  "payload": {
    "original_transaction_id": "tx_987654321",
    "reason": "LATE_RESPONSE_REVERSAL",
    "acquirer_response_time_ms": 25000
  }
}
```

---

## 9. Dependências Explícitas

### 9.1 Compatibilidade de Versão (Baseline 2.2)

Huginn 2.2.0 opera sobre o baseline de plataforma **Bifrost 2.2**: é compatível com o `yggdrasil-v2.2` (Topology Store e Sidecar), com o `muninn-v2.2` (Smart SDK) e com o modelo de dados e de roteamento descritos no Bifrost 2.2+. Enquanto esses componentes preservarem os mesmos contratos gRPC de pagamento (`Authorize`, `Capture`, `Cancel`) e o formato lógico do Journal de pagamentos, as evoluções são tratadas como **backwards‑compatible** para o Huginn. Quebras de compatibilidade exigem sempre uma nova linha coordenada (por exemplo, `huginn-v3.x / yggdrasil-v3.x / muninn-v3.x`) e um plano de migração progressiva de Pods e SDKs.

### 9.2 Dependência Estrutural de Yggdrasil

Huginn depende do **Yggdrasil Sidecar** (localhost) para qualquer acesso a dados transacionais ou de configuração. Toda decisão de qual shard ou Stamp acessar é resolvida pelo Sidecar com base na **Topology API** do Yggdrasil (ver seção 7.1 do documento do Yggdrasil), incluindo cache L1, cache L2 e modo **SiP**. O Huginn nunca fala diretamente com o banco de dados nem com o Topology Store global; ele assume que, se o Sidecar respondeu com sucesso, a operação de dados foi roteada e persistida de acordo com a topologia vigente.

O Huginn é um componente central, mas depende de serviços satélites para operar:

| Componente | Dependência                  | Criticidade | Impacto da Falha                      | Mitigação                                                        | Origem          |
| :--------- | :--------------------------- | :---------- | :------------------------------------ | :--------------------------------------------------------------- | :-------------- |
| **Huginn** | **Yggdrasil Sidecar**        | **Crítica** | Falha total (Panic na inicialização). | **Crash Loop:** O Pod reinicia até o Sidecar subir.              | `ADR-HUGINN-02` |
| **Huginn** | **Conectores (Adquirentes)** | **Alta**    | Falha na autorização (Erro 502/504).  | **Circuit Breaker:** Falha rápida para não represar threads.     | `ADR-HUGINN-09` |
| **Huginn** | **Keycloak / Svalinn**       | **Média**   | Falha na rotação de chaves (JWKS).    | **Cache Local:** Usa chaves antigas até expirar (Grace Period).  | -               |
| **Huginn** | **Svalinn (Validator ID)**   | **Crítica** | Falha na assinatura de blocos (PoA).  | **SiP (Buffer):** Sidecar acumula blocos até renovar identidade. | `Svalinn.md`    |
| **Huginn** | **Vanir Master Data**        | **Alta**    | Falha no roteamento (BIN/Brand).      | **Cache L1 (Sidecar):** Dados quentes em RAM.                    | `Yggdrasil.md`  |
| **Huginn** | **Brokkr Operator**          | **Média**   | Falha na injeção de rotas/config.     | **Static Config:** Usa ConfigMap anterior.                       | `Brokkr.md`     |

O particionamento de carga (sharding) é feito via **Business Cells**, não por chaves de
banco tradicionais.

### 9.3 Dependências de Negócio (Adquirentes)

O Huginn depende da disponibilidade dos serviços externos das adquirentes.

| Adquirente | Conector                 | Protocolo     | Criticidade | Nota                     |
| :--------- | :----------------------- | :------------ | :---------- | :----------------------- |
| **Cielo**  | `huginn-connector-cielo` | ISO8583 (TCP) | Alta        | Requer certificação 3.0. |
| **Rede**   | `huginn-connector-rede`  | ISO8583 (TCP) | Alta        | Requer túnel VPN/MPLS.   |
| **Stone**  | `huginn-connector-stone` | ISO8583 (TCP) | Alta        | Conexão TLS direta.      |

### Grafo de Dependências

```mermaid
flowchart TD
    Huginn(("🐦 Huginn Core"))

    style Huginn fill:#fff,stroke:#333,stroke-width:4px

    %% Dependencies
    Sidecar["🧭 Yggdrasil Sidecar"]
    Conn["🔌 Connectors (Adquirentes)"]
    Auth["🔐 Keycloak / Svalinn"]

    %% Styles
    style Sidecar fill:#ffcdd2,stroke:#b71c1c
    style Conn fill:#ffe0b2,stroke:#e65100
    style Auth fill:#fff9c4,stroke:#fbc02d

    %% Relations
    Huginn -- "gRPC Local (Crítica)" --> Sidecar
    Huginn -- "gRPC (Alta)" --> Conn
    Huginn -- "HTTP (Média)" --> Auth

    classDef crit fill:#ffcdd2,stroke:#b71c1c
    classDef high fill:#ffe0b2,stroke:#e65100
    classDef med fill:#fff9c4,stroke:#fbc02d

    class Crit crit
    class High high
    class Med med
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

Abaixo estão as decisões formais que fundamentam a arquitetura do Huginn.

| ID                  | Título                          | Resumo da Decisão                                                               | Impacto neste Componente                                                     |
| :------------------ | :------------------------------ | :------------------------------------------------------------------------------ | :--------------------------------------------------------------------------- |
| **[ADR-HUGINN-01]** | **Statelessness Puro**          | Adotar arquitetura sem estado local, delegando persistência ao Sidecar.         | Define que o Huginn não pode ter estado local.                               |
| **[ADR-HUGINN-02]** | **Go, gRPC & ISO8583**          | Stack com Go 1.21, gRPC interno e ISO8583/TCP para adquirentes.                 | Define a tecnologia base e protocolos de comunicação.                        |
| **[ADR-HUGINN-03]** | **Aggregated Context**          | Buscar todos os dados necessários em uma única chamada RPC inicial.             | Otimiza a busca de dados reduzindo round-trips (N+1).                        |
| **[ADR-HUGINN-04]** | **Event Sourcing**              | Usar log de eventos imutáveis como fonte da verdade primária.                   | Define o modelo de escrita (Append-Only) e auditoria.                        |
| **[ADR-HUGINN-05]** | **Zero-Latency (Write-Behind)** | Responder ao cliente assim que o Sidecar aceita (202), sem esperar DB.          | Prioriza UX e baixa latência sobre durabilidade síncrona imediata.           |
| **[ADR-HUGINN-06]** | **Ghost Transactions**          | Implementar estorno automático para respostas que chegam após o timeout.        | Define o protocolo de tratamento para respostas tardias de adquirentes.      |
| **[ADR-HUGINN-07]** | **Blind Reversal**              | Permitir estorno baseado em prova criptográfica sem consultar o banco original. | Estabelece o mecanismo de estorno sem consulta ao banco em caso de failover. |
| **[ADR-HUGINN-08]** | **Stand-in Processing (SiP)**   | Ativar buffer local e processamento assíncrono quando o banco cai.              | Define o comportamento de contingência offline e recuperação.                |
| **[ADR-HUGINN-09]** | **Bulkhead de Conectores**      | Isolar conectores instáveis em processos/pods separados.                        | Impõe a separação física (Pods) entre o Huginn e os Conectores ISO8583.      |
| **[ADR-HUGINN-10]** | **Idempotência Estrita**        | Exigir chave única de requisição para garantir exactly-once processing.         | Protege contra duplicidade de cobrança em retries.                           |
| **[ADR-HUGINN-11]** | **Ingress Gateway Pattern**     | Utilizar um Gateway dedicado para terminação TLS e validação de protocolo.      | Define a existência do `huginn-gateway` antes do Core.                       |

---

## Apêndice A: Implementação de Referência (Go Patterns)

Exemplos de como implementar os padrões de resiliência no código Go do Huginn.

### A.1 Late Reversal (Context vs Socket)

```go
// O 'select' aguarda quem chegar primeiro: a resposta ou o timeout.
select {
case isoResponse := <-responseChan:
    // Caminho Feliz: Resposta chegou antes do timeout
    return s.processSuccess(isoResponse), nil

case <-ctx.Done():
    // Timeout de Negócio! O cliente já recebeu erro.
    // Lança monitoramento de Ghost em background para estornar se chegar depois.
    go s.handleGhostTransaction(responseChan, req)
    return nil, status.Error(codes.DeadlineExceeded, "Timeout 15s")
}
```

### A.2 Worker de Drenagem (Rate Limiting)

```go
// Pseudo-código do Worker de Drenagem no Sidecar
func StartDrainWorker() {
    for {
        // Backpressure: Se a CPU estiver alta, prioriza tráfego novo
        if System.CpuUsage() > 70% {
            time.Sleep(2 * time.Second)
            continue
        }

        // Lê lote do disco e envia para o banco
        batch := DiskBuffer.ReadNext(50)
        if len(batch) > 0 {
            Database.Insert(batch) // Respeitando Rate Limit
        }

        time.Sleep(100 * time.Millisecond)
    }
}
```
