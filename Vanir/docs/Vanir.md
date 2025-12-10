---
id: vanir-master-data-hub
title: Vanir
type: Component-Architecture
version: 2.3.0 (Stamp‑MGMT Global DB & Bus)
compatibility: ["sindri-v2.2", "bifrost-v2.2"]
tech_stack:
  [
    "Go 1.22",
    "YugabyteDB 2.20.x",
    "RabbitMQ 3.13.x",
    "gRPC",
    "GraphQL",
    "CDC Connectors",
  ]
domain: Control-Plane
owners: ["Bifrost Core Team"]
status: Draft
---

## Histórico de Versões

| Versão | Data | Autor | Descrição |
| 2.3.0 | 2025-12-04 | Technical Writer (AI) | Amarração explícita do vanir-db-global e Event Bus ao Stamp‑MGMT em Kubernetes (StatefulSet/Operator). |
| ------ | ---------- | --------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2.2.0 | 2025-11-28 | Antigravity | Atualização de versão para alinhamento com Control Plane v2.2 (Audit-Remediation). |
| 2.1.0 | 2025-11-28 | Technical Writer (AI) | Correção de inconsistências arquiteturais (Audit V2). Migração para YugabyteDB e RabbitMQ. Padronização de Go 1.22. Namespacing de ADRs. |
| 2.0.0 | 2025-11-28 | Technical Writer (AI) | Refatoração completa para o Golden Template. Reorganização estrutural das seções. Enriquecimento de conteúdo técnico. Adição de Nota Mitológica. Sanitização de diagramas Mermaid. Mapeamento de ADRs 20 e 21. |
| 1.1.0 | 2025-11-27 | Bifrost Architect | Refinamento para modelo de Placement Hub e Event-Driven Replication para Catalog Services. |
| 1.0.0 | 2025-11-27 | Bifrost Architect | Criação inicial seguindo o Golden Template. Definição de Master Data, Placement e Integração com Multi-Stamps. |

# 👁 Vanir

**Tipo:** Documento de Arquitetura de Componente (CAD)
**Versão:** 2.3.0 (Placement Engine & Global Master Data)
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                                                                                                                   |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Vanir**             | O "Vidente". Hub Global que detém o conhecimento autoritativo sobre quem são os clientes (Merchants) e onde eles devem residir (Home Stamp). Atua como a fonte única de verdade para dados cadastrais.      |
| **Master Data**       | Dados de referência com ciclo de vida longo e baixa volatilidade. Inclui entidades como Merchants, Devices, Products, BINs e Taxas. Diferem de dados transacionais por sua natureza estável e reutilizável. |
| **Placement Rule**    | Regra de negócio que decide onde (em qual Cell) um Merchant deve ser alocado.                                                                                                                               |
| **Home Stamp**        | O cluster físico (Infrastructure Stamp) onde os dados transacionais quentes (Hot Data) de um Merchant são gravados e processados. Representa o domicílio operacional do cliente.                            |
| **Replica Stamp**     | Clusters adicionais que recebem cópia somente-leitura do Master Data para cenários de Disaster Recovery, expansão geográfica ou acesso local otimizado.                                                     |
| **Catalog Event**     | Evento de domínio publicado pelo Vanir para sincronizar o Master Data com os Stamps. Exemplos incluem `MerchantCreated`, `DeviceRevoked` e `MerchantSuspended`.                                             |
| **Activation Policy** | Conjunto de regras que define quais produtos financeiros (Crédito, Débito, PIX, Voucher) estão habilitados para um determinado Merchant. Gerenciado centralmente no Vanir.                                  |
| **Scope**             | O conjunto de Stamps onde um Merchant é conhecido e pode operar. Um Merchant pode ter Scope expandido para múltiplas regiões conforme necessidade de negócio.                                               |
| **Catalog Epoch**     | Versão monotonicamente crescente do catálogo de Master Data. Permite que consumidores (Stamps) verifiquem se estão atualizados em relação à fonte de verdade.                                               |
| **Re-homing**         | Processo de migração de um Merchant de um Home Stamp para outro. Habilitado pelo desacoplamento entre identidade lógica (Vanir) e alocação física (Stamp).                                                  |
| **BIN / IIN**         | **Bank Identification Number**. Os primeiros 6 a 8 dígitos do cartão. Usado pelo Vanir para determinar o banco emissor e o tipo de cartão (Débito/Crédito) para roteamento.                                 |
| **EMV AID**           | **Application Identifier**. Identifica a aplicação no chip do cartão (ex: Visa Electron, Mastercard Credit). O Vanir gerencia a lista global de AIDs suportados.                                            |
| **CAPK**              | **Certification Authority Public Key**. Chaves públicas usadas pelo terminal para validar a autenticidade do cartão offline (SDA/DDA).                                                                      |

---

## 1. Sumário Executivo

O **Vanir** é o hub centralizado de Master Data e Placement da plataforma Bifrost. Enquanto componentes como o **Sindri** cuidam do "Corpo" (infraestrutura física) e o **Huginn** orquestra a "Ação" (processamento de transações), o Vanir é responsável pela "Memória e Identidade" do ecossistema — mantendo a verdade autoritativa sobre quem são os clientes e onde eles devem operar.

> **Nota Mitológica:** Na mitologia nórdica, os Vanir são uma tribo de deuses associada à sabedoria, fertilidade e capacidade de prever o futuro. Diferentemente dos Æsir (deuses guerreiros), os Vanir possuíam poderes de clarividência e eram guardiões de conhecimentos profundos. Analogamente, este componente "prevê" onde os recursos devem ser alocados através de suas Placement Rules, "conhece" profundamente cada entidade do sistema através do Master Data, e "fertiliza" os Stamps distribuídos com os dados cadastrais necessários para que operem de forma autônoma.

O Vanir resolve o problema crítico da **Fragmentação de Estado** em arquiteturas distribuídas ([ADR-VANIR-20]). Em sistemas tradicionais, cada região ou cluster mantém seu próprio cadastro isolado, gerando inconsistências, duplicações e dificuldades de auditoria. O Vanir centraliza a gestão lógica de todas as entidades cadastrais enquanto orquestra a distribuição controlada desses dados para os Stamps que precisam deles.

A arquitetura do Vanir implementa o padrão **Write-Through Replication**: todas as escritas (criação, atualização, revogação) ocorrem exclusivamente no Vanir, que então propaga as mudanças para os Stamps interessados via Event Bus. Os Stamps nunca escrevem diretamente no Master Data — eles são consumidores somente-leitura que materializam projeções locais para acesso de baixa latência.

**Integrações Chave:**

| Componente           | Tipo de Integração       | Propósito                                                                                          |
| -------------------- | ------------------------ | -------------------------------------------------------------------------------------------------- |
| **Sindri/Brokkr**    | Consulta Síncrona (gRPC) | Verifica capacidade e existência de Stamps antes de decisões de Placement.                         |
| **Yggdrasil Core**   | Registro de Configuração | Registra hashes globais de configuração e Epochs de catálogo para auditoria e reconciliação.       |
| **Heimdall**         | Publicação de Eventos    | Alimenta o serviço de descoberta com a topologia atualizada de roteamento (Merchant → Stamp).      |
| **Svalinn**          | Validação e Revogação    | Valida identidades durante onboarding e revoga certificados durante suspensão de Merchants.        |
| **Catalog Services** | Event-Driven Replication | Serviços locais dentro de cada Stamp que consomem eventos e materializam o Master Data localmente. |

---

## 2. Stack Tecnológico

O Vanir é construído priorizando **consistência e durabilidade** sobre ultra-baixa latência. Diferentemente do Huginn (que processa transações em tempo real), o Vanir lida com operações cadastrais onde a correção é mais importante que a velocidade. A latência típica de operações do Vanir é de dezenas a centenas de milissegundos, aceitável para fluxos de onboarding e gestão.

| Domínio         | Componente             | Nome Técnico           | Tecnologia / Padrão                                                                                                                                                                    | Justificativa Arquitetural                                                                                                                                        | Origem / ADR   |
| :-------------- | :--------------------- | :--------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------- |
| **Core Logic**  | **Service Layer**      | `vanir-core`           | **Go (Golang) 1.22**                                                                                                                                                                   | Tipagem forte e alta performance para lógica de placement complexa. Concorrência nativa via goroutines para processar múltiplas decisões de alocação em paralelo. | `ADR-VANIR-20` |
| **Storage**     | **Global Database**    | `vanir-db-global`      | Cluster YugabyteDB executado via Operator como StatefulSet em Kubernetes dentro do Stamp‑MGMT (bifrost-global-meta); nenhuma dependência de banco gerenciado externo.                  | `ADR-VANIR-20`                                                                                                                                                    |
| **Events**      | **Event Bus**          | `bifrost.vanir.events` | Cluster RabbitMQ executado em Kubernetes (StatefulSet/Operator) no Stamp‑MGMT, atuando como barramento de eventos para replicação de catálogo; não utiliza serviço gerenciado externo. | `ADR-VANIR-22`                                                                                                                                                    |
| **API Interna** | **Service-to-Service** | -                      | **gRPC + Protobuf**                                                                                                                                                                    | Comunicação de alta performance entre Vanir e outros componentes do Control Plane (Sindri, Svalinn). Contratos fortemente tipados via IDL.                        | -              |
| **API Externa** | **Backoffice Portal**  | -                      | **GraphQL**                                                                                                                                                                            | Interface flexível para portais administrativos. Permite consultas complexas e agregações sem necessidade de múltiplos endpoints REST.                            | -              |
| **Integration** | **Legacy Sync**        | `vanir-cdc-connector`  | **CDC / Connectors**                                                                                                                                                                   | Ingestão de dados de sistemas legados (Mainframes, ERPs corporativos) quando necessário para migração gradual. Implementado pelo worker `vanir-cdc-connector`.    | -              |

### 2.2 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro da orquestração global:

#### 1. Vanir Core (The Brain)

- **Nome Técnico:** `vanir-core`
- **Papel:** Inteligência Central e API.
- **Responsabilidade:** Expõe as APIs (gRPC/GraphQL) de gestão de cadastro e executa o motor de Placement Rules. É a fonte de verdade lógica que decide onde cada Merchant deve viver.
- **Por que existe:** Centraliza a complexidade de regras de negócio e validações de integridade referencial antes de persistir no banco.

#### 2. Vanir Worker (The Factory)

- **Nome Técnico:** `vanir-worker`
- **Papel:** Processamento Assíncrono.
- **Responsabilidade:** Executa tarefas pesadas em background, como Importação em Massa (Bulk Import), Reconciliação de Catálogo e relatórios analíticos.
- **Por que existe:** Retira carga pesada do caminho crítico da API (`vanir-core`), garantindo que a gestão interativa continue responsiva mesmo durante cargas de lote.

#### 3. Vanir State Store (The Vault)

- **Nome Técnico:** `vanir-state-store`
- **Papel:** Persistência Global (YugabyteDB).
- **Responsabilidade:** Armazena o Master Data com garantia ACID e consistência forte (SERIALIZABLE).
- **Por que existe:** Garante que nunca existam duas versões da verdade sobre um cadastro, eliminando anomalias de dados distribuídos.

#### 4. Vanir Event Bus (The Nervous System)

- **Nome Técnico:** `vanir-event-bus`
- **Papel:** Barramento de Propagação (RabbitMQ Global).
- **Responsabilidade:** Distribui os eventos de mudança (`MerchantCreated`, `MerchantSuspended`) para todos os Stamps interessados.
- **Por que existe:** Desacopla o Vanir dos Stamps, permitindo que a replicação ocorra de forma assíncrona e resiliente (Eventual Consistency).

#### 5. Vanir CDC Connector (The Bridge)

- **Nome Técnico:** `vanir-cdc-connector`
- **Papel:** Ingestão de Legado.
- **Responsabilidade:** Conecta-se a bancos de dados legados (Oracle/SQL Server) para capturar mudanças e replicá-las para o Vanir durante a fase de migração.
- **Por que existe:** Permite convivência pacífica com sistemas antigos sem exigir "Big Bang" migration.

### 2.3 Bibliotecas e SDKs Internos

_Não aplicável. Consumidores usam gRPC stubs gerados ou Muninn SDK._

### 2.1 Configurações de Infraestrutura

O Vanir opera como um serviço singleton no Control Plane, exigindo configurações que priorizem consistência sobre escalabilidade horizontal.

| Componente     | Parâmetro                       | Valor / Política | Justificativa                                                                        |
| :------------- | :------------------------------ | :--------------- | :----------------------------------------------------------------------------------- |
| **YugabyteDB** | `default_transaction_isolation` | `SERIALIZABLE`   | Previne anomalias de concorrência em operações críticas de placement.                |
|                | `ysql_enable_packed_row`        | `true`           | Otimização de storage para tabelas com muitas colunas.                               |
|                | `max_connections`               | `200`            | Limite conservador para evitar contenção. Vanir não é um serviço de alto throughput. |
| **RabbitMQ**   | `publisher_confirms`            | `true`           | Garante que o broker recebeu a mensagem antes de confirmar a transação.              |
|                | `exchange_type`                 | `topic`          | Permite roteamento flexível de eventos por região ou tipo de entidade.               |
| **gRPC**       | `keepalive_time`                | `30s`            | Mantém conexões ativas com Sindri e Svalinn para reduzir latência de reconexão.      |
|                | `max_concurrent_streams`        | `100`            | Limite por conexão para evitar starvation de recursos.                               |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A arquitetura do Vanir é governada por quatro princípios fundamentais que direcionam todas as decisões de design:

1.  **Global Source of Truth (Fonte Única de Verdade) ([ADR-VANIR-20]):** O Vanir é a autoridade final sobre o estado de qualquer entidade cadastral. Quando há dúvida sobre o status de um Merchant, Device ou qualquer outro Master Data, a resposta do Vanir é definitiva. Não existem "cópias primárias" distribuídas — apenas o Vanir escreve, os Stamps apenas lêem.

2.  **Placement Decoupling (Desacoplamento de Alocação) ([ADR-VANIR-21]):** Um Merchant não "nasce" em um Stamp específico. Ele nasce no Vanir como uma entidade lógica abstrata, e o sistema de Placement Rules decide posteriormente onde alocá-lo fisicamente. Esse desacoplamento permite Re-homing transparente: migrar um cliente de um Stamp para outro sem alterar sua identidade ou configurações.

3.  **Eventual Consistency para Stamps ([ADR-VANIR-22]):** Os Stamps consumidores não precisam estar sincronizados com o Vanir no milissegundo. O contrato de consistência permite atrasos de segundos (tipicamente < 5s) para propagação de mudanças cadastrais. Isso simplifica drasticamente a arquitetura de replicação.

4.  **High Availability para Leitura:** Embora o Vanir seja um singleton de escrita, ele deve estar sempre disponível para consultas de segurança (Svalinn validando identidades) e roteamento (Heimdall construindo mapas de topologia). Leituras são escaláveis via réplicas de leitura do YugabyteDB.

### 3.2 Visão C4 (Contexto)

O diagrama abaixo situa o Vanir no ecossistema Bifrost, mostrando suas interações com operadores humanos, sistemas legados e os demais componentes da plataforma.

```mermaid
C4Context
    title Diagrama de Contexto - Vanir Master Data Hub

    Person(operator, "Operador / Backoffice", "Gerencia cadastros de Merchants e Devices")
    System_Ext(legacy, "Legacy ERP", "Sistema Corporativo com dados históricos")

    System_Boundary(control_plane, "Bifrost Control Plane (Stamp‑MGMT em Kubernetes)") {
        System(vanir, "Vanir", "Master Data Hub e Motor de Placement")
        System(sindri, "Sindri", "Infrastructure Provisioner")
        System(svalinn, "Svalinn", "PKI Authority")
        System(heimdall, "Heimdall", "Global Discovery Service")
        System(ygg_core, "Yggdrasil Controller", "Topology Guardian")
    }

    System_Boundary(data_plane, "Bifrost Data Plane - Regional Stamps") {
        System(stamp_a, "Stamp BR-South", "Catalog Service + Huginn + Hot Data")
        System(stamp_b, "Stamp BR-Southeast", "Catalog Service + Huginn + Hot Data")
    }

    Rel(operator, vanir, "Gerencia Cadastros", "GraphQL")
    Rel(legacy, vanir, "Sincroniza Dados Históricos", "CDC / Batch")

    Rel(vanir, sindri, "Consulta Capacidade de Stamps", "gRPC")
    Rel(vanir, svalinn, "Valida/Revoga Identidades", "gRPC")
    Rel(vanir, heimdall, "Publica Topologia de Roteamento", "Event")
    Rel(vanir, ygg_core, "Registra Epoch de Catálogo", "gRPC")

    Rel(vanir, stamp_a, "Replica Master Data", "Event Bus")
    Rel(vanir, stamp_b, "Replica Master Data", "Event Bus")
```

### 3.3 Modelo de Domínio (Hierarquia de Entidades)

O Vanir gerencia uma hierarquia rica de entidades que reflete a estrutura organizacional típica do varejo e serviços financeiros. O modelo suporta desde grandes corporações com milhares de lojas até pequenos comerciantes individuais.

```mermaid
classDiagram
    class Corporation {
        +UUID id
        +String name
        +String tax_id
        +Enum status
        +Timestamp created_at
    }

    class Merchant {
        +UUID id
        +String mcc_code
        +Enum status
        +Enum risk_profile
    }

    class IndividualMerchant {
        +String cpf
        +String full_name
        +Date birth_date
        +String mother_name
    }

    class CorporateMerchant {
        +String cnpj
        +String trade_name
        +String legal_name
        +Date foundation_date
    }

    class Address {
        +UUID id
        +Enum type
        +String street
        +String city
        +String zip_code
    }

    class Contact {
        +UUID id
        +Enum type
        +String name
        +String email
        +Boolean is_legal_rep
    }

    class CardBin {
        +String bin_range_start
        +String bin_range_end
        +Enum type
        +String issuer_code
    }

    class CardBrand {
        +UUID id
        +String name
    }

    Corporation "1" -- "*" Merchant : owns
    Merchant <|-- IndividualMerchant : is-a
    Merchant <|-- CorporateMerchant : is-a
    Merchant "1" -- "*" Address : located_at
    Merchant "1" -- "*" Contact : has
    Merchant "1" -- "*" Store : operates

    class Terminal {
        +UUID id
        +String serial_number
        +Enum model
        +Enum status
        +UUID certificate_id
    }

    class Product {
        +UUID id
        +String type
        +String brand
        +Decimal fee_percent
        +Boolean enabled
    }

    class ActivationPolicy {
        +UUID id
        +UUID merchant_id
        +UUID product_id
        +Timestamp valid_from
        +Timestamp valid_until
    }

    class CardBin {
        +String bin_range_start
        +String bin_range_end
        +Enum type
        +String issuer_code
    }

    class CardBrand {
        +UUID id
        +String name
    }

    class EMVProfile {
        +String aid
        +String label
        +String version
    }

    Corporation "1" -- "*" Merchant : owns
    Merchant "1" -- "*" Store : operates
    Store "1" -- "*" Terminal : contains
    Merchant "1" -- "*" ActivationPolicy : has
    ActivationPolicy "*" -- "1" Product : enables
    CardBrand "1" -- "*" CardBin : issues
    CardBrand "1" -- "*" EMVProfile : defines
```

**Notas sobre o Modelo:**

- **Corporation → Merchant:** Uma corporação (rede de franquias, holding) pode possuir múltiplos Merchants (CNPJs distintos). Cada Merchant é uma unidade de faturamento independente.
- **Merchant → Store:** Um Merchant pode operar múltiplas lojas físicas, cada uma com seu próprio endereço e fuso horário.
- **Store → Terminal:** Cada loja possui um ou mais terminais de pagamento (POS, PIN Pad, etc.), cada um com identidade criptográfica única gerenciada pelo Svalinn.
- **ActivationPolicy:** Define quais produtos financeiros estão habilitados para cada Merchant, com suporte a janelas temporais (promoções, períodos de teste).

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

Esta seção descreve como o Vanir se comporta durante operações críticas, detalhando a sequência de interações entre componentes.

### 4.1 Onboarding de Novo Merchant (Placement Flow) ([ADR-VANIR-21])

O fluxo de onboarding demonstra como um novo cliente é cadastrado no sistema e recebe uma "casa" (Home Stamp) através do motor de Placement Rules.

```mermaid
sequenceDiagram
    autonumber
    participant Ops as "👤 Backoffice Operator"
    participant Vanir as "👁 Vanir"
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

**Considerações do Fluxo:**

- O operador não especifica o Stamp — apenas fornece informações de negócio (endereço, tamanho). O Placement Engine decide a alocação com base em regras configuráveis.
- A verificação de capacidade com o Sindri previne alocação em Stamps sobrecarregados.
- O evento `MerchantCreated` inclui o `epoch` atual do catálogo, permitindo que consumidores detectem se perderam eventos.

**Notas de referência cruzada:**

- Fluxo 4.1 corresponde à Fase 1 do onboarding descrito em Bifrost §6.2.
- Eventos `HomeAssigned` são processados pelo Heimdall conforme §4.1 do documento Heimdall.

### 4.2 Expansão para Nova Região (Multi-Stamp Scope)

Quando um Merchant precisa operar em múltiplos Stamps.

```mermaid
sequenceDiagram
    autonumber
    participant Ops as "👤 Backoffice"
    participant Vanir as "👁 Vanir"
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

**Notas Importantes:**

- O `MerchantExtended` carrega o payload completo do Merchant, não apenas um delta, pois o novo Stamp não possui histórico prévio.
- O Home Stamp original continua sendo a referência primária para dados transacionais. O novo Stamp recebe apenas cópia de leitura do cadastro.

### 4.3 Revogação e Suspensão (Fluxo de Segurança)

Quando um Merchant é detectado com atividade fraudulenta ou viola termos de serviço, o Vanir coordena a suspensão imediata em todos os sistemas.

```mermaid
sequenceDiagram
    autonumber
    participant Risk as "🚨 Risk Engine"
    participant Vanir as "👁 Vanir"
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

    Note right of Stamps: Catalog Services atualizam DB local.<br/>Huginn bloqueia novas transações.
    Note right of Svalinn: Certificados adicionados à CRL.<br/>Terminais perdem acesso em minutos.
```

**Garantias de Segurança:**

- A suspensão é propagada em paralelo para minimizar a janela de tempo em que transações fraudulentas poderiam ser processadas.
- A revogação de certificados no Svalinn garante que mesmo se um Stamp não receber o evento imediatamente, os terminais do Merchant não conseguirão se autenticar.

**Notas de referência cruzada:**

- Fluxo 4.3 corresponde à Fase 1 do onboarding descrito em Bifrost §6.2 para o aspecto de suspensão global de Merchants.
- Eventos `HomeAssigned` são processados pelo Heimdall conforme §4.1 do documento Heimdall, garantindo que rotas inconsistentes sejam eliminadas após suspensões e reintegrações.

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

**Notas de referência cruzada:**

- Fluxo 4.4 corresponde à Fase 1 do onboarding descrito em Bifrost §6.2, detalhando o ciclo de vida completo do Merchant.
- Eventos `HomeAssigned` são processados pelo Heimdall conforme §4.1 do documento Heimdall, refletindo transições de estado que envolvem mudança de Home ou de escopo de atuação.

### 4.5 Fluxo Write-Through Replication (Master Data)

```mermaid
flowchart LR
    Vanir["Vanir (Write)"]
    DB["vanir-db-global (Yugabyte)"]
    Rabbit["RabbitMQ (Catalog Events)"]
    StampA["Stamp A Catalog"]
    StampB["Stamp B Catalog"]

    Vanir -- "INSERT/UPDATE" --> DB
    Vanir -- "Publish Event" --> Rabbit
    Rabbit -- "fanout" --> StampA
    Rabbit -- "fanout" --> StampB
    StampA -- "Materialize" --> StampA
    StampB -- "Materialize" --> StampB
```

### 4.6 Re-homing de Merchant (Stamp A → Stamp B)

```mermaid
sequenceDiagram
    autonumber
    participant Vanir as "Vanir"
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

**Notas sobre Re-homing e revogação:**

- Todo re-homing implica atualização de topologia no Heimdall (`HomeAssigned` com a nova `home_stamp`).
- Certificados e credenciais relevantes são revogados e/ou rotacionados pelo Svalinn para refletir o novo escopo e a nova Home.
- O escopo do Merchant nos Stamps é atualizado, e este fluxo é considerado o caminho canônico para mudança de `home_stamp` entre Stamps/estados.

---

## 5. Resiliência e Continuidade

O Vanir é um componente crítico do Control Plane, mas não está no caminho crítico de transações em tempo real. Sua arquitetura de resiliência reflete essa posição: prioriza consistência e durabilidade sobre disponibilidade instantânea.

### 5.1 Modelo de Consistência ([ADR-VANIR-22])

O Vanir implementa um modelo de consistência híbrido, diferenciando entre operações internas e externas:

**Consistência Interna (YugabyteDB):** Todas as operações de escrita no Vanir são executadas dentro de transações ACID com isolamento SERIALIZABLE. Isso garante que:

- Um Merchant nunca é criado com dados duplicados ou parciais
- Placement Rules nunca alocam o mesmo recurso para dois Merchants simultaneamente
- Atualizações de status são atômicas e auditáveis

**Consistência Externa (Stamps):** A propagação de Catalog Events para os Stamps é eventual. O contrato de SLA define:

- **Latência típica:** < 500ms em condições normais
- **Latência máxima garantida:** < 5s (P99)
- **Mitigação de lag:** O Muninn SDK recebe um "Token de Ativação" contendo o `catalog_epoch` esperado. Se o Stamp consultado estiver com versão inferior, o SDK pode forçar um sync ou aguardar

### 5.2 Disaster Recovery

O Vanir é um singleton global, o que implica riscos específicos de disponibilidade:

**Cenário: Vanir Indisponível**

| Impacto                              | Sem Impacto                                                     |
| ------------------------------------ | --------------------------------------------------------------- |
| Criação de novos Merchants bloqueada | Transações de Merchants existentes continuam funcionando        |
| Edição de cadastros impossível       | Stamps operam em modo autônomo com último Master Data conhecido |
| Ativação de novos Devices bloqueada  | Terminais já provisionados continuam operando                   |
| Decisões de Re-homing suspensas      | Consultas de leitura (se réplica disponível) podem continuar    |

**Estratégia de DR:**

- **RPO (Recovery Point Objective):** < 1 minuto (YugabyteDB xCluster Replication)
- **RTO (Recovery Time Objective):** < 5 minutos (Failover automático para réplica síncrona)
- **Backup:** Point-in-Time Recovery (PITR) com retenção de 30 dias
- **Multi-Region:** Réplica assíncrona em região secundária para DR catastrófico

### 5.3 Fallbacks e Degradação Graceful

| Dependência    | Configuração de Falha | Estratégia de Fallback                                                              |
| :------------- | :-------------------- | :---------------------------------------------------------------------------------- |
| **Sindri**     | 3 erros consecutivos  | Cache local da lista de Stamps ativos (TTL 5min). Decisões de placement usam cache. |
| **Event Bus**  | RabbitMQ indisponível | Buffer em disco local + retry exponencial. Eventos não são perdidos.                |
| **YugabyteDB** | Primary indisponível  | Failover automático para réplica síncrona. Escrita bloqueada até promoção.          |
| **Svalinn**    | Timeout de validação  | Operação de onboarding falha com erro explícito. Não há bypass de segurança.        |

---

## 6. Governança e Operação

A operação do Vanir exige controles rígidos de acesso e auditoria, dado seu papel como fonte de verdade para dados cadastrais sensíveis.

### 6.1 Matriz de Autenticação

| Persona             | Método de Autenticação | Provedor       | Contexto de Uso                                                         |
| ------------------- | ---------------------- | -------------- | ----------------------------------------------------------------------- |
| **Operador Humano** | OIDC / Bearer Token    | Keycloak       | Acesso ao Portal Backoffice GraphQL. Sessões de 8h com MFA obrigatório. |
| **Serviço Interno** | mTLS (X.509)           | Svalinn        | Comunicação gRPC entre Vanir e outros componentes do Control Plane.     |
| **Sistema Legado**  | API Key + IP Whitelist | Vanir Internal | Ingestão de dados via CDC. Acesso restrito a endpoints de sync.         |
| **Admin Sistema**   | Bastion / SSH Certs    | Teleport       | Acesso de emergência ao banco de dados. Requer aprovação de 2 pessoas.  |

### 6.2 RBAC (Role-Based Access Control)

O Vanir implementa controle granular de permissões:

| Role                 | Permissões                                                                |
| -------------------- | ------------------------------------------------------------------------- |
| `merchant:viewer`    | Leitura de cadastros. Não vê dados sensíveis (taxas, limites).            |
| `merchant:editor`    | Criação e edição de Merchants/Stores. Não pode suspender ou revogar.      |
| `merchant:admin`     | Todas as operações de Merchant, incluindo suspensão e Re-homing.          |
| `placement:operator` | Visualização e ajuste de Placement Rules. Não afeta Merchants existentes. |
| `catalog:auditor`    | Acesso somente-leitura a logs de auditoria e histórico de mudanças.       |

### 6.3 Auditoria e Compliance

Todas as operações de escrita no Vanir geram registros de auditoria imutáveis:

```json
{
  "event_id": "uuid",
  "timestamp": "2025-11-28T10:30:00Z",
  "actor": {
    "type": "human",
    "id": "user-uuid",
    "email": "operator@company.com"
  },
  "action": "merchant.suspended",
  "target": {
    "type": "merchant",
    "id": "merchant-uuid"
  },
  "changes": {
    "status": { "from": "ACTIVE", "to": "SUSPENDED" }
  },
  "reason": "fraud_detected",
  "ip_address": "10.0.1.50"
}
```

---

## 7. Observabilidade e Telemetria

O Vanir expõe métricas, logs e traces seguindo o padrão OpenTelemetry definido pela ADR-BIFROST-14.

### 7.1 Métricas Principais

| Métrica                           | Tipo      | Descrição                                                       | Alerta Threshold       |
| :-------------------------------- | :-------- | :-------------------------------------------------------------- | :--------------------- |
| `vanir_active_merchants`          | Gauge     | Total de Merchants com status ACTIVE.                           | N/A (informativo)      |
| `vanir_placement_distribution`    | Gauge     | Contagem de Merchants por Stamp. Labels: `stamp_id`.            | Desbalanceamento > 30% |
| `vanir_replication_lag_ms`        | Histogram | Tempo entre commit no Vanir e Ack do Stamp. Labels: `stamp_id`. | P99 > 5000ms           |
| `vanir_placement_decisions_total` | Counter   | Decisões de placement executadas. Labels: `rule_id`, `result`.  | N/A (throughput)       |
| `vanir_catalog_epoch`             | Gauge     | Versão atual do catálogo de Master Data.                        | N/A (monotônico)       |
| `vanir_db_connections_active`     | Gauge     | Conexões ativas com YugabyteDB.                                 | > 150 (80% capacity)   |

### 7.2 SLIs/SLOs

| Categoria              | SLI (Indicador)                             | SLO (Objetivo) | Janela  |
| :--------------------- | :------------------------------------------ | :------------- | :------ |
| **Disponibilidade**    | Taxa de requisições GraphQL com sucesso     | **99.9%**      | 30 dias |
| **Latência (Escrita)** | Tempo de resposta para CreateMerchant (P99) | **< 500ms**    | 5 min   |
| **Latência (Leitura)** | Tempo de resposta para GetMerchant (P95)    | **< 50ms**     | 5 min   |
| **Replicação**         | Lag de propagação para Stamps (P99)         | **< 5s**       | 5 min   |

---

## 8. Especificações de Interfaces (Contratos)

### 8.1 API gRPC - Placement Service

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

### 8.2 Eventos de Catálogo (Event Bus)

Os Catalog Events seguem o formato CloudEvents com extensões específicas:

```json
{
  "specversion": "1.0",
  "type": "bifrost.vanir.merchant.created",
  "source": "/vanir/placement",
  "id": "event-uuid",
  "time": "2025-11-28T10:30:00Z",
  "datacontenttype": "application/json",
  "bifrost_epoch": "42",
  "bifrost_priority": "normal",
  "data": {
    "merchant_id": "merchant-uuid",
    "cnpj": "12.345.678/0001-90",
    "home_stamp_id": "stamp-br-south",
    "status": "ACTIVE",
    "activation_policies": [...]
  }
}
```

**Tipos de Eventos:**

| Tipo                      | Trigger                           | Consumidores Primários     |
| ------------------------- | --------------------------------- | -------------------------- |
| `merchant.created`        | Novo Merchant cadastrado          | Catalog Services, Heimdall |
| `merchant.updated`        | Dados de Merchant alterados       | Catalog Services           |
| `merchant.suspended`      | Merchant suspenso por fraude      | Catalog Services, Svalinn  |
| `merchant.scope_expanded` | Merchant habilitado em novo Stamp | Catalog Services, Heimdall |
| `device.provisioned`      | Novo Terminal ativado             | Catalog Services, Svalinn  |
| `device.revoked`          | Terminal desativado               | Catalog Services, Svalinn  |

---

## 9. Dependências Explícitas

O grafo de dependências do Vanir é crítico para entender a ordem de inicialização e os riscos de cascata em cenários de falha.

| Componente | Dependência                      | Criticidade | Impacto da Falha                                                                                                                                                                        | Mitigação                                               | Origem |
| :--------- | :------------------------------- | :---------- | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------ | :----- |
| **Vanir**  | **YugabyteDB (vanir-db-global)** | **Crítica** | Perda total de capacidade de escrita e leitura; o cluster é deployado como StatefulSet em Kubernetes no Stamp‑MGMT via YugabyteDB Operator, seguindo ADR‑BIFROST‑07 / ADR‑YGGDRASIL‑08. | `ADR-VANIR-20`                                          |
| **Vanir**  | **Sindri**                       | **Média**   | Não consegue verificar capacidade de Stamps.                                                                                                                                            | Cache local da lista de Stamps ativos (TTL 5min).       | -      |
| **Vanir**  | **Svalinn**                      | **Alta**    | Não consegue validar identidades no onboarding.                                                                                                                                         | Operação falha com erro explícito. Sem bypass.          | -      |
| **Vanir**  | **Event Bus (RabbitMQ Global)**  | **Alta**    | Stamps não recebem novas mudanças de catálogo; o barramento é deployado como StatefulSet/Operator em Kubernetes no Stamp‑MGMT, seguindo ADR‑BIFROST‑07 / ADR‑YGGDRASIL‑08.              | `ADR-VANIR-22`                                          |
| **Vanir**  | **Heimdall**                     | **Baixa**   | Rotas não são atualizadas em tempo real.                                                                                                                                                | Heimdall usa cache. Impacto limitado a novos Merchants. | -      |
| **Vanir**  | **Legacy ERP**                   | **Baixa**   | `vanir-cdc-connector` para de ingerir dados históricos.                                                                                                                                 | Operação continua com dados cacheados/existentes.       | -      |

### 9.1 Ordem de Inicialização (Boot Order)

```mermaid
flowchart LR
    subgraph Tier1 ["Tier 1 - Storage"]
        YB["YugabyteDB"]
        Rabbit["RabbitMQ"]
    end

    subgraph Tier2 ["Tier 2 - Security"]
        Svalinn["Svalinn"]
    end

    subgraph Tier3 ["Tier 3 - Control Plane"]
        Sindri["Sindri"]
        Vanir["Vanir"]
    end

    subgraph Tier4 ["Tier 4 - Discovery"]
        Heimdall["Heimdall"]
    end

    YB --> Vanir
    Rabbit --> Vanir
    Svalinn --> Vanir
    Sindri --> Vanir
    Vanir --> Heimdall
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

A arquitetura do Vanir é fundamentada nas seguintes decisões formalmente registradas:

| ID                   | Título                             | Impacto neste Componente                                                                                                                                               |
| :------------------- | :--------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **[ADR-VANIR-20]**   | **Centralized Master Data Hub**    | Define o Vanir como fonte única de verdade para dados cadastrais. Stamps são leitores (réplicas), nunca escritores. Simplifica governança mas cria SPOF para cadastro. |
| **[ADR-VANIR-21]**   | **Placement Decoupling**           | Estabelece que o Home Stamp é um atributo dinâmico gerenciado pelo Vanir, não uma propriedade imutável. Habilita Re-homing transparente e elasticidade de clientes.    |
| **[ADR-VANIR-22]**   | **Event-Driven Replication**       | Define o uso de eventos (RabbitMQ) para propagar Master Data aos Stamps, garantindo desacoplamento e resiliência com consistência eventual.                            |
| **[ADR-SINDRI-08]**  | **Infrastructure Stamps**          | Contexto: Define a topologia física de Stamps que o Vanir deve gerenciar. Impacto: Vanir precisa conhecer todos os Stamps ativos para decisões de placement.           |
| **[ADR-BIFROST-12]** | **Topologia de Dados Multi-Stamp** | Contexto: Dados quentes não são replicados entre Stamps. Impacto: Vanir deve garantir que Master Data seja replicado para todos os Stamps no Scope do Merchant.        |
| **[ADR-BIFROST-14]** | **Observabilidade Padrão**         | Impõe OpenTelemetry como stack de observabilidade. Vanir deve expor métricas, logs e traces no formato padronizado.                                                    |

### 10.1 Justificativa de Exclusão de ADRs

As seguintes ADRs do ecossistema Bifrost não se aplicam diretamente ao Vanir:

| ADR            | Título                       | Motivo da Exclusão                                                                                  |
| -------------- | ---------------------------- | --------------------------------------------------------------------------------------------------- |
| ADR-BIFROST-01 | Arquitetura Locality-Aware   | Aplica-se ao roteamento de transações (Huginn/Muninn), não à gestão de Master Data.                 |
| ADR-BIFROST-02 | Arquitetura Celular (UBCs)   | Define isolamento no Data Plane. Vanir opera no Control Plane como singleton.                       |
| ADR-BIFROST-03 | Event Sourcing + CQRS        | Vanir usa modelo CRUD tradicional para Master Data. Event Sourcing aplica-se a dados transacionais. |
| ADR-BIFROST-05 | Consistência Híbrida (CP/AP) | Vanir é estritamente CP (consistente). Não opera em modo AP.                                        |
| ADR-MUNINN-09  | Edge-First (CSLB)            | Aplica-se ao Muninn SDK e roteamento de borda. Vanir é acessado apenas por componentes internos.    |

---

## Apêndice A: Detalhes de ADRs Referenciados

### ADR-VANIR-20: Centralized Master Data Hub

**Status:** Aceito
**Data:** 2025-11-27

**Contexto:** Em arquiteturas distribuídas, a proliferação de cópias de dados cadastrais gera inconsistências críticas. Cenários comuns incluem: Merchant ativo em um Stamp mas suspenso em outro; taxas diferentes para o mesmo produto em regiões distintas; dificuldade de auditoria por não haver fonte autoritativa.

**Decisão:** Centralizar toda a escrita e a "verdade" sobre dados cadastrais no Vanir. Stamps são consumidores somente-leitura que materializam projeções locais para acesso de baixa latência. Não existem escritas diretas de Master Data nos Stamps.

**Consequências:**

- (+) Governança simplificada: uma única fonte de verdade para auditoria
- (+) Consistência garantida: impossível ter estados divergentes
- (+) Compliance facilitado: todas as mudanças passam por um ponto central de controle
- (-) Single Point of Failure para operações de cadastro (não afeta transações em andamento)
- (-) Latência adicional para escritas (requer round-trip ao Control Plane)

### ADR-VANIR-21: Placement Decoupling

**Status:** Aceito
**Data:** 2025-11-27

**Contexto:** Hardcodar o Stamp de um Merchant no momento do cadastro impede migrações futuras. Cenários problemáticos incluem: rebalanceamento de carga quando um Stamp fica sobrecarregado; migração de clientes após fusões/aquisições; movimentação por requisitos regulatórios (ex: dados devem ficar em território nacional).

**Decisão:** O "Home Stamp" é um atributo dinâmico gerenciado pelo motor de Placement do Vanir, não uma propriedade física imutável definida no cadastro. A identidade do Merchant (UUID, CNPJ) é estável; sua localização física é flexível.

**Consequências:**

- (+) Elasticidade: Merchants podem ser migrados sem downtime perceptível
- (+) Portabilidade: facilita cenários de DR e expansão geográfica
- (+) Balanceamento: permite redistribuir carga entre Stamps
- (-) Complexidade no roteamento: Heimdall precisa manter mapa sempre atualizado
- (-) Janela de inconsistência: durante Re-homing, pode haver breve período de indisponibilidade

---

## Apêndice B: Recomendações de Remoção

Esta seção lista conteúdos do documento original que são candidatos a remoção em versões futuras, com justificativa técnica.

| Conteúdo Original                             | Localização Original | Motivo da Recomendação                                                                                                 |
| --------------------------------------------- | -------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| _(Nenhum conteúdo identificado para remoção)_ | N/A                  | O documento original estava bem estruturado. Todo o conteúdo foi preservado e reorganizado conforme o Golden Template. |

**Nota:** O documento original (v1.1.0) não continha conteúdo duplicado, obsoleto ou irrelevante. Todas as informações foram preservadas integralmente e enriquecidas durante esta refatoração.
