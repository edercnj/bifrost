---
id: vanir-master-data-hub
title: Vanir
type: Component-Architecture
version: 1.1.0 (Placement-Hub)
compatibility: ["bifrost-v2.2", "sindri-v1.1", "yggdrasil-v2.2"]
tech_stack:
  [
    "Go 1.22",
    "PostgreSQL 16+ (Global Storage)",
    "Kafka / RabbitMQ (Event Bus)",
    "gRPC (Internal API)",
    "GraphQL (Backoffice API)",
  ]
domain: Control-Plane
owners: ["Bifrost Core Team"]
status: Draft
---

## Histórico de Versões

| Versão | Data       | Autor             | Descrição                                                                                                      |
| ------ | ---------- | ----------------- | -------------------------------------------------------------------------------------------------------------- |
| 1.1.0  | 2025-11-27 | Bifrost Architect | Refinamento para modelo de Placement Hub e Event-Driven Replication para Catalog Services.                     |
| 1.0.0  | 2025-11-27 | Bifrost Architect | Criação inicial seguindo o Golden Template. Definição de Master Data, Placement e Integração com Multi-Stamps. |

# 👑 Vanir

**Tipo:** Master Data Management (MDM) & Placement Hub
**Escopo:** Global (Control Plane)
**Responsabilidade:** Ser a "Fonte da Verdade" lógica para cadastros e decidir onde (em qual Stamp) cada cliente deve operar.

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                   |
| --------------------- | ----------------------------------------------------------------------------------------------------------- |
| **Vanir**             | O "Vidente". Hub Global que detém o conhecimento sobre quem são os clientes e onde eles devem viver.        |
| **Master Data**       | Dados de referência com ciclo de vida longo: Merchants, Devices, Products, BINs, Taxas.                     |
| **Placement Rule**    | Lógica que determina o `Home Stamp` de um Merchant (ex: "Merchants do RS vão para o Stamp BR-South").       |
| **Home Stamp**        | O cluster físico onde os dados transacionais (Hot Data) de um Merchant são gravados.                        |
| **Replica Stamp**     | Clusters adicionais que recebem cópia de leitura do Master Data para Disaster Recovery ou acesso local.     |
| **Catalog Event**     | Evento de domínio (ex: `MerchantCreated`, `DeviceRevoked`) publicado pelo Vanir para sincronizar os Stamps. |
| **Activation Policy** | Regras que definem quais produtos (ex: Crédito, Débito, PIX) estão habilitados para um Merchant.            |
| **Scope**             | O conjunto de Stamps onde um Merchant é conhecido.                                                          |

---

## 1. Sumário Executivo

O **Vanir** é o cérebro cadastral do Bifrost. Enquanto o **Sindri** cuida do "Corpo" (Infraestrutura) e o **Huginn** cuida da "Ação" (Transação), o Vanir cuida da "Memória e Identidade".

> **Nota Mitológica:** Na mitologia nórdica, os Vanir são um grupo de deuses associados à sabedoria, fertilidade e previsão do futuro. Analogamente, este componente "prevê" e define onde os recursos devem ser alocados e "fertiliza" os Stamps com os dados necessários para operarem.

O Vanir resolve o problema da **Fragmentação de Estado** em uma arquitetura distribuída. Em vez de cada Stamp ter seu próprio cadastro isolado, o Vanir centraliza a gestão lógica e orquestra a distribuição desses dados para onde eles são necessários.

**Integrações Chave:**

- **Sindri/Brokkr:** Consulta capacidade e existência de Stamps para decidir placement.
- **Yggdrasil Core:** Registra hashes globais de configuração para auditoria.
- **Heimdall:** Alimenta o serviço de descoberta com a topologia atualizada (Quem está onde).
- **Catalog Services:** Envia eventos para os serviços locais dentro de cada Stamp, que materializam o dado para o Huginn.

---

## 2. Stack Tecnológico

O Vanir é construído para consistência e durabilidade, não necessariamente para ultra-baixa latência (diferente do Huginn).

| Domínio         | Componente              | Tecnologia / Padrão  | Justificativa Arquitetural                                                                  |
| :-------------- | :---------------------- | :------------------- | :------------------------------------------------------------------------------------------ |
| **Core Logic**  | **Service Layer**       | **Go (Golang) 1.22** | Tipagem forte e performance para lógica de placement complexa.                              |
| **Storage**     | **Global DB**           | **PostgreSQL 16+**   | Banco relacional robusto para garantir integridade referencial do cadastro global.          |
| **Events**      | **Event Bus**           | **Kafka / RabbitMQ** | Distribuição assíncrona de eventos de catálogo para os Stamps (Fan-out).                    |
| **API**         | **Internal / External** | **gRPC / GraphQL**   | gRPC para comunicação entre sistemas (Sindri, Svalinn); GraphQL para Portais de Backoffice. |
| **Integration** | **Legacy Sync**         | **CDC / Connectors** | Ingestão de dados de sistemas legados (Mainframes, ERPs) se necessário.                     |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

1.  **Global Source of Truth:** Só existe um Vanir. Se há dúvida sobre o estado de um Merchant, o Vanir tem a resposta final.
2.  **Placement Decoupling:** O Merchant não "nasce" em um Stamp. Ele nasce no Vanir, que então decide onde alocá-lo. Isso permite migração (Re-homing) transparente.
3.  **Eventual Consistency (Stamps):** Os Stamps não precisam estar síncronos com o Vanir no milissegundo. Atrasos de segundos são toleráveis para cadastro.
4.  **High Availability (Read):** O Vanir deve estar sempre disponível para consultas de segurança (Svalinn) e roteamento (Heimdall).

### 3.2 Visão C4 (Contexto)

O Vanir orquestra a visão de mundo dos outros componentes.

```mermaid
C4Context
    title Diagrama de Contexto - Vanir

    Person(operator, "Operador / Backoffice", "Gerencia cadastros")
    System_Ext(legacy, "Legacy ERP", "Sistema Corporativo")

    System_Boundary(control_plane, "Bifrost Control Plane") {
        System(vanir, "Vanir", "Master Data & Placement Hub")
        System(sindri, "Sindri", "Infrastructure Provisioner")
        System(svalinn, "Svalinn", "PKI Authority")
        System(heimdall, "Heimdall", "Global Discovery")
        System(ygg_core, "Yggdrasil Core", "Topology Guardian")
    }

    System_Boundary(data_plane, "Bifrost Data Plane (Stamps)") {
        System(stamp_a, "Stamp A", "Catalog Service + Hot Data")
        System(stamp_b, "Stamp B", "Catalog Service + Hot Data")
    }

    Rel(operator, vanir, "Cria Merchant", "GraphQL")
    Rel(legacy, vanir, "Sync Cadastro", "CDC")

    Rel(vanir, sindri, "Solicita Capacidade", "gRPC")
    Rel(vanir, svalinn, "Valida Identidade", "gRPC")
    Rel(vanir, heimdall, "Publica Rotas", "Event")
    Rel(vanir, ygg_core, "Registra Epoch", "gRPC")

    Rel(vanir, stamp_a, "Replica Master Data", "Event Bus")
    Rel(vanir, stamp_b, "Replica Master Data", "Event Bus")
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Onboarding de Novo Merchant (Placement)

Como um novo cliente entra no sistema e ganha uma "casa".

```mermaid
sequenceDiagram
    autonumber
    participant Ops as 👤 Backoffice
    participant Vanir as 👑 Vanir
    participant Sindri as 🔥 Sindri
    participant Stamp as 📦 Stamp (Target)
    participant Heimdall as 👁️ Heimdall

    Note over Ops, Vanir: 1. Cadastro Lógico
    Ops->>Vanir: CreateMerchant(CNPJ, Address="RS")

    Note over Vanir: 2. Decisão de Placement
    Vanir->>Vanir: ApplyRules(Region="South") -> Target="Stamp-BR-Sul"

    Note over Vanir, Sindri: 3. Check Capacidade
    Vanir->>Sindri: CheckAvailability("Stamp-BR-Sul")
    Sindri-->>Vanir: OK (Capacity Available)

    Note over Vanir, Stamp: 4. Materialização
    Vanir->>Vanir: Commit Transaction (HomeStamp="Stamp-BR-Sul")
    Vanir->>Stamp: Publish(MerchantCreated)
    Stamp->>Stamp: Catalog Service Ingests Data

    Note over Vanir, Heimdall: 5. Publicação de Rota
    Vanir->>Heimdall: UpdateTopology(M-123 -> Stamp-BR-Sul)
    Heimdall->>Heimdall: Rebuild Maps
```

### 4.2 Ativação em Nova Região (Expansion)

Quando um Merchant precisa operar em múltiplos Stamps.

```mermaid
sequenceDiagram
    autonumber
    participant Vanir as 👑 Vanir
    participant Sindri as 🔥 Sindri
    participant NewStamp as 📦 New Stamp
    participant Heimdall as 👁️ Heimdall

    Note over Vanir: Trigger: Expansão de Negócio
    Vanir->>Vanir: AddScope(M-123, Region="US-East")

    Note over Vanir, Sindri: 1. Provisionamento (Se necessário)
    Vanir->>Sindri: EnsureCapacity("US-East")
    Sindri-->>Vanir: Stamp-US-1 Ready

    Note over Vanir, NewStamp: 2. Replicação de Master Data
    Vanir->>NewStamp: Publish(MerchantExtended)
    NewStamp->>NewStamp: Catalog Service Materializes Data

    Note over Vanir, Heimdall: 3. Atualização de Topologia
    Vanir->>Heimdall: AddRoute(M-123 -> Stamp-US-1)
```

### 4.3 Revogação e Suspensão

Integração com Svalinn para bloquear acesso imediatamente.

```mermaid
sequenceDiagram
    participant Risk as 🚨 Risk Engine
    participant Vanir as 👑 Vanir
    participant Svalinn as 🛡️ Svalinn
    participant Stamps as 📦 All Stamps
    participant Heimdall as 👁️ Heimdall

    Risk->>Vanir: Alert(Merchant Fraud Detected)
    Vanir->>Vanir: UpdateStatus(SUSPENDED)

    par Broadcast
        Vanir->>Stamps: Event(MerchantSuspended)
        Vanir->>Svalinn: RevokeIdentity(MerchantID)
        Vanir->>Heimdall: RemoveRoutes(MerchantID)
    end

    Note right of Stamps: Catalog Services atualizam local DB.<br/>Huginn bloqueia novas transações.
    Note right of Svalinn: Certificados revogados na CRL.
```

---

## 5. Considerações de Consistência e Evolução

### 5.1 Modelo de Consistência

O Vanir adota **Consistência Eventual** para a propagação de dados para os Stamps, mas **Consistência Forte** interna.

- **Interno (Postgres):** Transações ACID garantem que um Merchant não seja criado duplicado ou com regras inválidas.
- **Externo (Stamps):** Pode haver um delay (lag) entre a ativação no Vanir e a disponibilidade no Stamp.
  - _Mitigação:_ O Muninn SDK recebe um "Token de Ativação" que contém a versão (Epoch) esperada do catálogo. Se o Stamp ainda estiver velho, ele pode forçar um sync ou aguardar.

### 5.2 Disaster Recovery

Se o Vanir cair:

1.  **Impacto:** Ninguém cria/edita Merchants. Ninguém ativa novos Devices.
2.  **Sem Impacto:** Transações de Merchants existentes continuam funcionando (Stamps operam em modo autônomo com o último Master Data conhecido).

---

## 6. Governança e Operação

### 6.1 Hierarquia de Entidades

O modelo de dados do Vanir suporta estruturas complexas de varejo.

```mermaid
classDiagram
    class Corporation {
        UUID id
        String name
    }
    class Merchant {
        UUID id
        String cnpj
        Enum status
        UUID home_stamp_id
    }
    class Store {
        UUID id
        String address
    }
    class Terminal {
        UUID id
        String serial_number
        Enum model
    }
    class Product {
        UUID id
        String type (Credit, Debit, Voucher)
    }

    Corporation "1" -- "*" Merchant
    Merchant "1" -- "*" Store
    Store "1" -- "*" Terminal
    Merchant "*" -- "*" Product : Enablement
```

---

## 7. Observabilidade e Telemetria

### 7.1 Métricas Principais

| Métrica                        | Tipo      | Descrição                                                 |
| :----------------------------- | :-------- | :-------------------------------------------------------- |
| `vanir_active_merchants`       | Gauge     | Total de merchants ativos.                                |
| `vanir_placement_distribution` | Gauge     | Contagem de merchants por Stamp (para ver balanceamento). |
| `vanir_replication_lag_ms`     | Histogram | Tempo entre commit no Vanir e Ack do Stamp.               |

---

## 8. Especificações de Interfaces (Contratos)

### 8.1 API de Placement (gRPC)

```protobuf
service PlacementService {
  // Chamado pelo Sindri ou Backoffice para saber onde por um cliente
  rpc DecidePlacement (PlacementRequest) returns (PlacementResponse);

  // Chamado pelo Heimdall para gerar o mapa
  rpc GetTopology (TopologyRequest) returns (TopologyResponse);
}

message PlacementResponse {
  string home_stamp_id = 1;
  repeated string replica_stamp_ids = 2;
  string catalog_epoch = 3;
}
```

---

## 9. Dependências Explícitas

| Componente | Dependência  | Criticidade | Impacto da Falha               | Mitigação                       |
| :--------- | :----------- | :---------- | :----------------------------- | :------------------------------ |
| **Vanir**  | **Sindri**   | **Média**   | Não sabe quais Stamps existem. | Cache local da lista de Stamps. |
| **Vanir**  | **Database** | **Crítica** | Perda de dados cadastrais.     | Replication + Backup (PITR).    |

---

## 10. Registros de Decisão Arquitetural (ADRs)

### ADR-20: Centralized Master Data Hub

**Status:** Aceito
**Contexto:** Ter dados cadastrais espalhados gera inconsistência e dificulta auditoria.
**Decisão:** Centralizar a escrita e a "verdade" no Vanir. Stamps são apenas leitores (réplicas).
**Consequências:**

- (+) Governança simplificada.
- (-) SPOF para operações de cadastro (não transação).

### ADR-21: Placement Decoupling

**Status:** Aceito
**Contexto:** Hardcodar o Stamp no cadastro do Merchant impede migrações.
**Decisão:** O "Home Stamp" é um atributo dinâmico gerenciado pelo Vanir, não uma propriedade física imutável.
**Consequências:**

- (+) Elasticidade e portabilidade de clientes.
- (+) Complexidade no roteamento (Heimdall precisa estar sempre atualizado).
