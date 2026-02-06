---
id: vanir-master-data-hub
title: Vanir
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["sindri-v3.0", "bifrost-v3.0"]
tech_stack:
  [
    "Java 21",
    "Quarkus 3.17.x",
    "YugabyteDB 2.20.x",
    "RabbitMQ 3.13.x (AMQP 0-9-1)",
    "gRPC over HTTP/2 (RFC 7540)",
    "Vanir API",
    "Debezium 2.5.x (Embedded Engine)",
  ]
<!-- ENRICHED: Updated Quarkus to 3.17.x, added AMQP 0-9-1 protocol to RabbitMQ, added RFC 7540 to gRPC, added Debezium version -->
domain: Control-Plane
owners: ["Bifrost Core Team"]
status: Final
---

## 👁 Vanir

**Tipo:** Documento de Arquitetura de Componente (CAD)
**Versão:** 3.0.0 (Bifrost Chain Oracle)
**Status:** Final

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                                                                                                                                                      |
| :----- | :--------- | :-------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2.3.0  | 2025-12-04 | Technical Writer (AI) | Amarração explícita do vanir-db-global e Event Bus ao Stamp‑MGMT em Kubernetes (StatefulSet/Operator).                                                                                                         |
| 2.2.0  | 2025-11-28 | Antigravity           | Atualização de versão para alinhamento com Control Plane v2.2 (Audit-Remediation).                                                                                                                             |
| 2.1.0  | 2025-11-28 | Technical Writer (AI) | Correção de inconsistências arquiteturais (Audit V2). Migração para YugabyteDB e RabbitMQ. Padronização de Go 1.22.                                                                                            |
| 2.0.0  | 2025-11-28 | Technical Writer (AI) | Refatoração completa para o Golden Template. Reorganização estrutural das seções. Enriquecimento de conteúdo técnico. Adição de Nota Mitológica. Sanitização de diagramas Mermaid. Mapeamento de ADRs 20 e 21. |
| 1.1.0  | 2025-11-27 | Bifrost Architect     | Refinamento para modelo de Placement Hub e Event-Driven Replication para Catalog Services.                                                                                                                     |
| 1.0.0  | 2025-11-27 | Bifrost Architect     | Criação inicial seguindo o Golden Template. Definição de Master Data, Placement e Integração com Multi-Stamps.                                                                                                 |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                                                                                                                   |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Vanir**             | O "Vidente". Hub Global que detém o conhecimento autoritativo sobre quem são os clientes (Merchants) e onde eles devem residir (Home Stamp). Atua como a fonte única de verdade para dados cadastrais.      |
| **Master Data**       | Dados de referência com ciclo de vida longo e baixa volatilidade. Inclui entidades como Merchants, Devices, Products, BINs e Taxas. Diferem de dados transacionais por sua natureza estável e reutilizável. |
| **Placement Rule**    | Regra de negócio que decide onde (em qual Cell) um Merchant deve ser alocado.                                                                                                                               |
| **Home Stamp**        | O cluster físico (Infrastructure Stamp) onde os dados transacionais quentes (Hot Data) de um Merchant são gravados e processados. Representa o domicílio operacional do cliente.                            |
| **Replica Stamp**     | Stamps adicionais que recebem cópia somente-leitura do Master Data para cenários de Disaster Recovery, expansão geográfica ou acesso local otimizado.                                                       |
| **Catalog Event**     | Evento de domínio publicado pelo Vanir para sincronizar o Master Data com os Stamps. Exemplos incluem `MerchantCreated`, `DeviceRevoked` e `MerchantSuspended`.                                             |
| **Activation Policy** | Conjunto de regras que define quais produtos financeiros (Crédito, Débito, PIX, Voucher) estão habilitados para um determinado Merchant. Gerenciado centralmente no Vanir.                                  |
| **Scope**             | O conjunto de Stamps onde um Merchant é conhecido e pode operar. Um Merchant pode ter Scope expandido para múltiplas regiões conforme necessidade de negócio.                                               |
| **Catalog Epoch**     | Versão monotonicamente crescente do catálogo de Master Data. Permite que consumidores (Stamps) verifiquem se estão atualizados em relação à fonte de verdade.                                               |
| **Re-homing**         | Processo de migração de um Merchant de um Home Stamp para outro. Habilitado pelo desacoplamento entre identidade lógica (Vanir) e alocação física (Stamp).                                                  |
| **BIN / IIN**         | **Bank Identification Number**. Os primeiros 6 a 8 dígitos do cartão. Usado pelo Vanir para determinar o banco emissor e o tipo de cartão (Débito/Crédito) para roteamento.                                 |
| **EMV AID**           | **Application Identifier**. Identifica a aplicação no chip do cartão (ex: Visa Electron, Mastercard Credit). O Vanir gerencia a lista global de AIDs suportados.                                            |
| **CAPK**              | **Certification Authority Public Key**. Chaves públicas usadas pelo terminal para validar a autenticidade do cartão offline (SDA/DDA).                                                                      |

O sistema opera sob o conceito de **Oracle Pattern**:

1. **Entrada:** Vanir recebe dados do usuário/backoffice (input não-determinístico).
2. **Processamento:** Converte esses dados em uma Transação de Configuração (`ConfigTx`) assinada.
3. **Saída:** Injeta a transação na Blockchain Global (Yggdrasil Ledger), tornando-a determinística e imutável.

---

## 1. Sumário Executivo

O **Vanir** é o **Oráculo (Oracle)** da Bifrost Chain. Componentes blockchain não podem acessar APIs externas (o mundo real) de forma determinística. O Vanir resolve isso sendo a ponte autorizada.

Enquanto componentes como o **Sindri** cuidam do "Corpo" (infraestrutura física) e o **Huginn** orquestra a "Ação", o Vanir é responsável pela "Verdade Externa" — injetando na blockchain fatos como "Merchant X está ativo" ou "Limite Y é 1000".

> **Nota Mitológica:** Na mitologia nórdica, os Vanir são uma tribo de deuses associada à sabedoria, fertilidade e capacidade de prever o futuro. Diferentemente dos Æsir (deuses guerreiros), os Vanir possuíam poderes de clarividência e eram guardiões de conhecimentos profundos. Analogamente, este componente "prevê" onde os recursos devem ser alocados através de suas Placement Rules, "conhece" profundamente cada entidade do sistema através do Master Data, e "fertiliza" os Stamps distribuídos com os dados cadastrais necessários para que operem de forma autônoma.

O Vanir resolve o problema crítico da **Fragmentação de Estado** em arquiteturas distribuídas (). Em sistemas tradicionais, cada região ou cluster mantém seu próprio cadastro isolado, gerando inconsistências, duplicações e dificuldades de auditoria. O Vanir centraliza a gestão lógica de todas as entidades cadastrais enquanto orquestra a distribuição controlada desses dados para os Stamps que precisam deles.

A arquitetura do Vanir implementa o padrão **Write-Through Replication**: todas as escritas (criação, atualização, revogação) ocorrem exclusivamente no Vanir, que persiste no Global Store via Sidecar. O componente **Streamer (CDC)** do Yggdrasil detecta a mudança e popula o Event Bus. Os Stamps nunca escrevem diretamente no Master Data.

**Integrações Chave:**

| Componente           | Tipo de Integração       | Propósito                                                                                          |
| -------------------- | ------------------------ | -------------------------------------------------------------------------------------------------- |
| **Sindri/Brokkr**    | Consulta Síncrona (gRPC) | Verifica capacidade e existência de Stamps antes de decisões de Placement.                         |
| **Yggdrasil Core**   | Registro de Configuração | Registra hashes globais de configuração e Epochs de catálogo para auditoria e reconciliação.       |
| **Heimdall**         | Publicação de Eventos    | Alimenta o serviço de descoberta com a topologia atualizada de roteamento (Merchant → Stamp).      |
| **Svalinn**          | Validação e Revogação    | Valida identidades durante onboarding e revoga certificados durante suspensão de Merchants.        |
| **Catalog Services** | Event-Driven Replication | Serviços locais dentro de cada Stamp que consomem eventos e materializam o Master Data localmente. |

---

## 2. Componentes e Tecnologias

O Vanir é composto por microviços especializados que garantem a integridade do Master Data.

| Componente     | Papel                                                          | Documentação Detalhada               |
| :------------- | :------------------------------------------------------------- | :----------------------------------- |
| **Vanir Core** | **The Brain.** Motor de Placement, Background Jobs e API gRPC. | **👉 [vanir-core](./vanir-core.md)** |
| **Vanir API**  | **The Gateway.** Porta de Entrada Unificada (REST/gRPC).       | **👉 [vanir-api](./vanir-api.md)**   |

### 2.1 Stack Tecnológico

| Domínio        | Componente          | Tecnologia                              | Justificativa                                        |
| :------------- | :------------------ | :-------------------------------------- | :--------------------------------------------------- |
| **Core**       | `vanir-core`        | **Java 21 / Quarkus 3.17.x**            | Alta performance e tipagem forte.                    |
| **Gateway**    | `vanir-api`         | **Java 21 / Quarkus 3.17.x**            | Service Gateway para Console BFF e Integrações.      |
| **Controller** | `vanir-controller`  | **Java 21 / Debezium 2.5.x**            | CDC Engine para Outbox Pattern (Transactional).      |
| **Data**       | `yggdrasil-sidecar` | **Java 21 / Quarkus 3.17.x**            | Agente de dados (Sidecar) para acesso ao YugabyteDB. |
| **Storage**    | `YugabyteDB`        | **YugabyteDB 2.20.x (Distributed SQL)** | Banco de dados global para Master Data e Topologia.  |
| **Messaging**  | `RabbitMQ`          | **RabbitMQ 3.13.x (AMQP 0-9-1)**        | Barramento de eventos para replicação (Data Mesh).   |

<!-- ENRICHED: Added specific versions to all Stack Technologies -->

### 2.2 Referências de Documentação Oficial

<!-- ENRICHED: Added external documentation links table -->

| Tecnologia   | Documentação Oficial                                                 | Versão   |
| :----------- | :------------------------------------------------------------------- | :------- |
| Quarkus      | [quarkus.io/guides](https://quarkus.io/guides)                       | 3.17.x   |
| Debezium     | [debezium.io/documentation](https://debezium.io/documentation)       | 2.5.x    |
| YugabyteDB   | [docs.yugabyte.com](https://docs.yugabyte.com)                       | 2.20.x   |
| RabbitMQ     | [rabbitmq.com/docs](https://www.rabbitmq.com/docs)                   | 3.13.x   |
| SmallRye GQL | [smallrye.io/smallrye-graphql](https://smallrye.io/smallrye-graphql) | 2.x      |
| CloudEvents  | [cloudevents.io](https://cloudevents.io/)                            | 1.0 Spec |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A arquitetura do Vanir é governada por quatro princípios fundamentais que direcionam todas as decisões de design:

1. **Global Source of Truth (Fonte Única de Verdade) ():** O Vanir é a autoridade final sobre o estado de qualquer entidade cadastral. Quando há dúvida sobre o status de um Merchant, Device ou qualquer outro Master Data, a resposta do Vanir é definitiva. Não existem "cópias primárias" distribuídas — apenas o Vanir escreve, os Stamps apenas lêem.

2. **Placement Decoupling (Desacoplamento de Alocação) ():** Um Merchant não "nasce" em um Stamp específico. Ele nasce no Vanir como uma entidade lógica abstrata, e o sistema de Placement Rules decide posteriormente onde alocá-lo fisicamente. Esse desacoplamento permite Re-homing transparente: migrar um cliente de um Stamp para outro sem alterar sua identidade ou configurações.

3. **Eventual Consistency para Stamps ():** Os Stamps consumidores não precisam estar sincronizados com o Vanir no milissegundo. O contrato de consistência permite atrasos de segundos (P99 < 5s) para propagação de mudanças cadastrais. Isso simplifica drasticamente a arquitetura de replicação.
<!-- ENRICHED: Added P99 metric for replication lag -->

4. **High Availability para Leitura:** Embora o Vanir seja um singleton de escrita, ele deve estar sempre disponível para consultas de segurança (Svalinn validando identidades) e roteamento (Heimdall construindo mapas de topologia). Leituras são escaláveis via réplicas de leitura do YugabyteDB.

### 3.2 Visão C4 (Contexto)

<!-- FIXED: Section numbering corrected from 4.2 to 3.2 per Golden Template -->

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

### 3.3 Modelo de Domínio

<!-- DIAGRAM: Added inline ER Diagram replacing external reference per Prompt 2 -->

```mermaid
erDiagram
    Corporation ||--o{ Merchant : "owns"
    Merchant ||--o{ Store : "operates"
    Store ||--o{ Terminal : "has"
    Merchant ||--|| Address : "registered_at"
    Merchant ||--o{ Contact : "has"
    Merchant ||--|| BankAccount : "receives_to"
    Merchant ||--|| ActivationPolicy : "governed_by"
    Merchant ||--|| PlacementRule : "assigned_by"

    Corporation {
        uuid id PK
        string tax_id
        string legal_name
        string status
    }

    Merchant {
        uuid id PK
        uuid corporation_id FK
        string cnpj
        string trade_name
        string status
        string home_stamp
        datetime created_at
    }

    Store {
        uuid id PK
        uuid merchant_id FK
        string name
        string timezone
        boolean active
    }

    Terminal {
        uuid id PK
        uuid store_id FK
        string serial_number
        string type
        string certificate_id
        string status
    }

    Address {
        uuid id PK
        string street
        string city
        string state
        string postal_code
        string country
    }

    Contact {
        uuid id PK
        string type
        string value
        boolean primary
    }

    BankAccount {
        uuid id PK
        string bank_code
        string agency
        string account
        string pix_key
    }

    ActivationPolicy {
        uuid id PK
        boolean credit_enabled
        boolean debit_enabled
        boolean pix_enabled
        boolean voucher_enabled
        datetime valid_from
        datetime valid_until
    }

    PlacementRule {
        uuid id PK
        string region
        string stamp_id
        int priority
        json conditions
    }
```

**Notas sobre o Modelo:**

- **Corporation → Merchant:** Uma corporação (rede de franquias, holding) pode possuir múltiplos Merchants (CNPJs distintos). Cada Merchant é uma unidade de faturamento independente.
- **Merchant → Store:** Um Merchant pode operar múltiplas lojas físicas, cada uma com seu próprio endereço e fuso horário.
- **Store → Terminal:** Cada loja possui um ou mais terminais de pagamento (PoA, PIN Pad, etc.), cada um com identidade criptográfica única gerenciada pelo Svalinn.
- **ActivationPolicy:** Define quais produtos financeiros estão habilitados para cada Merchant, com suporte a janelas temporais (promoções, períodos de teste).

### 3.4 Arquitetura de Componentes (C4 Component)

<!-- DIAGRAM: Added C4 Component diagram per Prompt 2 -->

O diagrama abaixo detalha os componentes internos do Vanir e suas interações:

```mermaid
C4Component
    title Component Diagram - Vanir Internal Architecture

    Container_Boundary(vanir, "Vanir System") {
        Component(api_gateway, "Vanir API", "Quarkus 3.17.x", "Gateway REST/GraphQL para operadores e integrações")
        Component(core_worker, "Vanir Core", "Quarkus 3.17.x", "Motor de Placement e processamento de comandos")
        Component(controller_cdc, "Vanir Controller", "Debezium 2.5.x", "CDC Engine para Outbox Pattern")
        Component(command_bus, "Command Bus", "RabbitMQ 3.13.x", "Fila de comandos assíncronos")
        Component(event_bus, "Event Bus", "RabbitMQ 3.13.x", "Barramento de eventos de domínio")
    }

    ContainerDb(yugabyte, "YugabyteDB", "YugabyteDB 2.20.x", "Global Store para Master Data")

    Container_Ext(svalinn, "Svalinn PKI", "PKI Authority", "Emissão e revogação de certificados")
    Container_Ext(heimdall, "Heimdall", "Discovery", "Serviço de descoberta e roteamento")
    Container_Ext(stamps, "Regional Stamps", "Data Plane", "Consumidores de Master Data")

    Rel(api_gateway, command_bus, "Publica comandos", "AMQP 0-9-1")
    Rel(api_gateway, yugabyte, "Consulta leitura", "SQL via Sidecar")

    Rel(command_bus, core_worker, "Consome comandos", "AMQP 0-9-1")
    Rel(core_worker, yugabyte, "Persiste Master Data", "SQL")
    Rel(core_worker, svalinn, "Valida/Revoga", "gRPC")

    Rel(controller_cdc, yugabyte, "Tail WAL", "CDC")
    Rel(controller_cdc, event_bus, "Publica eventos", "AMQP 0-9-1")

    Rel(event_bus, stamps, "Replica Master Data", "AMQP 0-9-1")
    Rel(event_bus, heimdall, "Atualiza topologia", "AMQP 0-9-1")
```

**Responsabilidades dos Componentes:**

| Componente         | Responsabilidade Principal                      |
| :----------------- | :---------------------------------------------- |
| **API Gateway**    | Porta de entrada unificada (REST/GraphQL/gRPC)  |
| **Core Worker**    | Processamento de comandos e lógica de Placement |
| **Controller CDC** | Captura de mudanças e publicação de eventos     |
| **Command Bus**    | Desacoplamento entre API e processamento        |
| **Event Bus**      | Distribuição de eventos para Stamps e Heimdall  |

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

O **Vanir Core** é o responsável pela execução detalhada de todos os fluxos de negócio. O diagrama abaixo resume as capacidades de orquestração do sistema.

Para diagramas de sequência completos (Mermaid) e detalhes de implementação (passo-a-passo), consulte **👉 [vanir-core > Business Flows](./vanir-core.md#4-business-flows--lifecycles-execução-detalhada)**.

| Capacidade                 | Descrição                                                                                              | Onde encontrar detalhes |
| :------------------------- | :----------------------------------------------------------------------------------------------------- | :---------------------- |
| **Onboarding (Placement)** | Cadastro de novo cliente e decisão automática de Home Stamp baseada em regras de negócio e capacidade. | `vanir-core` §4.1       |
| **Expansão (Multi-Stamp)** | Habilitação de um cliente para operar em múltiplas regiões ou clusters simultaneamente.                | `vanir-core` §4.2       |
| **Segurança (Revogação)**  | Suspensão global imediata de clientes fraudulentos, revogando certificados e rotas em paralelo.        | `vanir-core` §4.3       |
| **Ciclo de Vida**          | Máquina de estados completa do Merchant (Pending -> Active -> Suspended -> Terminated).                | `vanir-core` §4.4       |
| **Relocation**             | Migração transparente de um cliente de um Stamp para outro (Re-homing).                                | `vanir-core` §4.5       |

### 4.0 Merchant Lifecycle (State Machine)

<!-- DIAGRAM: Added State Machine for Merchant Lifecycle per Prompt 2 -->

O diagrama abaixo ilustra a máquina de estados completa do ciclo de vida de um Merchant:

```mermaid
stateDiagram-v2
    [*] --> Pending : Onboarding Initiated

    Pending --> Active : KYB Approved
    Pending --> Terminated : KYB Rejected

    Active --> Suspended : Fraud Detected
    Active --> Suspended : Manual Block
    Active --> Suspended : Compliance Issue
    Active --> Terminated : Voluntary Cancellation

    Suspended --> Active : Appeal Approved
    Suspended --> Terminated : Inactivity 180d

    Terminated --> [*]

    note right of Pending
        Aguardando validação
        KYB pela Receita Federal
    end note

    note right of Suspended
        Certificados revogados
        via Svalinn Bulk Revocation
    end note
```

**Transições de Estado:**

| De        | Para       | Gatilho                             | Ações Automáticas                  |
| :-------- | :--------- | :---------------------------------- | :--------------------------------- |
| Pending   | Active     | KYB aprovado                        | Emissão de certificados (Svalinn)  |
| Active    | Suspended  | Fraude, Bloqueio Manual, Compliance | Bulk Revocation, Notifica Heimdall |
| Suspended | Active     | Recurso aprovado                    | Reemissão de certificados          |
| Suspended | Terminated | Inatividade > 180 dias              | Arquivamento definitivo            |
| Active    | Terminated | Cancelamento voluntário             | Revogação e arquivamento           |

### 4.1 Resumo do Fluxo de Replicação (Oracle Injection)

O Vanir **não** escreve diretamente no banco de dados dos Stamps. Ele **mina** uma transação de configuração no Ledger Global.

```mermaid
sequenceDiagram
    autonumber
    participant Operator as "👤 Operator"
    participant Vanir as "👁 Vanir Core"
    participant Keystore as "🔑 Vanir Keystore"
    participant Ledger as "⛓️ Global Ledger"
    participant Sidecar as "🧭 Sidecar (Stamp)"

    Operator->>Vanir: CreateMerchant(Active)

    Note over Vanir, Ledger: Oracle Injection Phase
    Vanir->>Vanir: Validate Business Rules
    Vanir->>Keystore: Sign(ConfigPayload)
    Keystore-->>Vanir: Signature (Ed25519)
    Vanir->>Ledger: Submit(ConfigTransaction)
    Ledger-->>Vanir: Ack (Block Height #N)

    Note over Ledger, Sidecar: Propagation Phase (Data Follows Proof)
    Sidecar->>Ledger: StreamBlocks()
    Ledger-->>Sidecar: Block #N (Verified)
    Sidecar->>Sidecar: Apply(Merchant=Active)
```

> **Determinismo:** A mudança de configuração (ex: Suspensão) só ocorre efetivamente quando o Bloco #N é processado pelos Stamps. Isso garante que todos os Stamps do mundo vejam a suspensão exatamente no mesmo instante lógico (Block Height), eliminando conditions de corrida.
>
> **Evolução Arquitetural:** O RabbitMQ torna-se um detalhe de implementação da infraestrutura de dados (Yggdrasil), invisível para a camada de aplicação (Vanir).

### 4.2 Re-homing (Orquestração via Metadados)

O **Re-homing** é a operação que migra a gestão de um Merchant de um Stamp para outro. O Vanir executa isso atualizando os **Metadados de Distribuição** no Yggdrasil.

**Fluxo Detalhado:**

1. **Placement Decision:** Vanir decide que `MerchantX` deve mover de `Stamp A` para `Stamp B`.
2. **Scope Update:** Vanir chama `Sidecar.UpdateScope(MerchantX, NewHome=StampB)`.
3. **Data Movement (Yggdrasil):**
   - O **Yggdrasil** detecta a mudança de escopo via CDC.
   - O mecanismo de replicação envia o snapshot do dado para o `Stamp B` (Materialização).
   - Simultaneamente, envia sinal de expiração para o `Stamp A` (Eviction/ReadOnly).

4. **Discovery:** O Heimdall observa a mudança de topologia no banco e atualiza as rotas.

---

## 5. Resiliência e Continuidade

O Vanir é um componente crítico do Control Plane, mas não está no caminho crítico de transações em tempo real. Sua arquitetura de resiliência reflete essa posição: prioriza consistência e durabilidade sobre disponibilidade instantânea.

### 5.1 Consistência e Disponibilidade

- **Consistência:** Detalhada em **👉 [yggdrasil-store](../Yggdrasil/docs/yggdrasil-store.md)** (ACID Interno vs Eventual Externo).
- **Disponibilidade:** **👉 [vanir-core](./vanir-core.md)**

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

| Role                 | Permissões                                                                    |
| -------------------- | ----------------------------------------------------------------------------- |
| `merchant:viewer`    | Leitura de cadastros. Não vê dados sensíveis (taxas, limites).                |
| `merchant:editor`    | Criação e edição de Merchants/Stores. Não pode suspender ou revogar.          |
| `merchant:admin`     | Todas as operações de Merchant, incluindo suspensão e Relocation (Re-homing). |
| `placement:operator` | Visualização e ajuste de Placement Rules. Não afeta Merchants existentes.     |
| `catalog:auditor`    | Acesso somente-leitura a logs de auditoria e histórico de mudanças.           |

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

O Vanir expõe métricas, logs e traces seguindo o padrão OpenTelemetry definido pela .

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

- **API gRPC:** Detalhada em **👉 [vanir-core](./vanir-core.md)**.
- **RabbitMQ Events:** Detalhados em **👉 [vanir-core](./vanir-core.md)**.

### 8.2 Config Transaction (Oracle Protocol)

Estrutura da transação assinada pelo Vanir para injetar configurações na Chain.

```protobuf
syntax = "proto3";
package bifrost.vanir.chain.v1;

message ConfigurationTransaction {
  string oracle_id = 1;        // ID do Vanir (Public Key hash)
  int64 timestamp = 2;
  string operation = 3;        // "MERCHANT_UPDATE", "PLACEMENT_RULE", etc.
  bytes payload_hash = 4;      // Hash do conteúdo (SHA-256)
  bytes signature = 5;         // Assinatura da operação

  // Opcional: Payload embutido ou referência externa (IPFS/CAS)
  bytes payload = 6;
}
```

---

## 9. Dependências Explícitas

O grafo de dependências do Vanir é crítico para entender a ordem de inicialização e os riscos de cascata em cenários de falha.

| Componente | Dependência               | Criticidade | Impacto da Falha                             | Mitigação                                  | Origem    |
| :--------- | :------------------------ | :---------- | :------------------------------------------- | :----------------------------------------- | :-------- |
| **Vanir**  | **Yggdrasil Sidecar**     | **Crítica** | Perda total de escrita.                      | Failover automático.                       |           |
| **Vanir**  | **RabbitMQ (Transitivo)** | **Alta**    | Replicado via Yggdrasil. Vanir não conecta.  | Buffer no Sidecar.                         | Data Mesh |
| **Vanir**  | **Sindri**                | **Média**   | Não consegue verificar capacidade de Stamps. | Cache local da lista de Stamps (TTL 5min). | -         |
| **Vanir**  | **Heimdall**              | **Baixa**   | Rotas não são atualizadas em tempo real.     | Heimdall usa cache. Impacto limitado.      | -         |
| **Vanir**  | **Legacy ERP**            | **Baixa**   | CDC para de ingerir dados históricos.        | Operação continua com dados existentes.    | -         |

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

| ID          | Título                             | Impacto neste Componente                                                                                                                                               |
| :---------- | :--------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ADR-MDM-001 | **Centralized Master Data Hub**    | Define o Vanir como fonte única de verdade para dados cadastrais. Stamps são leitores (réplicas), nunca escritores. Simplifica governança mas cria SPOF para cadastro. |
| ADR-MDM-002 | **Placement Decoupling**           | Estabelece que o Home Stamp é um atributo dinâmico gerenciado pelo Vanir, não uma propriedade imutável. Habilita Re-homing transparente e elasticidade de clientes.    |
| ADR-MDM-003 | **Event-Driven Replication**       | Define o uso de eventos (RabbitMQ) para propagar Master Data aos Stamps, garantindo desacoplamento e resiliência com consistência eventual.                            |
| ADR-MDM-004 | **Infrastructure Stamps**          | Contexto: Define a topologia física de Stamps que o Vanir deve gerenciar. Impacto: Vanir precisa conhecer todos os Stamps ativos para decisões de placement.           |
| ADR-MDM-005 | **Topologia de Dados Multi-Stamp** | Contexto: Dados quentes não são replicados entre Stamps. Impacto: Vanir deve garantir que Master Data seja replicado para todos os Stamps no Scope do Merchant.        |
| ADR-MDM-006 | **Observabilidade Padrão**         | Impõe OpenTelemetry como stack de observabilidade. Vanir deve expor métricas, logs e traces no formato padronizado.                                                    |

### 10.1 Justificativa de Exclusão de ADRs

As seguintes ADRs do ecossistema Bifrost não se aplicam diretamente ao Vanir:

| ADR | Título                       | Motivo da Exclusão                                                                                  |
| --- | ---------------------------- | --------------------------------------------------------------------------------------------------- |
|     | Arquitetura Locality-Aware   | Aplica-se ao roteamento de transações (Huginn/Muninn), não à gestão de Master Data.                 |
|     | Arquitetura Celular (UBCs)   | Define isolamento no Data Plane. Vanir opera no Control Plane como singleton.                       |
|     | Event Sourcing + CQRS        | Vanir usa modelo CRUD tradicional para Master Data. Event Sourcing aplica-se a dados transacionais. |
|     | Consistência Híbrida (CP/AP) | Vanir é estritamente CP (consistente). Não opera em modo AP.                                        |
|     | Edge-First (CSLB)            | Aplica-se ao Muninn SDK e roteamento de borda. Vanir é acessado apenas por componentes internos.    |

---

## Apêndice A: Detalhes de ADRs Referenciados

### : Centralized Master Data Hub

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

### : Placement Decoupling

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
