---
id: mimir-payment-protocols
title: Mimir
type: Component-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["bifrost-v3.0", "vanir-v3.0", "huginn-v3.0", "svalinn-v3.0"]
tech_stack:
  [
    "Java 21",
    "Quarkus 3.17.2",
    "YugabyteDB 2.20.2",
    "RabbitMQ 3.13.6",
    "gRPC 1.60.0",
    "Protobuf",
    "REST (OpenAPI 3.0)",
  ]
domain: Control-Plane
owners: ["Bifrost Payments Team"]
status: Final
---

## ⚗️ Mimir

**Tipo:** Documento de Arquitetura de Componente (CAD)
**Versão:** 3.0.0 (Bifrost Chain Architecture)
**Status:** Final

> **"The Well of Wisdom"** — Na mitologia nórdica, Mimir era o guardião do poço
> da sabedoria sob as raízes de Yggdrasil. Odin sacrificou seu olho para beber
> de suas águas e obter conhecimento. Analogamente, este componente detém o
> conhecimento técnico profundo sobre protocolos de pagamento — a sabedoria
> necessária para que transações sejam processadas corretamente.

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                        |
| :----- | :--------- | :-------------------- | :------------------------------------------------------------------------------- |
| 3.0.0  | 2026-01-09 | Technical Writer (AI) | Expansão completa seguindo Golden Template. Adição de todas as seções faltantes. |
| 2.0.0  | 2025-11-28 | Bifrost Architect     | Separação de Mimir como componente independente do Vanir.                        |
| 1.0.0  | 2025-11-20 | Bifrost Architect     | Versão inicial como submódulo do Vanir.                                          |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                  | Definição                                                                                                                                                                                                                                                                                                                               |
| :--------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Mimir**              | O "Poço da Sabedoria". Sistema responsável pela gestão centralizada de protocolos de pagamento e configurações técnicas de terminais.                                                                                                                                                                                                   |
| **EMV**                | **Europay, Mastercard, Visa**. Padrão global para cartões com chip. Definido nos EMV Books 1-4.                                                                                                                                                                                                                                         |
| **AID**                | **Application Identifier**. Identificador único para aplicações de pagamento no chip do cartão (ex: A0000000031010 para Visa).                                                                                                                                                                                                          |
| **CAPK**               | **Certification Authority Public Key**. Chave pública usada pelo terminal para validar certificados de cartões offline.                                                                                                                                                                                                                 |
| **BIN / IIN**          | **Bank Identification Number / Issuer Identification Number**. Os primeiros 6-8 dígitos do PAN que identificam o emissor.                                                                                                                                                                                                               |
| **TAC**                | **Terminal Action Codes**. Configurações no terminal que determinam quando recusar, solicitar online, ou aceitar offline.                                                                                                                                                                                                               |
| **TVR**                | **Terminal Verification Results**. Bitmap indicando resultados das verificações EMV.                                                                                                                                                                                                                                                    |
| **Kernel**             | Módulo de software que implementa a especificação EMV para uma bandeira específica. Existem 8 kernels padronizados.                                                                                                                                                                                                                     |
| **Mandate**            | Diretriz técnica emitida por uma bandeira (Visa, MC) que deve ser implementada pelos participantes.                                                                                                                                                                                                                                     |
| **Parameter Load**     | Processo de download de tabelas de configuração para o terminal.                                                                                                                                                                                                                                                                        |
| **TAC**                | **Terminal Action Codes**. Configurações (Bitmaps 5 bytes) que definem o comportamento de risco. <br>Ex: **TAC Denial** `00 10 00 00 00` (Bit 8 Byte 2 = "Service not allowed for card product") -> Recusa imediata. <br>Ex: **TAC Online** `80 00 00 00 00` (Bit 8 Byte 1 = "Transaction amount exceeds floor limit") -> Força Online. |
| **TMS**                | **Terminal Management System**. Sistema legado para gerenciamento remoto de terminais.                                                                                                                                                                                                                                                  |
| **MCC**                | **Merchant Category Code**. Código de 4 dígitos classificando o tipo de estabelecimento.                                                                                                                                                                                                                                                |
| **ARQC**               | **Authorization Request Cryptogram**. Criptograma gerado pelo cartão para autenticação online.                                                                                                                                                                                                                                          |
| **ARPC**               | **Authorization Response Cryptogram**. Criptograma de resposta do emissor autenticando a transação.                                                                                                                                                                                                                                     |
| **SDA/DDA/CDA**        | Métodos de autenticação de dados: **Static**, **Dynamic**, **Combined**. Definem nível de segurança offline.                                                                                                                                                                                                                            |
| **Floor Limit**        | Valor máximo para transações offline. Transações acima exigem autorização online.                                                                                                                                                                                                                                                       |
| **Card Scheme**        | Organização que define regras e opera rede de pagamentos (ex: Visa, Mastercard, Elo, Amex).                                                                                                                                                                                                                                             |
| **Table Version**      | Identificador de versão das tabelas de configuração baixadas pelo terminal.                                                                                                                                                                                                                                                             |
| **Contactless (CTLS)** | Transações sem contato usando NFC (Near Field Communication).                                                                                                                                                                                                                                                                           |
| **Kernel ID**          | Identificador do kernel EMV: K1 (JCB), K2 (Mastercard), K3 (Visa), K4 (Amex), K5 (JCB), K6 (Discover), K7 (UnionPay), KC (Elo).                                                                                                                                                                                                         |

---

## 1. Sumário Executivo

O **Mimir** é o **Payment Protocol Center** do ecossistema Bifrost, responsável
por centralizar e gerenciar todo o conhecimento técnico necessário para o
processamento de transações com cartões — desde parâmetros EMV até configurações
de bandeiras.

### 1.1 Problema Resolvido

Em arquiteturas de pagamento tradicionais, as configurações técnicas (AIDs,
CAPKs, BINs, regras de chip) ficam fragmentadas entre:

- Terminais (tabelas locais desatualizadas)
- Adquirentes (configurações inconsistentes)
- Bandeiras (mandates não aplicados)

O Mimir resolve isso centralizando a **fonte de verdade técnica** e garantindo
que todos os participantes tenham configurações consistentes e atualizadas.

### 1.2 Responsabilidades Principais

| Domínio                    | Responsabilidade                                                                                       |
| :------------------------- | :----------------------------------------------------------------------------------------------------- |
| **EMV Kernel Management**  | Manutenção de AIDs, CAPKs, TACs, Floor Limits e parâmetros de risco por bandeira.                      |
| **BIN Database**           | Base autoritativa de BINs com informações de emissor, país, tipo de produto e atributos de roteamento. |
| **Terminal Configuration** | Fonte da verdade para Parameter Load — download de tabelas para POS/TEF.                               |
| **Mandate Compliance**     | Ingestão e aplicação de mandates de Visa, Mastercard, Elo e outras bandeiras.                          |
| **Scheme Integration**     | Integração com Card Schemes para recebimento de atualizações (BIN files, CAPK updates).                |

### 1.3 Fronteira com Outros Sistemas

| Sistema     | Domínio      | O que sabe                          | O que NÃO sabe                           |
| :---------- | :----------- | :---------------------------------- | :--------------------------------------- |
| **Vanir**   | Negócio      | Quem é o Merchant, taxas, contratos | Como validar um ARQC, qual AID usar      |
| **Mimir**   | Técnico      | AIDs, CAPKs, BINs, regras de chip   | Taxas MDR, limites de crédito do lojista |
| **Huginn**  | Orquestração | Como rotear e aprovar transações    | Detalhes de certificação EMV             |
| **Svalinn** | Criptografia | Como assinar e validar criptogramas | Qual CAPK usar para qual bandeira        |

---

## 2. Stack Tecnológico

| Domínio        | Componente          | Tecnologia            | Justificativa                                                                                                                                                                               |
| :------------- | :------------------ | :-------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Core**       | `mimir-core`        | **Java 21 / Quarkus** | Alta performance, tipagem forte, Virtual Threads.                                                                                                                                           |
| **Gateway**    | `mimir-api`         | **Java 21 / Quarkus** | Gateway híbrido para gestão e consulta de terminais.                                                                                                                                        |
| **Data**       | `yggdrasil-sidecar` | **Java 21 / Quarkus** | Acesso padronizado ao banco via sidecar.                                                                                                                                                    |
| **Storage**    | `YugabyteDB`        | **Distributed SQL**   | Banco global para dados de protocolo.                                                                                                                                                       |
| **Messaging**  | `RabbitMQ`          | **AMQP 0-9-1**        | Eventos de atualização de tabelas.                                                                                                                                                          |
| **Cache**      | `Dragonfly`         | **Redis-Compatible**  | Cache de BINs para consultas de baixa latência.                                                                                                                                             |
| **Protocols**  | `gRPC/Protobuf`     | **Protocol Buffers**  | Comunicação interna e com terminais modernos.                                                                                                                                               |
| **Management** | `REST/OpenAPI`      | **OpenAPI 3.0**       | API de backoffice para engenheiros de pagamento.                                                                                                                                            |
| **Ingestion**  | `mimir-controller`  | **Python 3.12**       | **Exceção Arquitetural:** Uso de Python/Airflow/Pandas para ETL de arquivos de bandeiras (CSV/XML). Justificativa: Ecossistema de Data Science superior para manipulação de dados massivos. |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

1. **Separation of Concerns :** Mimir separa a complexidade técnica (EMV,
   criptografia) do domínio de negócio (Vanir). Isso permite que times
   especializados evoluam cada domínio independentemente.

2. **Global Deployment :** Dados de protocolo são globais — não existem "BINs
   regionais" na camada de abstração. O Mimir opera como singleton lógico,
   replicado globalmente via YugabyteDB.

3. **Low-Latency Lookup :** Consultas de BIN durante autorização devem ter
   latência < 5ms (P99). Implementado com cache L1 (in-memory) e L2 (Dragonfly).

4. **Mandate-Driven Updates :** Atualizações de bandeiras são tratadas como
   eventos críticos com auditoria completa e rollback automático em caso de
   falha.

### 3.1.1 Configuração em Camadas (Inheritance Config)

A configuração final do terminal é composta pela sobreposição de regras.

```mermaid
flowchart TD
    Global[Global Rules Scheme]
    Member[Acquirer Member Rules]
    Terminal[Terminal Overrides]
    Effective[Effective Config]

    Global --> Member
    Member --> Terminal
    Terminal --> Effective

    style Global fill:#e1f5fe,stroke:#01579b
    style Member fill:#fff9c4,stroke:#fbc02d
    style Terminal fill:#ffcdd2,stroke:#b71c1c
    style Effective fill:#c8e6c9,stroke:#2e7d32,stroke-width:2px
```

### 3.2 Visão C4 (Contexto)

```mermaid
C4Context
    title Diagrama de Contexto - Mimir Payment Protocol Center

    Person(payment_eng, "Payment Engineer", "Especialista EMV / Bandeiras")
    Person(support, "Suporte N2", "Troubleshooting de terminais")

    System_Boundary(control_plane, "Bifrost Control Plane") {
        System(mimir, "Mimir", "Payment Protocol Center")
        System(mimir_ingester, "Mimir Ingester", "Python ETL Worker")
        System(vanir, "Vanir", "Master Data Hub")
        System(svalinn, "Svalinn", "PKI & Crypto Service")
        System(heimdall, "Heimdall", "Discovery Service")
    }

    System_Ext(schemes, "Card Schemes", "Visa, Mastercard, Elo")
    System_Ext(terminals, "POS / Terminais", "SmartPOS, Legacy POS, SoftPOS")
    System_Ext(tms, "TMS Legado", "Terminal Management System")

    Rel(payment_eng, mimir, "Gerencia Parâmetros", "Backoffice UI")
    Rel(support, mimir, "Consulta Configurações", "API")

    Rel(schemes, mimir_ingester, "Publica Mandates/BINs", "SFTP / API")
    Rel(mimir_ingester, mimir, "Updates DB", "SQL")
    Rel(mimir, svalinn, "Valida Assinaturas CAPK", "gRPC")
    Rel(vanir, mimir, "Consulta MCC Reference", "gRPC")

    Rel(terminals, mimir, "Download Tabelas", "Protobuf/gRPC")
    Rel(tms, mimir, "Proxy Parameter Load", "REST")
    Rel(mimir, heimdall, "Publica Versões de Tabela", "Event")
```

### 3.3 Componentes Internos

| Componente         | Papel                                                                  | Detalhes                                                  |
| :----------------- | :--------------------------------------------------------------------- | :-------------------------------------------------------- |
| **Mimir API**      | Gateway híbrido para gestão (Backoffice) e consulta (Terminais/Huginn) | `👉 [mimir-api](./components/mimir-api.md)`               |
| **Mimir Core**     | Motor de processamento: validação de regras, ingestão de mandates      | `👉 [mimir-core](./components/mimir-core.md)`             |
| **Mimir Ingester** | **Controller**. Pipeline ETL em Python para ingestão de mandates.      | `👉 [mimir-controller](./components/mimir-controller.md)` |
| **BIN Service**    | Microserviço especializado em consultas de BIN de baixa latência       | Otimizado com cache                                       |

### 3.4 Modelo de Dados Principal

```mermaid
erDiagram
    CARD_SCHEME ||--o{ AID : "owns"
    CARD_SCHEME ||--o{ CAPK : "publishes"
    CARD_SCHEME ||--o{ BIN_RANGE : "defines"

    AID ||--o{ KERNEL_CONFIG : "configures"
    AID {
        string aid_hex PK "A0000000031010"
        string scheme_id FK
        string application_label
        int priority
        boolean contactless_supported
        timestamp valid_from
        timestamp valid_until
    }

    CAPK {
        string capk_id PK
        string scheme_id FK
        int index
        bytes public_key
        bytes exponent
        string hash_algorithm
        timestamp expiry_date
        boolean revoked
    }

    BIN_RANGE {
        string bin_range_id PK
        string scheme_id FK
        string bin_low
        string bin_high
        string issuer_name
        string country_code
        string product_type
        boolean debit
        boolean credit
        boolean prepaid
        boolean commercial
    }

    KERNEL_CONFIG {
        string config_id PK
        string aid_hex FK
        int kernel_id
        bytes tac_default
        bytes tac_denial
        bytes tac_online
        int floor_limit
        int ctls_limit
        int cvm_limit
    }

    TABLE_VERSION {
        string version_id PK
        string table_type
        int sequence_number
        timestamp published_at
        string checksum_sha256
    }
```

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Parameter Load (Download de Tabelas)

O fluxo de download de tabelas é crítico para garantir que terminais operem com
configurações atualizadas.

```mermaid
sequenceDiagram
    autonumber
    participant Terminal as "📱 Terminal"
    participant API as "⚗️ Mimir API"
    participant Core as "⚗️ Mimir Core"
    participant Cache as "💾 Cache"
    participant DB as "🐘 YugabyteDB"

    Note over Terminal, API: 1. Terminal inicia Parameter Load
    Terminal->>API: GET /v1/tables/check (current_version)
    API->>Cache: Check latest version
    Cache-->>API: Latest: v2025.01.15

    alt Versão Atual = Latest
        API-->>Terminal: 304 Not Modified
    else Nova Versão Disponível
        API-->>Terminal: 200 OK (new_version available)

        Note over Terminal, DB: 2. Download das Tabelas
        Terminal->>API: GET /v1/tables/download (table_type)
        API->>Core: BuildTablePackage()
        Core->>DB: Query AIDs, CAPKs, BINs
        DB-->>Core: Table Data
        Core->>Core: Sign Package (Svalinn)
        Core-->>API: Signed Package (Protobuf)
        API-->>Terminal: 200 OK (package + signature)

        Note over Terminal: 3. Instalação Local
        Terminal->>Terminal: Verify Signature
        Terminal->>Terminal: Install Tables
        Terminal->>API: POST /v1/tables/ack (installed_version)
        API->>DB: Log Installation
    end
```

### 4.2 Mandate Ingestion

Processo de ingestão de mandates de bandeiras.

```mermaid
flowchart LR
    subgraph Input ["📥 Input"]
        SFTP["SFTP Server"]
        API_Upload["API Upload"]
        Webhook["Scheme Webhook"]
    end

    subgraph Ingestion ["⚗️ Mimir Ingester"]
        Parser["Parser"]
        Validator["Validator"]
        Differ["Differ"]
        Applier["Applier"]
    end

    subgraph Storage ["💾 Storage"]
        DB[(YugabyteDB)]
        History[(Audit Log)]
    end

    subgraph Notification ["📢 Notification"]
        Event["RabbitMQ Event"]
        Heimdall["Heimdall Update"]
    end

    SFTP --> Parser
    API_Upload --> Parser
    Webhook --> Parser

    Parser --> Validator
    Validator --> Differ
    Differ --> Applier

    Applier --> DB
    Applier --> History

    DB --> Event
    Event --> Heimdall
```

### 4.3 BIN Lookup (Runtime)

Consulta de BIN durante autorização — caminho crítico de latência.

```mermaid
sequenceDiagram
    autonumber
    participant Huginn as "🐦 Huginn"
    participant API as "⚗️ Mimir API"
    participant L1 as "💾 L1 Cache (Caffeine)"
    participant L2 as "💾 L2 Cache (Dragonfly)"
    participant DB as "🐘 YugabyteDB"

    Huginn->>API: LookupBIN(bin="411111")

    API->>L1: Get("bin:411111")
    alt L1 Hit
        L1-->>API: BinInfo (< 1ms)
    else L1 Miss
        API->>L2: Get("bin:411111")
        alt L2 Hit
            L2-->>API: BinInfo (< 3ms)
            API->>L1: Set("bin:411111", BinInfo)
        else L2 Miss
            API->>DB: SELECT * FROM bin_ranges WHERE ...
            DB-->>API: BinInfo (< 10ms)
            API->>L2: Set("bin:411111", BinInfo, TTL=1h)
            API->>L1: Set("bin:411111", BinInfo)
        end
    end

    API-->>Huginn: BinInfo { scheme, issuer, country, product_type }
```

---

## 5. Resiliência e Continuidade

### 5.1 Estratégias de Cache

| Camada | Tecnologia | TTL    | Propósito                                    |
| :----- | :--------- | :----- | :------------------------------------------- |
| **L1** | Caffeine   | 5 min  | Cache in-memory no pod, ultra baixa latência |
| **L2** | Dragonfly  | 1 hora | Cache distribuído, sobrevive a restarts      |
| **L3** | YugabyteDB | ∞      | Fonte de verdade, sempre disponível          |

### 5.2 Fallback para Terminais

Se o Mimir estiver indisponível durante Parameter Load:

1. **Terminal mantém tabelas locais** — Operação continua com versão anterior
2. **Retry com backoff exponencial** — Terminal tenta novamente em 5min, 15min,
   1h
3. **Alerta para SRE** — Métricas de "stale tables" disparam alertas

### 5.3 Consistência de Dados

| Cenário                | Comportamento                                                             |
| :--------------------- | :------------------------------------------------------------------------ |
| **Atualização de BIN** | Eventual consistency (< 30s). Cache L2 invalidado via pub/sub.            |
| **Nova CAPK**          | Strong consistency. Requer confirmação antes de propagar.                 |
| **Revogação de CAPK**  | Imediata. Broadcast para todos os nós. Terminais recebem na próxima sync. |

---

## 6. Governança e Operação

### 6.1 Matriz de Autorização

| Operação                | Role Mínima              | Aprovação Adicional    |
| :---------------------- | :----------------------- | :--------------------- |
| Consultar BINs          | `mimir:reader`           | —                      |
| Consultar configurações | `mimir:reader`           | —                      |
| Alterar TACs/Limits     | `mimir:config-editor`    | —                      |
| Adicionar nova CAPK     | `mimir:security-admin`   | Peer review + 2FA      |
| Revogar CAPK            | `mimir:security-admin`   | 2 aprovadores + Ticket |
| Ingerir Mandate         | `mimir:mandate-operator` | Validação automática   |
| Forçar rollback         | `mimir:admin`            | Incident ticket        |

### 6.2 Auditoria

Todas as operações de escrita geram registro de auditoria:

```json
{
  "event_id": "uuid",
  "timestamp": "2026-01-09T10:30:00Z",
  "actor": {
    "type": "human",
    "id": "user-uuid",
    "email": "payment-eng@company.com"
  },
  "action": "capk.created",
  "target": {
    "type": "capk",
    "id": "visa-capk-idx-09"
  },
  "changes": {
    "index": 9,
    "expiry": "2028-12-31"
  },
  "justification": "JIRA-12345: Visa mandate 2026-Q1"
}
```

### 6.3 Ciclo de Vida de Mandates

```mermaid
stateDiagram-v2
    [*] --> Received: Mandate File Arrives
    Received --> Parsing: Start Ingestion
    Parsing --> Validated: All checks pass
    Parsing --> Rejected: Validation fails

    Validated --> Staged: Ready for review
    Staged --> Approved: Manual approval
    Staged --> Rejected: Manual rejection

    Approved --> Applied: Deploy to production
    Applied --> [*]: Active

    Rejected --> [*]: Archived

    note right of Staged
        Mandates com impacto
        alto requerem revisão
        manual antes de aplicar
    end note
```

---

## 7. Observabilidade e Telemetria

### 7.1 Métricas Principais

| Métrica                         | Tipo      | Descrição                                    | Alerta Threshold |
| :------------------------------ | :-------- | :------------------------------------------- | :--------------- |
| `mimir_bin_lookup_latency_ms`   | Histogram | Latência de consulta BIN. Labels: cache_tier | P99 > 10ms       |
| `mimir_parameter_load_total`    | Counter   | Downloads de tabelas. Labels: terminal_type  | —                |
| `mimir_table_version_active`    | Gauge     | Versão atual das tabelas por tipo            | —                |
| `mimir_stale_terminals`         | Gauge     | Terminais com tabelas desatualizadas (> 7d)  | > 5% do parque   |
| `mimir_mandate_ingestion_total` | Counter   | Mandates processados. Labels: scheme, result | —                |
| `mimir_capk_expiry_days`        | Gauge     | Dias até expiração de CAPKs. Labels: scheme  | < 30 dias        |
| `mimir_cache_hit_ratio`         | Gauge     | Taxa de hit de cache. Labels: tier           | < 90% (L2)       |

### 7.2 SLIs/SLOs

| Categoria           | SLI                                         | SLO        | Janela  |
| :------------------ | :------------------------------------------ | :--------- | :------ |
| **Disponibilidade** | Taxa de requisições BIN com sucesso         | **99.99%** | 30 dias |
| **Latência**        | Tempo de resposta para BIN Lookup (P99)     | **< 5ms**  | 5 min   |
| **Latência**        | Tempo de Parameter Load completo (P95)      | **< 30s**  | 5 min   |
| **Freshness**       | % de terminais com tabelas atualizadas (7d) | **> 95%**  | 24h     |

---

## 8. Especificações de Interfaces (Contratos)

### 8.1 API gRPC (Interna)

```protobuf
syntax = "proto3";
package bifrost.mimir.v1;

service MimirService {
  // Consulta informações de BIN
  rpc LookupBIN(LookupBINRequest) returns (LookupBINResponse);

  // Retorna pacote de tabelas para terminal
  rpc GetTablePackage(GetTablePackageRequest) returns (TablePackage);

  // Verifica versão atual das tabelas
  rpc CheckTableVersion(CheckVersionRequest) returns (CheckVersionResponse);

  // Consulta configuração de AID
  rpc GetAIDConfig(GetAIDConfigRequest) returns (AIDConfig);

  // Lista CAPKs ativas para uma bandeira
  rpc ListCAPKs(ListCAPKsRequest) returns (ListCAPKsResponse);
}

message LookupBINRequest {
  string bin = 1; // 6-8 dígitos
}

message LookupBINResponse {
  string scheme_id = 1;
  string issuer_name = 2;
  string country_code = 3;
  string product_type = 4; // DEBIT, CREDIT, PREPAID
  bool is_commercial = 5;
  map<string, string> routing_hints = 6;
}

message TablePackage {
  string version_id = 1;
  bytes aids = 2;     // Serialized AID list
  bytes capks = 3;    // Serialized CAPK list
  bytes bins = 4;     // Serialized BIN ranges
  bytes signature = 5; // Ed25519 signature
  int64 timestamp = 6;
}
```

### 8.2 Eventos RabbitMQ

| Exchange       | Routing Key             | Payload                       | Consumidores        |
| :------------- | :---------------------- | :---------------------------- | :------------------ |
| `mimir.events` | `table.version.updated` | `{ type, version, checksum }` | Heimdall, Terminals |
| `mimir.events` | `capk.created`          | `{ scheme, index, expiry }`   | Svalinn, Audit      |
| `mimir.events` | `capk.revoked`          | `{ scheme, index, reason }`   | Svalinn, Terminals  |
| `mimir.events` | `mandate.applied`       | `{ scheme, mandate_id }`      | Audit               |

---

## 9. Dependências Explícitas

| Mimir Depende De | Criticidade | Impacto se Indisponível                       | Mitigação                              |
| :--------------- | :---------- | :-------------------------------------------- | :------------------------------------- |
| **YugabyteDB**   | **Crítica** | Sem acesso a dados. Operação impossível.      | Cache L2 como fallback                 |
| **Svalinn**      | **Alta**    | Não pode validar/gerar assinaturas de pacotes | Assinaturas pré-cacheadas              |
| **RabbitMQ**     | **Média**   | Eventos não propagados. Terminais com delay   | Retry + polling fallback               |
| **Vanir**        | **Baixa**   | Não consegue resolver MCC reference           | Cache de MCCs                          |
| **Card Schemes** | **Baixa**   | Ingestão de mandates parada                   | Operação continua com dados existentes |

### 9.1 Ordem de Inicialização

```mermaid
flowchart LR
    subgraph Tier1 ["Tier 1 - Storage"]
        YB["YugabyteDB"]
        Rabbit["RabbitMQ"]
    end

    subgraph Tier2 ["Tier 2 - Security"]
        Svalinn["Svalinn"]
    end

    subgraph Tier3 ["Tier 3 - Mimir"]
        Core["Mimir Core"]
        API["Mimir API"]
    end

    YB --> Core
    Rabbit --> Core
    Svalinn --> Core
    Core --> API
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

| ID            | Título                         | Decisão Resumida                                                                     |
| :------------ | :----------------------------- | :----------------------------------------------------------------------------------- |
| ADR-MIMIR-001 | Separation of Concerns         | Mimir separado do Vanir para isolar volatilidade técnica da volatilidade de negócio. |
| ADR-MIMIR-002 | Global Deployment              | Dados de protocolo são globais. Replicação via YugabyteDB síncrono.                  |
| ADR-MIMIR-003 | Low-Latency BIN Lookup         | Cache L1/L2 obrigatório. Latência < 5ms (P99) para BIN lookup.                       |
| ADR-MIMIR-004 | Mandate-Driven Updates         | Atualizações de bandeiras tratadas como eventos críticos com auditoria completa.     |
| ADR-MIMIR-005 | Protobuf for Terminal Protocol | Terminais modernos usam Protobuf over gRPC. Legacy usa REST via TMS proxy.           |
| ADR-MIMIR-006 | Signed Table Packages          | Pacotes de tabelas assinados com Ed25519 (via Svalinn) para garantir integridade.    |
| ADR-MIMIR-007 | EMV Kernel Configuration       | Mimir gerencia configurações para todos os 8 kernels EMV padronizados.               |
| ADR-MIMIR-008 | Python for Datasets            | Uso de Python/Airflow para ETL de tabelas massivas (BIN Tables) em vez de Java.      |

---

## Apêndice A: EMV Kernels Suportados

| Kernel ID | Bandeira         | Contactless | Notas                                |
| :-------- | :--------------- | :---------- | :----------------------------------- |
| K1        | JCB              | ✅          | Japanese Credit Bureau               |
| K2        | Mastercard       | ✅          | PayPass, M/Chip                      |
| K3        | Visa             | ✅          | payWave, qVSDC                       |
| K4        | American Express | ✅          | ExpressPay                           |
| K5        | JCB (J/Speedy)   | ✅          | Variante rápida                      |
| K6        | Discover         | ✅          | D-PAS                                |
| K7        | UnionPay         | ✅          | QuickPass                            |
| KC        | Elo              | ✅          | Kernel brasileiro (baseado em K2/K3) |

---

## Apêndice B: Referências Técnicas

- **EMV Book 1-4:** [EMVCo Specifications](https://www.emvco.com/specifications)
- **ISO/IEC 7812:** Estrutura de PAN e IIN
- **Visa VIS:** Visa Integrated Circuit Card Specification
- **Mastercard M/Chip:** M/Chip Implementation Guide
- **PCI PTS:** Payment Card Industry PIN Transaction Security
