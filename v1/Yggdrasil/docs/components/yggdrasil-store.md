# Yggdrasil Store (Distributed Database)

**Nome Técnico:** `yggdrasil-store`
**Tipo:** Infrastructure (Stateful)
**Tech Stack:** YugabyteDB 2.20.x, YugabyteDB Operator, PostgreSQL Wire Protocol
(YSQL)

## 1. Visão Geral

O **Yggdrasil Store** é a espinha dorsal de persistência do Bifrost. Trata-se de
um cluster **YugabyteDB** (banco de dados SQL distribuído compatível com
Postgres) gerenciado via Kubernetes Operator.

Ele opera em um modelo **Híbrido Geo-Distribuído** com dois papéis distintos e
fisicamente separados:

1. **Global Store (Meta):** Cluster no Stamp de Gestão. Armazena a verdade sobre
   a Topologia e Dados Mestres (Vanir).
2. **Regional Store (Data):** Cluster em cada Stamp de Processamento. Armazena o
   Volume Transacional e Dados de Liquidação.

## 2. Responsabilidades

1. **Durabilidade Zero-Loss (RPO=0):** Garantir committed-transactions mesmo com
   falha completa de uma Zona de Disponibilidade (AZ), usando protocolo de
   consenso RAFT.
2. **Geo-Partitioning:** Permitir _Data Residency_ (ex: dados de europeus na
   Europa) via particionamento de tabelas.
3. **Horizontal Scalability:** Escalar de 3 para 100+ nós adicionando Pods K8s,
   sem downtime e com rebalanceamento automático de Tablets.

## 3. Schemas de Domínio (Vanir Global)

O schema `vanir` armazena os **Dados Mestres de Negócio** (Clientes, Lojas,
Contratos). É a fonte da verdade para "Quem" está operando.

> **Estratégia:** Tabelas globais particionadas por região (Geo-Partitioning)
> quando necessário, mas com visão unificada.

### 3.1 Entidades Principais (DDL)

```sql
-- Merchant Base Table (Inheritance Root)
CREATE TABLE vanir.merchants (
    merchant_id UUID PRIMARY KEY,
    mcc_code VARCHAR(4) REFERENCES mimir.mcc_codes(mcc_code), -- FK para Mimir
    status VARCHAR(20), -- 'ACTIVE', 'SUSPENDED', 'PENDING'
    risk_profile VARCHAR(20), -- 'LOW', 'MEDIUM', 'HIGH'
    is_sub_acquirer BOOLEAN DEFAULT FALSE,
    currency_code VARCHAR(3) DEFAULT '986', -- ISO 4217 (BRL)
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ
);

-- PF Extension (Individual) - KYC Strong Rules
CREATE TABLE vanir.merchants_individual (
    merchant_id UUID PRIMARY KEY REFERENCES vanir.merchants(merchant_id),
    cpf VARCHAR(11) UNIQUE NOT NULL,
    full_name VARCHAR(255) NOT NULL,
    birth_date DATE NOT NULL,
    mother_name VARCHAR(255) -- Critical for KYC
);

-- PJ Extension (Corporate) - KYB Strong Rules
CREATE TABLE vanir.merchants_corporate (
    merchant_id UUID PRIMARY KEY REFERENCES vanir.merchants(merchant_id),
    cnpj VARCHAR(14) UNIQUE NOT NULL,
    trade_name VARCHAR(255), -- Nome Fantasia
    legal_name VARCHAR(255) NOT NULL, -- Razão Social
    foundation_date DATE,
    website VARCHAR(255)
);

-- Normalized Addresses (1:N)
CREATE TABLE vanir.addresses (
    address_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES vanir.merchants(merchant_id),
    type VARCHAR(20), -- 'BILLING', 'SHIPPING', 'LEGAL'
    street VARCHAR(255),
    number VARCHAR(20),
    complement VARCHAR(100),
    neighborhood VARCHAR(100),
    city VARCHAR(100),
    state VARCHAR(2),
    zip_code VARCHAR(8),
    country_code VARCHAR(3) DEFAULT 'BRA'
);

-- Normalized Contacts (1:N)
CREATE TABLE vanir.contacts (
    contact_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES vanir.merchants(merchant_id),
    type VARCHAR(20), -- 'OWNER', 'FINANCIAL', 'TECHNICAL'
    name VARCHAR(255),
    email VARCHAR(255),
    phone VARCHAR(20),
    is_legal_representative BOOLEAN DEFAULT FALSE
);
```

## 4. Schemas de Protocolo (Mimir Global)

O schema `mimir` armazena as **Configurações Técnicas de Pagamento**. É a fonte
da verdade para "Como" a transação deve ocorrer.

> **Característica:** Dados de alta criticidade e baixa volatilidade (Schemes,
> Mandates).

### 4.1 Payment Schemes & Parameters

```sql
-- ISO 18245 Merchant Category Codes
CREATE TABLE mimir.mcc_codes (
    mcc_code VARCHAR(4) PRIMARY KEY,
    description VARCHAR(255),
    category_type VARCHAR(50) -- 'Retail', 'Service', 'Airline', etc.
);

-- Card Brands (Bandeiras)
CREATE TABLE mimir.card_brands (
    brand_id UUID PRIMARY KEY,
    name VARCHAR(50), -- 'Visa', 'Mastercard', 'Elo'
    logo_url VARCHAR(255)
);

-- BIN Ranges (Bank Identification Numbers)
CREATE TABLE mimir.card_bins (
    bin_range_start VARCHAR(20) PRIMARY KEY,
    bin_range_end VARCHAR(20),
    brand_id UUID REFERENCES mimir.card_brands(brand_id),
    type VARCHAR(20), -- 'CREDIT', 'DEBIT', 'PREPAID'
    issuer_code VARCHAR(50), -- Código do Banco Emissor
    country_code VARCHAR(3) -- ISO 3166
);
```

### 4.2 EMV Kernel Data (Chip Parameters)

```sql
-- AIDs (Application Identifiers) - "O Cérebro do Chip"
CREATE TABLE mimir.emv_aids (
    aid VARCHAR(32) PRIMARY KEY, -- Hex String (e.g., 'A0000000031010')
    label VARCHAR(50), -- 'Visa Credit'
    application_version_number VARCHAR(10), -- Tag 9F08

    -- Risk Management & Action Codes (Offline Rules)
    tac_default VARCHAR(10),
    tac_denial VARCHAR(10),
    tac_online VARCHAR(10),

    -- Floor Limits & CVM
    floor_limit BIGINT,
    cless_floor_limit BIGINT,
    cless_cvm_limit BIGINT,

    -- Capabilities Flags
    allow_online_pin BOOLEAN DEFAULT TRUE,
    allow_offline_pin BOOLEAN DEFAULT TRUE,
    allow_contactless BOOLEAN DEFAULT TRUE,

    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Dicionário Central de Tags EMV
CREATE TABLE mimir.emv_tags (
    tag VARCHAR(8) PRIMARY KEY, -- Hex String (e.g., '9F02')
    name VARCHAR(100) NOT NULL,
    format VARCHAR(20), -- 'BINARY', 'BCD', 'ASCII'
    source VARCHAR(20), -- 'EMV', 'VISA', 'PROPRIETARY'
    min_length INT,
    max_length INT
);

-- CA Public Keys (Para validação offline SDA/DDA/CDA)
CREATE TABLE mimir.emv_capks (
    rid VARCHAR(10), -- Registered Application Provider ID
    key_index VARCHAR(2), -- Hex Index

    -- RSA Key Components
    modulus TEXT,
    exponent VARCHAR(10),
    checksum VARCHAR(64),
    expiry_date DATE NOT NULL,

    PRIMARY KEY (rid, key_index)
);
```

## 5. Arquitetura Interna e Deployment (K8s)

A infraestrutura é deployada via `yugabytedb-operator`.

### 3.1 Topologia de Processos (Pods)

Cada cluster YugabyteDB é composto por dois StatefulSets distintos:

#### A. YB-Master (Plano de Controle)

- **Função:** Gerencia a localização dos dados (Shards/Tablets), Balanceamento e
  Failover. Não fica no caminho crítico de I/O de dados ("Data IO").
- **Réplicas:** 3 (Distribuídas em 3 AZs).
- **Resources:** CPU Low (2-4 vCPU), RAM Med (4-8 GB), Disk Low (50GB).

#### B. YB-TServer (Plano de Dados - Tablet Server)

- **Função:** Armazena os dados, processa queries (SQL) e participa do consenso
  RAFT.
- **Réplicas:** N (Mínimo 3, escala conforme carga).
- **Resources:** CPU High (16+ vCPU), RAM High (64GB+), Disk High (NVMe).

### 3.2 Diagrama de Rede e Portas

```mermaid
graph TD
    Client[App / Sidecar] -->|TCP 5433 mTLS| TServer[Service: yb-tservers<br/>YSQL Protocol]

    subgraph K8s Cluster Stamp
        subgraph Master-Pods
            M1[yb-master-0] <-->|RPC 7100| M2[yb-master-1]
            M2 <-->|RPC 7100| M3[yb-master-2]
            M1 <-->|RPC 7100| M3
        end

        subgraph TServer-Pods
            T1[yb-tserver-0] <-->|RPC 9100| T2[yb-tserver-1]
            T2 <-->|RPC 9100| T3[yb-tserver-2]
            T1 <-->|RPC 9100| T3
        end

        M1 -.->|Heartbeat 7100| T1
    end

    Ops[Admin/Prometheus] -->|HTTP 7000| M1
    Ops -->|HTTP 9000| T1
```

```mermaid
erDiagram
    MERCHANT ||--o{ PAYMENT_EVENT : "origina"
    TERMINAL ||--o{ PAYMENT_EVENT : "captura"
    PAYMENT_EVENT ||--o| IDEMPOTENCY_LOCK : "bloqueia"
    PAYMENT_EVENT ||--o{ SETTLEMENT_ENTRY : "gera"

    MERCHANT {
        uuid id
        string doc_number
    }
    PAYMENT_EVENT {
        uuid id
        int amount
        string status
    }
    SETTLEMENT_ENTRY {
        uuid id
        date pay_date
    }
```

<!-- DIAGRAM ADDED: Complete Multi-Schema ER Diagram -->

### 3.2.1 Diagrama ER Completo (Todos os Schemas)

```mermaid
erDiagram
    %% === VANIR SCHEMA (Master Data) ===
    vanir_merchants ||--o{ vanir_addresses : "has"
    vanir_merchants ||--o{ vanir_contacts : "has"
    vanir_merchants ||--o{ vanir_terminals : "owns"
    vanir_merchants ||--o| vanir_merchants_individual : "extends_pf"
    vanir_merchants ||--o| vanir_merchants_corporate : "extends_pj"
    vanir_merchants }o--|| mimir_mcc_codes : "categorized_by"

    vanir_merchants {
        uuid merchant_id PK
        varchar mcc_code FK
        varchar status
        varchar risk_profile
        boolean is_sub_acquirer
        varchar currency_code
    }
    vanir_terminals {
        uuid terminal_id PK
        uuid merchant_id FK
        varchar type
        varchar platform
        varchar hardware_id_hash
    }
    vanir_addresses {
        uuid address_id PK
        uuid merchant_id FK
        varchar type
        varchar city
        varchar state
    }

    %% === MIMIR SCHEMA (Payment Protocols) ===
    mimir_mcc_codes ||--o{ vanir_merchants : "classifies"
    mimir_card_brands ||--o{ mimir_card_bins : "contains"

    mimir_mcc_codes {
        varchar mcc_code PK
        varchar description
        varchar category_type
    }
    mimir_card_brands {
        uuid brand_id PK
        varchar name
    }
    mimir_card_bins {
        varchar bin_range_start PK
        varchar bin_range_end
        uuid brand_id FK
        varchar type
    }

    %% === HUGINN SCHEMA (Transactional Hot Data) ===
    huginn_authorization_events }o--|| vanir_merchants : "originates_from"
    huginn_authorization_events }o--|| vanir_terminals : "captured_by"
    huginn_authorization_events ||--o| huginn_idempotency_locks : "locks"

    huginn_authorization_events {
        uuid event_id PK
        uuid merchant_id FK
        uuid terminal_id FK
        bigint amount_cents
        varchar status
        varchar response_code
    }
    huginn_idempotency_locks {
        varchar key_hash PK
        timestamp created_at
        int ttl_seconds
    }

    %% === FORSETI SCHEMA (Financial Ledger) ===
    huginn_authorization_events ||--o{ forseti_ledger_transactions : "triggers"
    forseti_ledger_transactions ||--o{ forseti_ledger_postings : "contains"
    forseti_ledger_postings }o--|| forseti_ledger_accounts : "affects"
    forseti_clearing_batches ||--o{ forseti_ledger_transactions : "settles"

    forseti_ledger_accounts {
        uuid account_id PK
        varchar code
        varchar name
        varchar type
    }
    forseti_ledger_transactions {
        uuid transaction_id PK
        uuid event_id FK
        uuid clearing_batch_id FK
        varchar entry_type
    }
    forseti_ledger_postings {
        uuid posting_id PK
        uuid transaction_id FK
        uuid account_id FK
        varchar direction
        bigint amount
    }
    forseti_settlement_entries {
        uuid entry_id PK
        uuid transaction_id FK
        uuid merchant_id FK
        bigint net_amount
        date payable_date
        varchar status
    }

    %% === SVALINN SCHEMA (Identity & PKI) ===
    svalinn_certificate_log ||--o{ svalinn_revocation_list : "revokes"

    svalinn_certificate_log {
        varchar serial_number PK
        text subject_dn
        timestamp issued_at
        timestamp expires_at
        boolean revoked
    }
    svalinn_revocation_list {
        uuid entry_id PK
        varchar serial_number FK
        varchar revocation_reason
    }

    %% === SINDRI SCHEMA (Infrastructure) ===
    sindri_terraform_locks {
        varchar lock_id PK
        text info
        timestamp created_at
    }
    sindri_leader_lease {
        int lock_id PK
        text holder_id
        text region_scope
        timestamp expires_at
    }

    %% === HEIMDALL SCHEMA (Discovery) ===
    heimdall_topology_map_versions {
        uuid version_id PK
        timestamp generated_at
        varchar s3_path
        varchar content_hash
    }
```

| Porta    | Protocolo  | Origem         | Destino       | Descrição                                               |
| :------- | :--------- | :------------- | :------------ | :------------------------------------------------------ |
| **5433** | TCP (YSQL) | Apps/Sidecars  | `yb-tservers` | **Endpoint Principal de SQL**. Compatível com Postgres. |
| **7100** | TCP (RPC)  | Master/TServer | `yb-masters`  | Consenso RAFT entre Masters e Coordenação.              |
| **9100** | TCP (RPC)  | Master/TServer | `yb-tservers` | Replicação de Dados entre Tablets.                      |
| **7000** | HTTP       | Prometheus     | `yb-masters`  | Métricas e Dashboard UI do Master.                      |
| **9000** | HTTP       | Prometheus     | `yb-tservers` | Métricas e Dashboard UI do TServer.                     |

### 3.3 Storage (PVC)

- **StorageClass:** `local-nvme-provisioner` (Obrigatório). O YugabyteDB exige
  latência de disco < 1ms para performance de commit (WAL).
- **Mount Path:** `/mnt/disk0`.
- **Encryption:** At-Rest encryption habilitada no nível do YugabyteDB (usando
  chaves do Vault).

## 4. Persistência e Schemas (Namespaces)

O Bifrost adota uma estratégia rígida de **Component-Based Schema**, onde cada
sistema possui seu próprio namespace SQL (Schema).

### 4.1 Global Cluster (Database: `bifrost_meta`)

_Local: Stamp-MGMT_ | _RPO: 0 (Multi-AZ)_ | _Owner: Control Plane_

Armazena a topologia, dados mestres e auditoria global.

#### Schema: `yggdrasil` (Core Topology)

Define a estrutura física da rede.

```sql
CREATE TABLE yggdrasil.stamps (
    stamp_id VARCHAR(50) PRIMARY KEY,
    region VARCHAR(50),
    status VARCHAR(20) -- 'ACTIVE', 'DRAINING', 'MAINTENANCE'
);

CREATE TABLE yggdrasil.shards (
    shard_id INT PRIMARY KEY,
    target_stamp_id VARCHAR(50) REFERENCES stamps(stamp_id)
);
```

#### Schema: `vanir` (Master Data)

Define as entidades de negócio (Merchant/Terminal). Fonte da verdade.

```sql
    merchant_id UUID PRIMARY KEY,
    document_number VARCHAR(14) UNIQUE,
    status VARCHAR(20),
    is_sub_acquirer BOOLEAN DEFAULT FALSE,
    currency_code VARCHAR(3) DEFAULT '986'
);

CREATE TABLE vanir.acquirer_configurations (
    config_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES merchants(merchant_id),
    acquirer_name VARCHAR(50),
    credentials_encrypted TEXT -- Cofre de Senhas
);
```

#### Schema: `svalinn` (Identity & Security)

Auditoria de identidade e PKI.

```sql
CREATE TABLE svalinn.certificate_log (
    serial_number VARCHAR(64) PRIMARY KEY,
    subject_dn TEXT,
    issued_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    revoked BOOLEAN
);

CREATE TABLE svalinn.revocation_list (
    entry_id UUID PRIMARY KEY,
    serial_number VARCHAR(64),
    revocation_reason VARCHAR(50)
);
```

#### Schema: `heimdall` (Discovery)

Histórico de versões de mapas de topologia.

```sql
CREATE TABLE heimdall.topology_map_versions (
    version_id UUID PRIMARY KEY,
    generated_at TIMESTAMPTZ,
    s3_path VARCHAR(255), -- Link para MinIO
    content_hash VARCHAR(64)
);
```

#### Schema: `sindri` (Infrastructure)

Estado de provisionamento (Terraform/Crossplane).

```sql
CREATE TABLE sindri.terraform_locks (
    lock_id VARCHAR(255) PRIMARY KEY,
    info TEXT,
    created_at TIMESTAMPTZ
);

CREATE TABLE sindri.sindri_leader_lease (
    lock_id INT PRIMARY KEY, -- Sempre 1
    holder_id TEXT NOT NULL,
    region_scope TEXT NOT NULL,
    acquired_at TIMESTAMPTZ DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    metadata JSONB
);
-- Index para acesso rápido
CREATE INDEX idx_lease_holder ON sindri.sindri_leader_lease(holder_id);
```

### 4.2 Regional Cluster (Database: `bifrost_process`)

_Local: Cada Stamp_ | _RPO: 0 (Multi-AZ)_ | _Owner: Data Plane_

Armazena o volume transacional e cópias de leitura para performance.

#### Schema: `huginn` (Hot Data - Transactional)

_Antigo 'transact'._
O coração transacional. Otimizado para latência e escrita (Append-Only).

> **Decisão Arquitetural:** Separamos este schema do `settlement` para isolar o
> "Caminho Crítico" (Autorização) do "Backoffice" (Financeiro). Queries pesadas
> de relatório NÃO rodam aqui.

```sql
-- Lock de Idempotência (Vital para evitar chargeback por retry)
CREATE TABLE huginn.idempotency_locks (
    key_hash VARCHAR(64) PRIMARY KEY, -- Hash(MerchantID + OrderID)
    created_at TIMESTAMPTZ,
    ttl_seconds INT
) WITH (default_time_to_live = 86400);

-- O Fato Imutável (Event Sourcing)
CREATE TABLE huginn.authorization_events (
    event_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES vanir.merchants(merchant_id), -- FK para Réplica Local
    terminal_id UUID,
    amount_cents BIGINT,
    card_brand VARCHAR(20),
    payment_type VARCHAR(20), -- 'CREDIT', 'DEBIT', 'VOUCHER'
    installments INT DEFAULT 1, -- 1 = À vista. Parcelado sem juros (2-12).
    capture_mode VARCHAR(20), -- 'CONTACT', 'CONTACTLESS', 'MAGSTRIPE', 'ECOMMERCE'
    status VARCHAR(50), -- 'APPROVED', 'DENIED', 'REVERSED'
    response_code VARCHAR(10), -- ISO 8583 DE 39 (e.g., '00', '05', '51')
    authorization_code VARCHAR(20), -- DE 38 (Do Adquirente)
    nsu_acquirer VARCHAR(50), -- DE 37 (RRN/DOC) para Reconciliação
    stan VARCHAR(20), -- DE 11 (System Trace Audit Number)
    processing_code VARCHAR(6), -- DE 3 (e.g., '000000')
    bin_range VARCHAR(8), -- Primeiros 6-8 dígitos (Analytics/Routing)
    card_holder_name VARCHAR(100), -- Mascarado ou Encriptado
    raw_data JSONB, -- Payload completoISO/JSON
    created_at TIMESTAMPTZ DEFAULT NOW()
) PARTITION BY HASH(merchant_id);
```

#### Schema: `forseti` (Finance - Cold Data)

_Antigo 'settlement'._
Dados financeiros calculados assincronamente pelo serviço
**[Forseti](../../Forseti/docs/Forseti.md)**.

> **Por que separado?** O Financeiro precisa de UPDATES (status `PAID`,
> `SCHEDULED`) e agregações que bloqueiam linhas. Ao isolar em outro schema (e
> idealmente outro disco/tablespace), garantimos que o fechamento de caixa nunca
> trave a maquininha.

```sql
-- 1. Rules Engine (Pricing & Fees)
-- Define taxas baseadas em MCC, Bandeira, Tipo de Transação ou até Lojista específico.
CREATE TABLE forseti.fee_profiles (
    profile_id UUID PRIMARY KEY,
    description VARCHAR(100),
    merchant_id UUID, -- Se NULL, aplica-se a todos (Regra Geral)
    mcc_code VARCHAR(4), -- Se especificado, aplica-se a este MCC
    brand_id UUID, -- Se especificado, aplica-se a esta Bandeira
    payment_method VARCHAR(20), -- 'CREDIT', 'DEBIT', 'PIX'

    -- Pricing
    fixed_fee_cents BIGINT DEFAULT 0, -- Taxa fixa por transação (Anti-Fraude, Gateway)
    percentage_rate DECIMAL(7,4), -- 2.5000 = 2.5%
    anticipation_rate DECIMAL(7,4) DEFAULT 0, -- Taxa de antecipação (se houver)

    priority INT DEFAULT 0, -- Para desempate de regras (Lojista > MCC > Geral)
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Clearing & Reconciliation (A Verdade da Bandeira)
-- Arquivos de remessa recebidos das bandeiras (IPM, Base II)
CREATE TABLE forseti.clearing_batches (
    batch_id UUID PRIMARY KEY,
    source_system VARCHAR(50), -- 'VISA_VSS', 'MASTERCARD_GCMS'
    file_name VARCHAR(255),
    processed_at TIMESTAMPTZ,
    status VARCHAR(20), -- 'PENDING', 'PROCESSED', 'ERROR'
    total_amount BIGINT,
    record_count INT
);

-- 3. Double-Entry Ledger (O Coração Contábil)
-- Plano de Contas (Chart of Accounts)
CREATE TABLE forseti.ledger_accounts (
    account_id UUID PRIMARY KEY,
    code VARCHAR(20) UNIQUE, -- '1.1.001'
    name VARCHAR(100), -- 'Accounts Receivable - Visa'
    type VARCHAR(20), -- 'ASSET', 'LIABILITY', 'EQUITY', 'REVENUE', 'EXPENSE'
    description TEXT
);

-- Transações Contábeis (O "Header" do lançamento)
CREATE TABLE forseti.ledger_transactions (
    transaction_id UUID PRIMARY KEY,
    event_id UUID, -- Link com Huginn (Transaction/Chargeback ID)
    clearing_batch_id UUID REFERENCES forseti.clearing_batches(batch_id),
    description VARCHAR(255),
    posted_at TIMESTAMPTZ DEFAULT NOW(),
    entry_type VARCHAR(50) -- 'CAPTURE', 'SETTLEMENT', 'CHARGEBACK', 'FEE'
);

-- Lançamentos (As "Pernas" do lançamento - Débito/Crédito)
CREATE TABLE forseti.ledger_postings (
    posting_id UUID PRIMARY KEY,
    transaction_id UUID REFERENCES forseti.ledger_transactions(transaction_id),
    account_id UUID REFERENCES forseti.ledger_accounts(account_id),
    direction VARCHAR(6), -- 'DEBIT', 'CREDIT'
    amount BIGINT NOT NULL CHECK (amount >= 0) -- Sempre positivo
);

-- 4. Agenda Financeira (Visão Operacional)
-- Projeção simplicada para o Lojista saber "Quanto" e "Quando" vai receber.
-- Alimentada pelos eventos do Ledger.
CREATE TABLE forseti.settlement_entries (
    entry_id UUID PRIMARY KEY,
    transaction_id UUID, -- Link Original
    merchant_id UUID,

    -- Valores
    gross_amount BIGINT, -- Valor da Venda
    mdr_amount BIGINT,   -- Taxa Retida
    net_amount BIGINT,   -- Valor Líquido (Gross - MDR)

    -- Datas
    transaction_date DATE,
    payable_date DATE, -- Data prevista do depósito (D+1, D+30)

    status VARCHAR(20), -- 'SCHEDULED', 'PAID', 'ON_HOLD'
    payment_instruction_id UUID, -- Link com a remessa bancária (quando pago)

    created_at TIMESTAMPTZ DEFAULT NOW()
);
```

#### Schema: `vanir` (Master Data Replica - Read Only)

_Antigo 'catalog'._
Réplica local dos dados mestres.

> **Decisão Arquitetural:** O `vanir` Global é a "Fonte da Verdade", mas ler do
> Global a cada transação seria lento e perigoso (SPOF).
> Usamos **xCluster Replication** ou CDC para manter esta cópia local
> atualizada. O Huginn lê daqui (localhost) com latência < 1ms.

```sql
-- Réplica Read-Only das tabelas Globais
-- Tabelas de Domínio de Pagamentos (Replicadas do Global)
CREATE TABLE vanir.mcc_codes (
    mcc_code VARCHAR(4) PRIMARY KEY, -- ISO 18245
    description VARCHAR(255),
    category_type VARCHAR(50) -- 'Retail', 'Service', 'Airline', etc.
);

-- Merchant Base Table (Inheritance Root)
CREATE TABLE vanir.merchants (
    merchant_id UUID PRIMARY KEY,
    mcc_code VARCHAR(4) REFERENCES vanir.mcc_codes(mcc_code), -- <!-- FIXED: Removed duplicate column -->
    status VARCHAR(20), -- 'ACTIVE', 'SUSPENDED', 'PENDING'
    risk_profile VARCHAR(20), -- 'LOW', 'MEDIUM', 'HIGH'
    is_sub_acquirer BOOLEAN DEFAULT FALSE,
    currency_code VARCHAR(3) DEFAULT '986', -- ISO 4217 (BRL)
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ
);

-- PF Extension (Individual) - KYC Strong Rules
CREATE TABLE vanir.merchants_individual (
    merchant_id UUID PRIMARY KEY REFERENCES vanir.merchants(merchant_id),
    cpf VARCHAR(11) UNIQUE NOT NULL,
    full_name VARCHAR(255) NOT NULL,
    birth_date DATE NOT NULL,
    mother_name VARCHAR(255) -- Critical for KYC
);

-- PJ Extension (Corporate) - KYB Strong Rules
CREATE TABLE vanir.merchants_corporate (
    merchant_id UUID PRIMARY KEY REFERENCES vanir.merchants(merchant_id),
    cnpj VARCHAR(14) UNIQUE NOT NULL,
    trade_name VARCHAR(255), -- Nome Fantasia
    legal_name VARCHAR(255) NOT NULL, -- Razão Social
    foundation_date DATE,
    website VARCHAR(255)
);

-- Normalized Addresses (1:N)
CREATE TABLE vanir.addresses (
    address_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES vanir.merchants(merchant_id),
    type VARCHAR(20), -- 'BILLING', 'SHIPPING', 'LEGAL'
    street VARCHAR(255),
    number VARCHAR(20),
    complement VARCHAR(100),
    neighborhood VARCHAR(100),
    city VARCHAR(100),
    state VARCHAR(2),
    zip_code VARCHAR(8),
    country_code VARCHAR(3) DEFAULT 'BRA'
);

-- Normalized Contacts (1:N)
CREATE TABLE vanir.contacts (
    contact_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES vanir.merchants(merchant_id),
    type VARCHAR(20), -- 'OWNER', 'FINANCIAL', 'TECHNICAL'
    name VARCHAR(255),
    email VARCHAR(255),
    phone VARCHAR(20),
    is_legal_representative BOOLEAN DEFAULT FALSE
);

-- Terminals & Devices (Multi-Device Support)
CREATE TABLE vanir.terminals (
    terminal_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES vanir.merchants(merchant_id),

    -- Device Classification
    type VARCHAR(20) NOT NULL, -- 'SMARTPHONE', 'SMARTPOS', 'DESKTOP', 'SERVER'
    platform VARCHAR(20), -- 'ANDROID', 'IOS', 'WINDOWS', 'LINUX', 'PROPRIETARY'
    model VARCHAR(100), -- ex: 'iPhone 13', 'Pax A930'

    -- Hardware Identity (Hashed for Privacy/LGPD if Personal)
    hardware_id_hash VARCHAR(64), -- SHA-256 of IMEI/MAC/UUID
    serial_number VARCHAR(100), -- Manufacturer Serial (Visible on Sticker)

    -- Network & Location
    last_ip_address INET,
    last_location GEOGRAPHY(POINT), -- PostGIS Support

    -- Flexible Metadata (OS Version, App Version, Battery Level)
    metadata JSONB,

    status VARCHAR(20), -- 'ACTIVE', 'BLOCKED', 'PENDING_SETUP'
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ
);

CREATE TABLE vanir.products (...);

-- Tabelas de Domínio de Pagamentos (Replicadas do Global)
CREATE TABLE vanir.card_brands (
    brand_id UUID PRIMARY KEY,
    name VARCHAR(50), -- 'Visa', 'Mastercard', 'Elo'
    logo_url VARCHAR(255)
);

CREATE TABLE vanir.card_bins (
    bin_range_start VARCHAR(20) PRIMARY KEY,
    bin_range_end VARCHAR(20),
    brand_id UUID REFERENCES vanir.card_brands(brand_id),
    type VARCHAR(20), -- 'CREDIT', 'DEBIT', 'PREPAID'
    issuer_code VARCHAR(50), -- Código do Banco Emissor
    country_code VARCHAR(3) -- ISO 3166
);

-- Tabela de AIDs (Application Identifiers) - "O Cérebro do Chip"
-- Baseado em EMV Book 3 & 4 / ABECS (Biblioteca Compartilhada)
CREATE TABLE vanir.emv_aids (
    aid VARCHAR(32) PRIMARY KEY, -- Hex String (e.g., 'A0000000031010')
    label VARCHAR(50), -- 'Visa Credit'
    application_version_number VARCHAR(10), -- Tag 9F08

    -- Risk Management & Action Codes (Contact - 5 Bytes Hex)
    tac_default VARCHAR(10), -- O que fazer se o terminal estiver offline e não conseguir online
    tac_denial VARCHAR(10),  -- O que rejeita imediatamente
    tac_online VARCHAR(10),  -- O que força ir online

    -- Risk Management & Action Codes (Contactless - 5 Bytes Hex)
    cless_tac_default VARCHAR(10),
    cless_tac_denial VARCHAR(10),
    cless_tac_online VARCHAR(10),

    -- Offline Data Auth & Limits (Contact)
    floor_limit BIGINT, -- Valor máximo em centavos para aprovação 100% offline
    threshold_value BIGINT, -- Valor para disparar seleção randômica
    max_target_percentage INT, -- % máxima de seleção randômica

    -- Limits (Contactless)
    cless_floor_limit BIGINT, -- Teto para aprovação Offline no Tap
    cless_cvm_limit BIGINT,   -- Teto para "Sem Senha" (No PIN)
    cless_transaction_limit BIGINT, -- Valor Máximo permitido para Tap (acima disso = Insert Card)

    -- Terminal Configuration
    ddol VARCHAR(255), -- Dynamic Data Object List (Dados pedidos ao terminal para o criptograma)
    tdol VARCHAR(255), -- Transaction Certificate Data Object List

    -- Capabilities Flags
    allow_online_pin BOOLEAN DEFAULT TRUE,
    allow_offline_pin BOOLEAN DEFAULT TRUE,
    allow_contactless BOOLEAN DEFAULT TRUE,

    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Dicionário Central de Tags EMV (Hybrid Approach: DB Metadata + Code Parsing)
-- Permite identificar tags proprietárias e validar formatos sem redeploy.
CREATE TABLE vanir.emv_tags (
    tag VARCHAR(8) PRIMARY KEY, -- Hex String (e.g., '9F02', '5F20')
    name VARCHAR(100) NOT NULL, -- Human Readable Name (e.g., 'Amount, Authorised')
    description TEXT,
    format VARCHAR(20), -- 'BINARY', 'BCD', 'ASCII', 'UTF8'
    source VARCHAR(20), -- 'EMV', 'VISA', 'MASTERCARD', 'PROPRIETARY'
    min_length INT, -- Para validação
    max_length INT,
    is_constructed BOOLEAN DEFAULT FALSE, -- Se é uma tag composta (contém outras tags)
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Tabela de Chaves Públicas de CA (Certification Authority)
-- Necessário para validar autenticidade do cartão offline (SDA/DDA/CDA)
CREATE TABLE vanir.emv_capks (
    rid VARCHAR(10), -- Registered Application Provider ID (e.g., 'A000000003')
    key_index VARCHAR(2), -- Hex Index (e.g., '01', 'F2')

    -- RSA Key Components
    modulus TEXT, -- O "monstro" de até 248 bytes (1984 bits), Hex String.
    exponent VARCHAR(10), -- Geralmente '03' ou '010001' (65537)
    checksum VARCHAR(64), -- SHA-1 Checksum da chave (Integridade)

    -- Metadata
    expiry_date DATE NOT NULL,
    hash_algorithm INT, -- 1=SHA1
    public_key_algorithm INT, -- 1=RSA

    PRIMARY KEY (rid, key_index)
);
```

#### Schema: `brokkr` (Operations & Scaling)

Logs de operações de auto-scaling para auditoria de custos.

```sql
CREATE TABLE brokkr.scaling_history (
    event_id UUID PRIMARY KEY,
    component VARCHAR(50), -- e.g., 'huginn-shard-01'
    action VARCHAR(20),    -- 'SCALE_UP', 'SCALE_DOWN'
    reason TEXT,
    timestamp TIMESTAMPTZ
);
```

## 5. Resiliência e Continuidade

- **Falha de Nó:** O cluster se cura automaticamente (Self-healing) em < 3
  minutos. Tablets são movidos para nós saudáveis.
- **Falha de AZ:** O cluster continua operando com 2 AZs (RPO=0, RTO < 3s para
  reeleição de RAFT).
- **Maintenance Windows:** Rolling Upgrades (um nó por vez) permitem atualização
  de versão do DB sem downtime perceptível.

## 6. Observabilidade

Exporta métricas via `/prometheus-metrics`.

| Métrica                       | Crítica? | Alerta (Threshold) | Ação                                              |
| :---------------------------- | :------- | :----------------- | :------------------------------------------------ |
| `yb_tserver_heartbeat_lag_ms` | SIM      | > 100ms            | Verificar Rede e CPU. Risco de partição.          |
| `transaction_conflicts`       | SIM      | > 1% Requests      | Revisar lógica de aplicação (Hot Rows).           |
| `rocksdb_number_db_seek`      | NÃO      | Spike > 500%       | Ausência de Índice (Full Scan). Adicionar índice. |
| `average_disk_latency`        | SIM      | > 5ms              | Disco lento/saturado. Substituir nó ou escalar.   |

## 7. Dependências Explícitas

- **NTP (Chrony):** Relógio sincronizado entre nós é CRÍTICO. Max drift < 500ms.
- **DNS (CoreDNS):** Resolução de nomes `yb-masters.bifrost-data.svc` deve ser
  ultra-rápida.
- **Kernel Tunings:** `ulimit -n 64000`, `swappiness=0`, `THP=always`.

## 8. Governança e Operação

- **Backup:** Snapshots distribuídos (`yb-admin create_snapshot`) enviados para
  MinIO Global a cada 6 horas.
- **Restore:** Point-in-Time Recovery (PITR) habilitado com retenção de 24h (WAL
  Logs).
- **Acesso:**
  - **App:** Usuário `app_user` com mTLS obrigatório.
  - **Dev:** Acesso apenas via `kubectl exec` ou bastão com auditoria, nunca
    porta exposta.
