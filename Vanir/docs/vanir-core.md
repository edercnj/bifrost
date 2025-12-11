---
id: vanir-core
title: Vanir Core
type: Component-Architecture
version: 1.0.0
compatibility: ["vanir-v2.3"]
tech_stack: ["Go 1.22", "gRPC", "GraphQL"]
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
        Container(consumer, "Command Consumer", "Go 1.22", "Lê e deserializa comandos")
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

## 3. Background Processing Capability

Além de processar comandos de negócio, o **Vanir Core** executa rotinas de manutenção em background (anteriormente responsabilidade do Worker), garantindo a saúde e consistência do sistema.

### 3.1 Reconciliação de Catálogo (Anti-Entropy)

Garante que os Stamps remotos não estão servindo dados obsoletos.

> **Problema:** Um evento do RabbitMQ pode se perder.
> **Solução:** O Core compara periodicamente o `Catalog Epoch` local com o reportado pelos Stamps.

1. **Scan:** Lê o `Last-Epoch` de todos os Stamps via **Heimdall**.
2. **Detect:** Se `Stamp_Epoch < Vanir_Epoch - Threshold`, detecta "Drift".
3. **Repair:** Força a re-publicação dos eventos perdidos (Replay) apenas para o Stamp afetado.

### 3.2 Atualização Massiva (Batch Operations)

Para operações que afetam milhões de registros (ex: Atualização de Taxas Global):

- **Throttling:** O Core processa as atualizações em "ondas" (ex: 5% da base por minuto) para evitar tempestades de eventos nos Stamps.
- **Atomicidade:** Usa transações em batch para eficiência no banco de dados.

---

## 4. Business Flows & Lifecycles (Execução Detalhada)

O **Vanir Core** orquestra os processos de negócio críticos que envolvem interação com outros sistemas.

### 4.1 Onboarding de Novo Merchant (Placement Flow) ([ADR-VANIR-21])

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

### 4.5 Re-homing de Merchant (Stamp A → Stamp B)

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

| Tipo                      | Gatilho                | Consumidor        |
| :------------------------ | :--------------------- | :---------------- |
| `merchant.created`        | Novo Merchant          | Catalog Services  |
| `merchant.scope_expanded` | Merchant em novo Stamp | Heimdall, Catalog |
| `device.provisioned`      | Novo Terminal          | Svalinn           |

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
```
