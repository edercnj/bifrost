---
service: vanir
version: v5.0
runtime: Java 21 / Quarkus 3.x
location: Stamp-MGMT
domain: Control Plane
---

# Vanir — Control Plane / Master Data

## Objetivo

Hub Global de Master Data, Placement e Topologia. Fonte única de verdade para dados cadastrais, regras de alocação e catálogo de Stamps/Cells. Publica eventos no Kafka Global para manter o ecossistema sincronizado.

## Responsabilidades

- CRUD de entidades de domínio: Merchants, Stores, Terminals, Devices, Products, Activation Policies.
- Placement Rules — decide Home Stamp com base em regras de negócio + capacidade (consulta [Sindri](sindri.md)).
- Catálogo de Topologia — mapa de Stamps, Cells e sua relação com Merchants.
- Publicação de eventos de domínio no Kafka Global.
- Gestão do ciclo de vida de entidades (state machine: Pending → Active → Suspended → Closed).
- Fonte de verdade consultada por [Heimdall](heimdall.md) (topologia), [Svalinn](svalinn.md) (validação de Merchant na ativação de dispositivo), e [Muninn](muninn.md) (tabelas EMV para inicialização de terminais).
- Gestão de tabelas EMV: AIDs, CAPKs e BINs — distribuídas ao terminal (Muninn) e cacheadas pelo [Huginn](huginn.md) no cache compartilhado (Dragonfly L2) para derivação de brand e validação de produto.

## Stack Tecnológico

| Componente     | Tecnologia                                  | Detalhes                                                       |
| :------------- | :------------------------------------------ | :------------------------------------------------------------- |
| **Runtime**    | Java 21 / Quarkus 3.x                       | Serviço REST stateless.                                        |
| **Banco**      | PostgreSQL Global (HA via streaming replication) no Stamp-MGMT | Fonte de verdade. Schemas: merchants, devices, topology, etc.  |
| **Mensageria** | Kafka Global (KRaft)                         | Publica eventos: `MerchantCreated`, `CellUp`, `HomeAssigned`, `MasterDataChanged`. Topics: `bifrost.masterdata.*`, `bifrost.topology.*`. |
| **Kafka Fallback** | Tabela `kafka_fallback` (PG Global)      | Buffer local se Kafka indisponível. Drainer automático reprocessa ao reconectar.  |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Kafka publish + Fallback:** após escrita no PG Global, Vanir publica no Kafka. Se Kafka falhar, `kafka_fallback` no PG Global garante zero perda. Drainer automático reprocessa ao reconectar.
- **Fonte de verdade:** Vanir é a origem dos dados cadastrais e de topologia. Heimdall/Huginn consomem dados derivados via cache.
- **State Machine:** entidades seguem máquinas de estado explícitas (Pending → Active → Suspended → Closed).

### State Machine de Entidades

```mermaid
stateDiagram-v2
    [*] --> Pending: Onboard Requested
    Pending --> Active: Approved (KYC/KYB)
    Pending --> Rejected: Failed Check

    Active --> Suspended: Fraud/Risk Alert
    Active --> Closed: Offboard Requested

    Suspended --> Active: Manual Reactivation
    Suspended --> Closed: Permanent Ban

    Closed --> [*]
```

---

## Configuração Operacional (Merchant/Device)

Além dos dados cadastrais, o Vanir distribui parâmetros operacionais para o ecossistema. Estes campos fazem parte do contexto do merchant/device e são consumidos pelo [Muninn](muninn.md) (SDK) e pelo [Huginn](huginn.md) (gateway).

| Campo | Tipo | Default | Consumidor | Descrição |
| :--- | :--- | :--- | :--- | :--- |
| `sdk_timeout_seconds` | INTEGER | 35 | [Muninn](muninn.md#timeout-do-sdk) | Tempo máximo que o SDK aguarda resposta do Huginn. Deve respeitar a cadeia de timeouts: Socket (T) < Context Deadline (T+2s) < SDK Timeout (T+5s). Ver [Huginn — Timeout Cascade](huginn.md#31-timeouts--circuit-breakers) |
| `max_installments` | INTEGER | 12 | [Huginn](huginn.md) | Número máximo de parcelas permitido para o merchant |
| `max_amount` | BIGINT | — | [Huginn](huginn.md) | Valor máximo por transação (centavos). Se não configurado, usa limite global |
| `is_payment_facilitator` | BOOLEAN | false | [Huginn](huginn.md) | Se o merchant opera como sub-adquirente/facilitador |
| `default_acquirer` | VARCHAR(20) | — | [Huginn](huginn.md) | Rota default quando nenhuma Routing Rule casar |

> Alterações nestes campos geram evento `MerchantUpdated` no Kafka Global, consumido pelo [Huginn](huginn.md) para invalidação do cache L2 (Dragonfly).

---

## Tabelas EMV (AID, CAPK, BIN)

O Vanir é o **source of truth** para as tabelas EMV usadas na inicialização de terminais (via [Muninn](muninn.md#carga-de-tabelas-emv-inicialização-do-terminal)) e na validação de transações pelo [Huginn](huginn.md) (tabela de BINs cacheada no Dragonfly L2).

### Tabela de AIDs (Application Identifiers)

Cada AID define uma aplicação de pagamento que o terminal suporta. O terminal e o cartão negociam qual AID utilizar durante o Application Selection (ver [Muninn — Fluxo EMV](muninn.md#fluxo-de-leitura-emv-chip_emv)).

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `aid` | HEX (5-16 bytes) | Application Identifier = RID (5 bytes, identifica a bandeira) + PIX (identifica o produto) |
| `application_label` | VARCHAR(16) | Nome visível da aplicação (`"VISA CREDIT"`, `"MASTERCARD"`, `"ELO DEBITO"`) |
| `application_preferred_name` | VARCHAR(16) | Nome preferencial (idioma local) |
| `terminal_floor_limit` | BIGINT | Valor mínimo para ir online (centavos). Abaixo disso, chip pode aprovar offline |
| `tac_denial` | HEX (5 bytes) | Terminal Action Code — Denial. Bits que forçam recusa offline |
| `tac_online` | HEX (5 bytes) | Terminal Action Code — Online. Bits que forçam ida ao online |
| `tac_default` | HEX (5 bytes) | Terminal Action Code — Default. Bits aplicados quando terminal não consegue ir online |
| `target_percentage` | INTEGER (0-99) | Percentual para random transaction selection (transações offline aleatórias) |
| `max_target_percentage` | INTEGER (0-99) | Máximo para random selection |
| `threshold_value` | BIGINT | Valor limite para random selection (centavos) |
| `partial_aid_selection` | BOOLEAN | Se true, suporta seleção parcial de AID (recomendado pelas bandeiras) |
| `contactless_floor_limit` | BIGINT | Floor limit específico para contactless (centavos) |
| `contactless_cvm_limit` | BIGINT | Acima deste valor, contactless exige CVM (PIN/assinatura) |
| `contactless_transaction_limit` | BIGINT | Valor máximo permitido para contactless (centavos) |

Tipicamente **6–12 AIDs** por terminal: VISA crédito (`A0000000031010`), VISA débito (`A0000000032010`), Mastercard crédito (`A0000000041010`), Mastercard débito/Maestro (`A0000000043060`), ELO crédito (`A00000000401`), ELO débito (`A00000000402`), AMEX (`A000000025010801`), etc.

### Tabela de CAPKs (Certificate Authority Public Keys)

CAPKs são as chaves públicas das Certificate Authorities (CAs) de cada bandeira. O terminal usa estas chaves para verificar a cadeia de certificados do cartão durante Offline Data Authentication (SDA/DDA/CDA).

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `rid` | HEX (5 bytes) | Registered Application Provider Identifier (`A000000003`=VISA, `A000000004`=Mastercard, `A000000004`=ELO) |
| `index` | HEX (1 byte) | Índice da CAPK. O cartão indica qual CAPK usar via tag 8F (CA Public Key Index) |
| `modulus` | HEX (var, 128-256 bytes) | Módulo da chave pública RSA |
| `exponent` | HEX (1 ou 3 bytes) | Expoente RSA: `03` (mais comum) ou `010001` |
| `hash` | HEX (20 bytes) | SHA-1 hash da chave concatenada para validação de integridade |
| `expiration_date` | DATE | Data de expiração da CAPK. Terminal deve rejeitar CAPKs expiradas |
| `hash_algorithm` | ENUM | `SHA1` (padrão EMVCo) |
| `pk_algorithm` | ENUM | `RSA` |

Tipicamente **20–30+ CAPKs** por terminal (múltiplas chaves por bandeira, cada uma com índice diferente).

### Tabela de BINs (Bank Identification Numbers)

A tabela de BINs mapeia os primeiros dígitos do cartão (BIN range) para a bandeira, tipo de produto e capacidades. Consumida por:
- **[Huginn](huginn.md)** — `huginn-protocol-module` consulta a tabela via cache compartilhado (Dragonfly L2) para derivar `brand`, validar `product_type` (endpoint vs BIN) e resolver capacidades para roteamento.
- **[Muninn](muninn.md)** — SDK armazena localmente para seleção de produto em BINs `MULTIPLE` (crédito + débito).

| Campo | Tipo | Descrição |
| :--- | :--- | :--- |
| `bin_range_start` | VARCHAR(8) | Início do range de BIN (ex: `40000000`) |
| `bin_range_end` | VARCHAR(8) | Fim do range de BIN (ex: `49999999`) |
| `brand` | ENUM | VISA, MASTERCARD, ELO, AMEX, HIPERCARD |
| `product_type` | ENUM | `CREDIT`, `DEBIT`, `PREPAID`, `VOUCHER`, `MULTIPLE` (débito+crédito) |
| `issuer_id` | VARCHAR(11) | Identificador do emissor (BIN do emissor ou código proprietário) |
| `issuer_name` | VARCHAR(30) | Nome do emissor (para display e métricas) |
| `emv_supported` | BOOLEAN | Se o BIN suporta chip EMV |
| `contactless_supported` | BOOLEAN | Se o BIN suporta contactless |
| `international` | BOOLEAN | Se o BIN é internacional |
| `country_code` | VARCHAR(3) | País do emissor (ISO 3166) |

### APIs de Tabelas EMV

| Endpoint | Método | Descrição |
| :--- | :--- | :--- |
| `/api/v1/tables/version` | GET | Retorna hashes das tabelas atuais (`aids_hash`, `capks_hash`, `bins_hash`) para verificação de atualização |
| `/api/v1/tables/aids` | GET | Lista completa de AIDs configurados |
| `/api/v1/tables/capks` | GET | Lista completa de CAPKs |
| `/api/v1/tables/bins` | GET | Lista completa de BIN ranges |
| `/api/v1/tables/aids` | POST/PUT | Gestão de AIDs (criação/atualização) |
| `/api/v1/tables/capks` | POST/PUT | Gestão de CAPKs (criação/atualização) |
| `/api/v1/tables/bins` | POST/PUT | Gestão de BIN ranges (criação/atualização) |

> **Nota:** Alterações nas tabelas EMV geram evento `MasterDataChanged` no Kafka Global. O [Huginn](huginn.md) consome este evento para invalidar o cache L2 da tabela de BINs. O [Muninn](muninn.md) verifica versões periodicamente via `GET /api/v1/tables/version`.

---

## Interfaces

### Expõe (REST/JSON)

**Master Data:**

| Endpoint                                         | Método   | Descrição                           |
| :----------------------------------------------- | :------- | :---------------------------------- |
| `/api/v1/merchants`                              | POST/GET | CRUD de Merchants                   |
| `/api/v1/merchants/{id}`                          | PUT/GET  | Gestão de Merchant individual       |
| `/api/v1/devices`                                 | POST/GET | CRUD de Devices                     |
| `/api/v1/topology/stamps`                         | GET      | Catálogo de Stamps                  |
| `/api/v1/topology/merchants/{id}/placement`       | GET      | Regra de placement do Merchant      |

**Tabelas EMV (ver seção acima):**

| Endpoint                                         | Método        | Descrição                           |
| :----------------------------------------------- | :------------ | :---------------------------------- |
| `/api/v1/tables/version`                         | GET           | Hashes das tabelas para versionamento |
| `/api/v1/tables/aids`                            | GET/POST/PUT  | Gestão de AIDs                      |
| `/api/v1/tables/capks`                           | GET/POST/PUT  | Gestão de CAPKs                     |
| `/api/v1/tables/bins`                            | GET/POST/PUT  | Gestão de BIN ranges                |

### Publica Eventos (Kafka Global)

`MerchantCreated`, `MerchantUpdated`, `MerchantSuspended`, `DeviceActivated`, `CellUp`, `CellDown`, `HomeAssigned`, `MasterDataChanged`.

### Consome (Requires)

| Origem | Interface            | Propósito                              |
| :----- | :------------------- | :------------------------------------- |
| [Sindri](sindri.md) | API REST             | Consulta capacidade para Placement     |

## Consistência

- **No Stamp-MGMT:** consistência forte (escrita direto no PostgreSQL Global).
- **Nos Stamps regionais:** consistência eventual (segundos) via Kafka.
- **Topologia:** controlada por eventos de placement. [Huginn](huginn.md) invalida cache L2 ao receber `MasterDataChanged` via Kafka.

## Dependências

### Hard (Obrigatórias)

- PostgreSQL Global
- Kafka Global

### Soft (Degradáveis)

- [Sindri](sindri.md) (consulta capacidade para Placement)

## Localização

**Stamp-MGMT** (Nível 2 — Control Plane Global).
