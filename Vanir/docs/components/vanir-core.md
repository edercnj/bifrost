---
id: vanir-core
title: Vanir Core
type: Component-Architecture
version: 2.3.0
compatibility: ["vanir-v2.3"]
tech_stack: ["Java 21", "Quarkus 3.x", "gRPC", "GraphQL"]
domain: Control-Plane
owners: ["Bifrost Core Team"]
status: Draft
---

**Tipo:** Service Layer / Placement

## 1. Visão Geral

O **Vanir Core** é o "Motor de Execução" do sistema. Diferente da API (que apenas recebe pedidos), o Core é quem detém a lógica de domínio, as regras de negócio e a autoridade para mudar o estado do sistema.

> **Arquitetura Async-First:** O Core não expõe portas síncronas para escrita. Ele vive de consumir uma fila de Comandos.

## 2. Arquitetura (Command Processor)

O Core atua como um **Worker de Comandos** de alta confiabilidade.

### 2.1 Diagrama de Containers

```mermaid
C4Container
    title Arquitetura Vanir Core (Processor)

    ContainerQueue(command_bus, "Command Bus", "RabbitMQ", "Fila de Comandos (Persistence-First)")

    Container_Boundary(core_boundary, "Vanir Core Service") {
        Container(consumer, "Command Consumer", "Java 21", "Quarkus 3.x", "Lê e deserializa comandos")
        Container(domain_logic, "Domain Engine", "Go Domain", "Executa regras (ex: Valida CNPJ)")
        Container(placement, "Placement Engine", "Algorithm", "Decide em qual Stamp o dado vive")
    }

    System_Ext(sidecar, "Yggdrasil Sidecar", "Global Scope")
    System_Ext(events, "Vanir Events", "RabbitMQ (Out)")

    Rel(command_bus, consumer, "1. Consume(Cmd)", "AMQP")
    Rel(consumer, domain_logic, "2. Execute()")
    Rel(domain_logic, placement, "3. Calculate Placement")
    Rel(domain_logic, sidecar, "4. Persist (Strong Consistency)", "gRPC")
    Rel(domain_logic, events, "5. Emit Event (Integration)", "AMQP")
```

### 2.2 Ciclo de Vida do Comando

1. **Fetch:** Core faz pull de um lote de comandos da fila.
2. **Lock:** Core inicia transação via **Sidecar** (Scope: Global).
3. **Execute:** Roda validações (ex: "Produto existe?").
4. **Commit:** Grava no banco E publica o evento de saída na mesma transação lógica (Outbox Pattern).
5. **Ack:** Confirma para a fila que o comando foi processado.

---

---

## 3. Domain Handlers & Entity Mapping

O Vanir Core não processa "Updates Genéricos". Ele possui **Domain Handlers** especializados para cada intenção de negócio, garantindo a integridade do agregado.

### 3.1 Mapeamento de Comandos (RabbitMQ -> Handler -> Yggdrasil)

Cada mensagem na fila `vanir.input.commands` tem um Routing Key específico que direciona para o Handler correto.

#### **A. Onboarding Handler**

- **Routing Key:** `merchant.cmd.onboard.*`
- **Entities Afetadas:**
  - `vanir.merchants` (Insert)
  - `vanir.merchants_corporate` OU `merchants_individual` (Insert)
  - `vanir.addresses` (Insert Billing/Shipping)
  - `vanir.contacts` (Insert Owner)
- **Lógica de Negócio:**
  1. Verifica unicidade (CPF/CNPJ) no Global Index.
  2. Calcula `Home Stamp` inicial (Placement).
  3. Define `Status = PENDING` até conclusão do KYC assíncrono.

#### **B. Relocation Handler (Mudança de Endereço)**

- **Routing Key:** `merchant.cmd.relocate`
- **Entities Afetadas:**
  - `vanir.addresses` (Insert New + Soft Delete Old)
  - `vanir.merchants` (Update `updated_at`)
- **Lógica de Negócio:**
  1. **Geo-Check:** O novo CEP pertence à mesma região do Stamp atual?
     - _Sim:_ Apenas atualiza endereço.
     - _Não:_ Dispara **Saga de Re-homing** (Migração de Stamp).
  2. Valida consistência fiscal (CNPJ da filial bate com o estado do endereço?).

#### **C. Ownership Transfer Handler (Troca de Titularidade)**

- **Routing Key:** `merchant.cmd.transfer_ownership`
- **Entities Afetadas:**
  - `vanir.contacts` (Insert New Owner + Inactivate Old)
  - `vanir.merchants_startups` (Update equity distribution se aplicável)
- **Lógica de Negócio:**
  1. **Security Freeze:** Altera `RiskProfile` para `HIGH_WATCH`.
  2. Bloqueia antecipação de recebíveis (Trava Financeira).
  3. Dispara evento `kyc.verification.requested` para o novo CPF.

#### **D. Business Profile Handler**

- **Routing Key:** `merchant.cmd.update_profile`
- **Entities Afetadas:**
  - `vanir.merchants` (Update MCC, RiskProfile)
  - `vanir.merchants_corporate` (Update Trade Name)
- **Lógica de Negócio:**
  1. **MCC Check:** Se o novo MCC é de alto risco (ex: Airline, Gambling), exige aprovação humana (Trigger `approval.task.created`).

#### **E. Terminal Handler (Provisioning)**

- **Routing Key:** `vanir.cmd.terminal.provision`
- **Entities Afetadas:**
  - `vanir.terminals` (Insert)
- **Lógica de Negócio:**
  1. **Device Validation Strategy:**
     - **Smartphone:** Verifica integridade do `safetynet_token` (Android) ou `device_check` (iOS). Recusa devices "Rooted/Jailbroken".
     - **SmartPOS:** Verifica se o Serial Number consta na "Allowlist" de fabricação (integração com Supply Chain).
     - **Server/Desktop:** Valida se a origem do IP/TLS é confiável.
  2. **Privacy/LGPD Compliance:**
     - Aplica SHA-256 no campo `hardware_id` (IMEI/MAC) antes de gravar em `hardware_id_hash`. Não persiste o ID cru.
  3. **Auto-Configuration:**
     - Dispara evento `terminal.provisioned` para o **Mimir** preparar o pacote de parâmetros (AIDs/CAPKs) adequado ao modelo.

---

## 4. Pipeline de Execução Detalhado

O diagrama abaixo detalha o ciclo de vida interno de um comando, desde a chegada no RabbitMQ até a persistência segura no YugabyteDB via Sidecar e emissão do evento.

### 4.1 Sequência de Processamento (The Core Loop)

```mermaid
sequenceDiagram
    autonumber
    participant Queue as "RabbitMQ (Input)"
    participant Worker as "Core Worker"
    participant Domain as "Domain Logic"
    participant Sidecar as "Yggdrasil Sidecar"
    participant EventBus as "RabbitMQ (Output)"

    Note over Queue, Worker: 1. Consumption
    Queue->>Worker: Deliver(CmdOnboardPJ)
    Worker->>Worker: Deserialize & Validate Schema


    Note over Worker, Domain: 2. Domain Execution
    Worker->>Domain: Handle(Cmd)
    Domain->>Domain: Execute Business Rules (e.g. Check CPF)

    Note over Domain, Sidecar: 3. Persistence (Sidecar)
    Domain->>Sidecar: BeginTransaction()

    alt Insert Merchant
        Domain->>Sidecar: Upsert(Table="vanir.merchants", Data={...})
    end

    alt Insert Addresses
        Domain->>Sidecar: Upsert(Table="vanir.addresses", Data={...})
    end

    Domain->>Sidecar: CommitTransaction()
    Sidecar-->>Domain: Success(TxID)

    Note over Domain, EventBus: 4. Event Emission
    Domain->>EventBus: Publish(MerchantCreated)

    Note over Worker, Queue: 5. Acknowledgment
    Worker->>Queue: Ack(MessageID)
```

### 4.2 Pseudo-Código do Handler (Go)

Abaixo, um exemplo de como o código Go interage com o **Sidecar Client**.

```go
func (h *OnboardingHandler) Handle(ctx context.Context, cmd Command) error {
    // 1. Domain Validation
    if err := h.validator.Validate(cmd); err != nil {
        return NewBusinessError("Invalid Payload")
    }

    // 2. Prepare Entities
    merchant := MapToMerchant(cmd)
    address := MapToAddress(cmd)

    // 3. Sidecar Transaction (Atomic Write)
    // O Sidecar abstrai a conexão JDBC/YSQL
    tx, err := h.sidecar.BeginTx(ctx)
    if err != nil { return err }
    defer tx.Rollback()

    // 3.1 Write Master Data
    if err := tx.Upsert("vanir.merchants", merchant); err != nil {
        return err
    }
    if err := tx.Upsert("vanir.addresses", address); err != nil {
        return err
    }

    // 4. Commit to YugabyteDB
    if err := tx.Commit(); err != nil {
        return err // Nack: Retry later
    }

    // 5. Emit Event (After Commit)
    event := NewEvent("merchant.created", merchant)
    h.producer.Publish(event)

    return nil // Ack
}
```

---

## 5. Business Flows & Lifecycles (Execução Detalhada)

O **Vanir Core** orquestra os processos de negócio críticos que envolvem interação com outros sistemas.

### 4.1 Onboarding de Novo Merchant (Placement Flow) ()

O fluxo de onboarding demonstra como um novo cliente é cadastrado no sistema e recebe uma "casa" (Home Stamp).

```mermaid
sequenceDiagram
    autonumber
    participant Ops as "👤 Backoffice Operator"
    participant Vanir as "👁 Vanir Core"
    participant Rules as "📋 Placement Engine"
    participant Sindri as "🔥 Sindri"
    participant Stamp as "📦 Target Stamp"
    participant Heimdall as "🔭 Heimdall"

    Note over Ops, Vanir: Fase 1 - Cadastro Lógico
    Ops->>Vanir: CreateMerchant(cnpj, address="RS", products=[])

    Note over Vanir, Rules: Fase 2 - Decisão de Placement
    Vanir->>Rules: EvaluateRules(region="South", size="Small")
    Rules-->>Vanir: PlacementDecision(target="Stamp-BR-Sul")

    Note over Vanir, Sindri: Fase 3 - Validação de Capacidade
    Vanir->>Sindri: CheckStampCapacity("Stamp-BR-Sul")
    Sindri-->>Vanir: CapacityResponse(available=true, slots=1500)

    Note over Vanir, Stamp: Fase 4 - Persistência e Materialização
    Vanir->>Vanir: BeginTransaction()
    Vanir->>Vanir: SelectCell(Merchant.Address) -> "Cell-BR-01"
    Vanir->>Vanir: CommitTransaction()

    Vanir->>EventBus: Publish(MERCHANT_CREATED, Cell-BR-01)
    Stamp->>Stamp: CatalogService.Materialize(Merchant)
    Stamp-->>Vanir: Ack(epoch=42)

    Note over Vanir, Heimdall: Fase 5 - Publicação de Rota
    Vanir->>Heimdall: UpdateTopology(merchant_id -> Stamp-BR-Sul)
    Heimdall->>Heimdall: RebuildRoutingMaps()
```

### 4.2 Expansão para Nova Região (Multi-Stamp Scope)

Quando um Merchant precisa operar em múltiplos Stamps.

```mermaid
sequenceDiagram
    autonumber
    participant Ops as "👤 Backoffice"
    participant Vanir as "👁 Vanir Core"
    participant Sindri as "🔥 Sindri"
    participant NewStamp as "📦 New Stamp US-East"
    participant Heimdall as "🔭 Heimdall"

    Note over Ops, Vanir: Trigger - Expansão de Negócio
    Ops->>Vanir: ExpandScope(merchant_id, region="US-East")

    Note over Vanir, Sindri: Fase 1 - Verificação de Infraestrutura
    Vanir->>Sindri: EnsureStampExists("US-East")
    Sindri-->>Vanir: StampInfo(id="Stamp-US-1", status=Ready)

    Note over Vanir: Fase 2 - Atualização de Escopo
    Vanir->>Vanir: UpdateMerchantScope(add="Stamp-US-1")
    Vanir->>Vanir: CommitTransaction()

    Note over Vanir, NewStamp: Fase 3 - Replicação de Master Data
    Vanir->>NewStamp: PublishEvent(MerchantExtended, full_payload=true)
    NewStamp->>NewStamp: CatalogService.MaterializeFull(Merchant)

    Note over Vanir, Heimdall: Fase 4 - Atualização de Topologia
    Vanir->>Heimdall: AddRoute(merchant_id -> Stamp-US-1)
    Heimdall->>Heimdall: InvalidateCache()
```

### 4.3 Revogação e Suspensão (Fluxo de Segurança)

Coordenação de suspensão imediata em caso de fraude.

```mermaid
sequenceDiagram
    autonumber
    participant Risk as "🚨 Risk Engine"
    participant Vanir as "👁 Vanir Core"
    participant Svalinn as "🛡️ Svalinn"
    participant Stamps as "📦 All Stamps"
    participant Heimdall as "🔭 Heimdall"

    Note over Risk, Vanir: Trigger - Detecção de Fraude
    Risk->>Vanir: SuspendMerchant(merchant_id, reason="fraud_detected")

    Note over Vanir: Atualização Atômica de Status
    Vanir->>Vanir: UpdateStatus(SUSPENDED)
    Vanir->>Vanir: RecordAuditLog(action, operator, timestamp)

    Note over Vanir, Heimdall: Broadcast Paralelo
    par Notificação de Stamps
    Vanir->>Stamps: PublishEvent(MerchantSuspended, immediate=true)
    and Revogação de Certificados
    Vanir->>Svalinn: RevokeAllCertificates(merchant_id)
    Svalinn->>Svalinn: UpdateCRL(certificates)
    and Remoção de Rotas
    Vanir->>Heimdall: RemoveAllRoutes(merchant_id)
    Heimdall->>Heimdall: PurgeFromCache()
    end
```

### 4.4 Ciclo de Vida de Merchant (State Machine)

```mermaid
stateDiagram-v2
    [*] --> Pending : CreateMerchant

    Pending --> Active : Approve + Placement
    Pending --> Rejected : DenyOnboarding

    Active --> Suspended : SuspendMerchant
    Active --> Active : UpdateMerchant

    Suspended --> Active : ReinstateMerchant
    Suspended --> Terminated : TerminateMerchant

    Terminated --> Purged : RetentionExpired
    Purged --> [*]

    Rejected --> [*]
```

### 4.5 Relocation do Merchant (Processo de Re-homing)

```mermaid
sequenceDiagram
    autonumber
    participant Vanir as "Vanir Core"
    participant StampA as "Stamp A"
    participant StampB as "Stamp B"
    participant Heimdall as "Heimdall"
    participant Svalinn as "Svalinn"

    Vanir->>Vanir: Decide Home=Stamp B
    Vanir->>StampA: Publish Scope Update (remove)
    Vanir->>StampB: Publish Scope Update (add + full payload)
    StampB->>StampB: Materialize Master Data
    Vanir->>Svalinn: Revoke/Rotate certs scope (se aplicável)
    Vanir->>Heimdall: HomeAssigned(Merchant -> Stamp B)
    Heimdall-->>Clients: Topology vN (nova Home)
```

---

## 5. Event Specifications (Output Contract)

O Vanir Core é a **Fonte da Verdade** para a topologia de eventos. Todos os eventos de mudança de catálogo são emitidos pelo Core seguindo o padrão CloudEvents.

### 4.1 Topologia RabbitMQ & Schemas

**Business Value:**

1. **Re-homing Zero-Downtime:** A propagação instantânea permite mover varejistas entre Stamps sem interrupção.
2. **Disponibilidade Contínua:** Stamps operam de forma autônoma com os dados cacheados, mesmo se o Control Plane estiver offline.

**Schema (CloudEvents JSON):**

```json
{
  "specversion": "1.0",
  "type": "bifrost.vanir.merchant.created",
  "source": "/vanir/placement",
  "id": "event-uuid",
  "time": "2025-11-28T10:30:00Z",
  "datacontenttype": "application/json",
  "bifrost_epoch": "42",
  "data": {
    "merchant_id": "merchant-uuid",
    "status": "ACTIVE",
    "home_stamp_id": "stamp-br-south"
  }
}
```

**Principais Eventos:**

| Tipo                      | Gatilho                                                                                                               | Consumidor                |
| :------------------------ | :-------------------------------------------------------------------------------------------------------------------- | :------------------------ |
| `merchant.created`        | Novo Merchant                                                                                                         | Catalog Services          |
| `merchant.status_changed` | Mudança de ciclo de vida (ex: Active -> Suspended). **Crítico:** Garante que o Svalinn revogue certificados em massa. | Svalinn (Bulk Revocation) |
| `merchant.updated`        | Alteração cadastral simples (ex: Nome Fantasia).                                                                      |                           |
| `merchant.scope_expanded` | Merchant em novo Stamp                                                                                                | Heimdall, Catalog         |
| `device.provisioned`      | Novo Terminal                                                                                                         | Svalinn                   |

---

## 5. Interfaces (gRPC)

```protobuf
syntax = "proto3";

package bifrost.vanir.v1;

// PlacementService gerencia decisões de alocação de Merchants em Stamps
service PlacementService {
  // Decide o Home Stamp para um novo Merchant baseado em regras de placement
  rpc DecidePlacement (PlacementRequest) returns (PlacementResponse);

  // Retorna a topologia completa para o Heimdall construir mapas de roteamento
  rpc GetTopology (TopologyRequest) returns (TopologyResponse);

  // Expande o escopo de um Merchant para incluir Stamps adicionais
  rpc ExpandScope (ExpandScopeRequest) returns (ExpandScopeResponse);
}

message PlacementRequest {
  string region = 1;           // Região geográfica (ex: "BR-South")
  string merchant_size = 2;    // Classificação de tamanho (ex: "small", "enterprise")
  repeated string requirements = 3; // Requisitos especiais (ex: "pci-level-1")
}

message PlacementResponse {
  string home_stamp_id = 1;           // ID do Stamp primário alocado
  repeated string replica_stamp_ids = 2; // Stamps secundários para leitura
  string catalog_epoch = 3;           // Versão do catálogo para sincronização
  string placement_rule_id = 4;       // ID da regra que determinou o placement
}

message TopologyRequest {
  bool include_inactive = 1;   // Incluir Merchants inativos no mapa
  string stamp_filter = 2;     // Filtrar por Stamp específico (opcional)
}

message TopologyResponse {
  repeated MerchantRoute routes = 1;
  string topology_version = 2;
}

message MerchantRoute {
  string merchant_id = 1;
  string home_stamp_id = 2;
  repeated string scope_stamps = 3;
}

// MerchantStateService expõe o estado do Merchant para componentes internos (Svalinn, Sindri)
service MerchantStateService {
  // Valida status e existência do Merchant (usado pelo Svalinn no Onboarding)
  rpc GetMerchantStatus (GetMerchantStatusRequest) returns (GetMerchantStatusResponse);
}

message GetMerchantStatusRequest {
  string merchant_id = 1;
}

message GetMerchantStatusResponse {
  enum Status {
    UNKNOWN = 0;
    PENDING = 1;
    ACTIVE = 2;
    SUSPENDED = 3;
    TERMINATED = 4;
  }
  Status status = 1;
  bool is_locked = 2; // Trava administrativa/financeira
  string risk_profile = 3; // LOW, MEDIUM, HIGH
}
```
