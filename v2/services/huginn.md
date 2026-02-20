---
service: huginn
version: v5.0
runtime: Java 21 / Quarkus 3.x
location: Cell (Stamps Regionais)
domain: Transactional
---

# Huginn — Gateway de Pagamentos

## Objetivo

Huginn é o gateway transacional da plataforma. Recebe transações de pagamento, resolve o protocolo EMV, roteia para a adquirente correta e retorna a resposta. Stateless por design, com cache L1 in-process e buffer SiP para contingência. Não faz liquidação — opera exclusivamente como gateway.

## Responsabilidades

- Processamento de transações: authorize (por produto: credit, debit, voucher), capture, cancel, refund.
- Módulo de protocolo EMV/BIN/CAPK (`huginn-protocol-module`) — resolve tabelas EMV, valida BIN ranges, gerencia CAPK. Deriva `brand` e `product_type` a partir da tabela de BINs (sem necessidade de envio no payload).
- Routing Rules Engine — seleção de adquirente e validação de negócio via regras declarativas JSON (assinadas pelo [Svalinn](svalinn.md)).
- Cache L1 in-process (Caffeine) com invalidação via eventos Kafka (`MasterDataChanged`) — cachea contexto de merchant/device e regras de roteamento.
- Stand-in Processing (SiP) — buffer em PVC local criptografado para contingência.
- Conexão direta com adquirentes via ISO 8583 / TCP.
- Registro de transações em tabela append-only (`payment_events`) para auditoria. Publicação no Kafka Global para centralização (com fallback local se Kafka indisponível).

## Stack Tecnológico

| Componente           | Tecnologia                       | Detalhes                                                                           |
| :------------------- | :------------------------------- | :--------------------------------------------------------------------------------- |
| **Runtime**          | Java 21 / Quarkus 3.x            | Stateless. Deployment como `huginn-core` dentro de cada Cell.                      |
| **Banco**            | PostgreSQL 16+ (por Cell)        | Instância dedicada gerenciada por CloudNativePG. Tabela `payment_events`.          |
| **Cache L1**         | Caffeine (in-process)            | `max-size: 10000`, `ttl: 30s`. Hot set only (~10-15MB/pod). Invalidado por `MasterDataChanged` via Kafka. |
| **Cache L2**         | Dragonfly (RESP, por Stamp)      | 1 instância compartilhada por Stamp. Cache puro LRU. Proteção de DB contra thundering herd.  |
| **Mensageria**       | Kafka Global (KRaft)             | Publica transações para centralização. Consome eventos de Master Data para invalidação de cache. |
| **Kafka Fallback**   | Tabela `kafka_fallback` (PG Cell) | Buffer local quando Kafka indisponível. Drainer automático reprocessa ao reconectar.          |
| **Protocolo legado** | ISO 8583 (1987) / TCP            | Comunicação com adquirentes (Cielo, Rede, Stone, etc.).                            |
| **SiP buffer**       | PVC local criptografado          | Buffer de contingência em disco. Detalhes de criptografia e sizing na modelagem do Huginn. |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Append-Only Log:** transações registradas em `payment_events` (somente INSERT). Auditoria e rastreabilidade garantidas por RBAC + `idempotency_key`.
- **Locality-Aware:** processamento na região do Home Stamp do Merchant. Sem transações síncronas intercontinentais.
- **Survival Unit:** opera isoladamente com dependências mínimas (PG local + cache).
- **Circuit Breaker:** entre Huginn e conectores ISO8583 (timeouts rígidos) e entre Huginn e PostgreSQL local (ativa SiP quando aberto).
- **Kafka publish + Fallback:** após INSERT no PG, Huginn publica no Kafka Global. Se Kafka falhar, persiste na tabela `kafka_fallback` (PG Cell local). Drainer automático (`@Scheduled`) drena `kafka_fallback` quando Kafka retorna — mesmo padrão mental do SiP (buffer local + drenagem).

---

## Transaction State Machine

Cada transação segue uma máquina de estados explícita. Transições inválidas são rejeitadas pelo domain layer (código Java) antes de qualquer persistência.

```mermaid
stateDiagram-v2
    [*] --> PENDING: authorize recebido

    PENDING --> AUTHORIZED: adquirente aprovou
    PENDING --> DECLINED: adquirente recusou / regra bloqueou
    PENDING --> TIMEOUT: context deadline excedido (15s)

    AUTHORIZED --> CAPTURED: capture solicitado
    AUTHORIZED --> CANCELLED: cancel solicitado (void pré-captura)
    AUTHORIZED --> REVERSED: reversal solicitado (0400 Void)

    CAPTURED --> REFUNDED: refund solicitado (pós-captura)

    DECLINED --> [*]
    TIMEOUT --> [*]
    CANCELLED --> [*]
    REVERSED --> [*]
    CAPTURED --> [*]
    REFUNDED --> [*]
```

**Estados:**

| Estado | Descrição | Terminal? |
| :--- | :--- | :--- |
| `PENDING` | Authorize recebido, aguardando resposta da adquirente | Não |
| `AUTHORIZED` | Adquirente aprovou. Aguardando capture | Não |
| `CAPTURED` | Valor reservado. Elegível para refund | Sim |
| `DECLINED` | Adquirente recusou ou regra de negócio bloqueou | Sim |
| `TIMEOUT` | Context deadline excedido (15s). SDK pode retentar com mesma `idempotency_key` | Sim |
| `CANCELLED` | Void pré-captura. Autorização cancelada | Sim |
| `REVERSED` | Reversal executado (0400 Void pós-autorização) | Sim |
| `REFUNDED` | Estorno pós-captura emitido | Sim |

**Transições válidas:**

| De → Para | Operação | Condição |
| :--- | :--- | :--- |
| PENDING → AUTHORIZED | authorize | Adquirente retorna `response_code: 00` |
| PENDING → DECLINED | authorize | Adquirente retorna código de recusa, ou regra de validação bloqueia |
| PENDING → TIMEOUT | authorize | Context deadline de 15s excedido |
| AUTHORIZED → CAPTURED | capture | `idempotency_key` da autorização original |
| AUTHORIZED → CANCELLED | cancel | Void pré-captura |
| AUTHORIZED → REVERSED | reverse | 0400 Void (inclui blind reversal cross-cell) |
| CAPTURED → REFUNDED | refund | Valor ≤ valor capturado |

> **Nota:** Não existe estado `SETTLED`. Liquidação não é responsabilidade do Huginn (gateway puro).

---

## Timeout & Context Deadline Policy

| Timeout | Valor | Escopo | Comportamento |
| :--- | :--- | :--- | :--- |
| **Context Deadline** | 15s | Negócio (end-to-end) | Retorna 504 ao SDK. Transação registrada como `TIMEOUT`. SDK pode retentar com mesma `idempotency_key` |
| **Socket Timeout** | 30s | Adquirente (ISO8583/TCP) | Conector fecha conexão. Resposta tardia descartada (reconciliação batch D+1) |
| **Circuit Breaker Threshold** | 3 falhas consecutivas | Huginn ↔ PostgreSQL | Ativa SiP mode |
| **Circuit Breaker Half-Open** | 10s | Huginn ↔ PostgreSQL | Probe de health para tentar fechar o circuito |
| **Cache L1 TTL** | 30s | Caffeine (in-process) | Já documentado em Stack Tecnológico |
| **Cache L2 TTL** | 3600s | Dragonfly (por Stamp) | Já documentado em Stack Tecnológico |

> **Respostas tardias de adquirentes** (após context deadline) não são tratadas inline pelo Huginn. Reconciliação batch externa (D+1) resolve discrepâncias adquirente vs Bifrost. O SDK retenta com `idempotency_key`, garantindo exactly-once. Risco residual < 0.01%, tratado operacionalmente.

---

## Routing Rules Engine

Huginn decide para qual adquirente enviar cada transação usando regras declarativas JSON, avaliadas em runtime.

### Tipos de Regras

| Tipo | Propósito | Exemplo |
| :--- | :--- | :--- |
| **ROUTING** | Seleção de adquirente | `card.brand == VISA && amount > 10000 → CIELO` |
| **VALIDATION** | Bloqueio por regra de negócio | `amount > max_limit → BLOCK`, `bin IN restricted_list → BLOCK` |

### Formato da Regra

```json
{
  "rule_id": "route-visa-high-value",
  "version": "1.0.0",
  "type": "ROUTING",
  "priority": 100,
  "conditions": [
    { "field": "card.brand", "operator": "EQUALS", "value": "VISA" },
    { "field": "transaction.amount", "operator": "GREATER_THAN", "value": 10000 }
  ],
  "actions": [
    { "type": "SET_ACQUIRER", "value": "CIELO" }
  ],
  "signature": "<ES256 assinado pelo Svalinn>"
}
```

### Pipeline de Avaliação

1. **Carregamento:** regras cacheadas no L1 (Caffeine), invalidadas via Kafka `MasterDataChanged`.
2. **Verificação de assinatura:** ES256 ([Svalinn](svalinn.md)). Regra com assinatura inválida é rejeitada.
3. **Avaliação:** JSON → AST in-memory (Java nativo). Determinístico, sem sandbox (sem execução de código arbitrário).
4. **Prioridade:** regras ordenadas por `priority` (menor = maior prioridade). Primeira match vence.
5. **Fallback:** se nenhuma regra de ROUTING casar, usa rota default do merchant (configurada no [Vanir](vanir.md)).

### Origem e Publicação

- **Source of truth:** [Vanir](vanir.md) (master data) armazena regras.
- **Assinatura:** [Svalinn](svalinn.md) assina após validação (ES256).
- **Distribuição:** publicadas via Kafka (`bifrost.masterdata.changes`), consumidas pelo Huginn para invalidação de cache.

---

## Validação de Request

### Schema (automático via Quarkus/OpenAPI)

| Campo | Tipo | Obrigatório | Validação |
| :--- | :--- | :--- | :--- |
| `merchant_id` | VARCHAR(36) | Sim | UUID format |
| `device_id` | VARCHAR(36) | Sim | UUID format |
| `idempotency_key` | VARCHAR(64) | Sim | Único por merchant |
| `amount` | BIGINT | Sim | > 0 (centavos). Para transit `TAP_IN` com autorização diferida, pode ser 0 |
| `currency` | VARCHAR(3) | Sim | ISO-4217 (BRL, USD, etc.) |
| `card_data` | OBJECT | Sim | Ver seção CardData abaixo |
| `card_data.input_mode` | ENUM | Sim | `CHIP_EMV`, `CONTACTLESS_EMV`, `MAGNETIC_STRIPE`, `TYPED`, `FALLBACK_MAGNETIC` |
| `card_data.pan_token` | VARCHAR(64) | Sim | Token do cartão (nunca PAN real) |
| `terminal_info` | OBJECT | Sim | Ver seção TerminalInfo abaixo |
| `installments` | OBJECT | Não | Apenas em `/credit/authorize`. Ver seção Installments |
| `payment_facilitator` | OBJECT | Não | Obrigatório se merchant é facilitador. Ver seção PaymentFacilitator |
| `transit` | OBJECT | Não | Obrigatório se MCC 4111/4112. Ver seção Transit |

> **Campos derivados (não enviados no request):**
> - `brand` — derivado da tabela de BINs (via `pan_token` detokenizado → BIN range) ou da tag 84 (AID) no `emv_data`. O `huginn-protocol-module` resolve em cache L1.
> - `product` — implícito no endpoint chamado (`/credit/`, `/debit/`, `/voucher/`). Para BINs do tipo `MULTIPLE` (suportam crédito + débito), o SDK (Muninn) apresenta a tela de seleção ao portador e chama o endpoint correto.
> - `product_type` — validado contra a tabela de BINs. Se o endpoint é `/credit/authorize` mas o BIN é puramente débito, retorna 400 `PRODUCT_MISMATCH`.

### Negócio (código — domain layer)

| Validação | Fonte de Dados | Resposta se Falhar |
| :--- | :--- | :--- |
| Merchant ativo | Cache L1/L2 → PG | 400 `MERCHANT_INACTIVE` |
| Device provisionado e vinculado ao merchant | Cache L1/L2 → PG | 400 `DEVICE_NOT_FOUND` |
| Brand derivada (BIN/AID) habilitada para o merchant | Routing Rules (VALIDATION) + BIN table | 400 `BRAND_NOT_ALLOWED` |
| Product (endpoint) compatível com BIN `product_type` | BIN table (Cache L1) | 400 `PRODUCT_MISMATCH` |
| Amount ≤ limite configurado (por merchant ou global) | Routing Rules (VALIDATION) | 400 `AMOUNT_EXCEEDS_LIMIT` |
| mTLS cert binding: `merchant_id` no certificado == `merchant_id` no payload | Certificado X.509 | 401 `CERT_MISMATCH` |
| Idempotency: request duplicado | Dragonfly L2 → PG | 200 (retorna resposta cacheada) |
| BIN range válido e habilitado | Cache L1 (tabela BIN) | 400 `BIN_NOT_FOUND` |
| InputMode compatível com capabilities do terminal | `terminal_info.physical_characteristics` | 400 `INPUT_MODE_NOT_SUPPORTED` |
| EMV data presente quando input_mode = CHIP_EMV ou CONTACTLESS_EMV | Payload | 400 `EMV_DATA_REQUIRED` |
| PaymentFacilitator completo se merchant é facilitador | Cache L1 (merchant config) | 400 `FACILITATOR_DATA_REQUIRED` |
| Installments presente apenas em `/credit/authorize` | Endpoint + Payload | 400 `INSTALLMENT_NOT_ALLOWED` |

---

## Modos de Entrada (InputMode) e Fluxo de Leitura

Cada transação chega ao Huginn com um `input_mode` que determina quais campos são obrigatórios e como os dados foram capturados no terminal.

### Modos Suportados

| Modo | Campos Obrigatórios | DE22 (ISO8583) | Descrição |
| :--- | :--- | :--- | :--- |
| `CHIP_EMV` | `emv_data`, `pin_block` (se CVM=online PIN), `pan_sequence_number` | 051 | Chip contact. Terminal executa fluxo EMV completo |
| `CONTACTLESS_EMV` | `emv_data`, opcionalmente `pin_block` | 071 | Tap contactless. Kernel qVSDC/MChip/ExpressPay |
| `MAGNETIC_STRIPE` | `track2_equivalent`, `service_code` | 021 | Swipe de tarja magnética |
| `TYPED` | `pan_token`, `expiration_date`, `security_code_status` | 012 | Digitação manual (cartão não presente ou fallback) |
| `FALLBACK_MAGNETIC` | `track2_equivalent`, `service_code` | 801 | Fallback de chip para tarja (chip falhou na leitura) |

### Fluxo de Leitura EMV (CHIP_EMV)

```mermaid
sequenceDiagram
    participant T as Terminal/PinPad
    participant C as Chip Card
    participant H as Huginn
    participant A as Adquirente

    T->>C: SELECT AID (Application Selection)
    C-->>T: AID selecionado + FCI
    T->>C: GET PROCESSING OPTIONS (GPO)
    C-->>T: AIP + AFL (Application Interchange Profile + File Locator)
    T->>C: READ RECORD (lê dados do cartão)
    C-->>T: PAN, Expiry, Track2Eq, CVM List
    Note over T: Offline Data Authentication (SDA/DDA/CDA)
    Note over T: Cardholder Verification (PIN/Signature/NoCVM)
    T->>C: GENERATE AC (1st) — solicita ARQC para ir online
    C-->>T: ARQC + EMV Tags (9F26, 9F27, 9F10, 9F36, etc.)
    T->>H: POST /api/v1/authorize (payload com emv_data TLV)
    H->>A: ISO8583 0100 (DE55 = EMV TLV)
    A-->>H: ISO8583 0110 (DE38, DE39, tag 91, 8A, 71, 72)
    H-->>T: Response JSON (com emv_response)
    T->>C: EXTERNAL AUTHENTICATE (tag 91 — ARPC)
    T->>C: ISSUER SCRIPTS (tags 71, 72 se presentes)
    T->>C: GENERATE AC (2nd) — TC (aprovado) ou AAC (recusado)
    C-->>T: TC ou AAC
```

### Fluxo de Leitura Contactless (CONTACTLESS_EMV)

O fluxo contactless é uma versão simplificada do EMV contact:
1. **Tap:** terminal detecta cartão no campo NFC
2. **Kernel Selection:** baseado no AID, seleciona kernel apropriado (qVSDC para Visa, MChip para Mastercard, ExpressPay para Amex)
3. **Application Selection + GPO + Read Records** — tudo em uma única interação rápida
4. **Generate AC:** chip gera ARQC/TC/AAC
5. **Dados empacotados:** terminal monta TLV com tags EMV reduzidas
6. **Envio ao Huginn:** mesmo fluxo REST

> **Nota:** Em transações contactless de baixo valor (abaixo do floor limit da bandeira), o chip pode gerar TC diretamente (offline approval) sem ir online. O Huginn deve tratar ambos os cenários.

---

## Dados EMV — Tags Obrigatórias

O campo `card_data.emv_data` contém uma string hexadecimal TLV (Tag-Length-Value) com os dados do chip. Este campo é mapeado diretamente para o DE55 (ICC System Related Data) na mensagem ISO8583.

### Tags de Request (Terminal → Huginn → Adquirente)

| Tag | Nome | Len (bytes) | Descrição | Origem |
| :--- | :--- | :--- | :--- | :--- |
| 9F26 | Application Cryptogram | 8 | ARQC/TC/AAC gerado pelo chip | Card |
| 9F27 | Cryptogram Information Data | 1 | Tipo do criptograma: `80`=ARQC (go online), `40`=TC (offline approved), `00`=AAC (offline declined) | Card |
| 9F10 | Issuer Application Data | var | CVR (Card Verification Results) + dados proprietários do emissor | Card |
| 9F37 | Unpredictable Number | 4 | Número aleatório gerado pelo terminal (anti-replay) | Terminal |
| 9F36 | Application Transaction Counter (ATC) | 2 | Contador incremental de transações do chip | Card |
| 9F33 | Terminal Capabilities | 3 | Bitmap de capacidades: byte 1 (card data input), byte 2 (CVM), byte 3 (security) | Terminal |
| 9F34 | CVM Results | 3 | Resultado da verificação: byte 1 (método), byte 2 (condição), byte 3 (resultado) | Terminal |
| 9F35 | Terminal Type | 1 | `22`=attended POS, `23`=unattended, `14`=e-commerce | Terminal |
| 9F1A | Terminal Country Code | 2 | Código do país ISO 3166 numérico (`0076`=Brasil) | Terminal |
| 5F2A | Transaction Currency Code | 2 | Código da moeda ISO 4217 numérico (`0986`=BRL) | Terminal |
| 9A | Transaction Date | 3 | Data YYMMDD | Terminal |
| 9C | Transaction Type | 1 | `00`=purchase, `01`=cash advance, `09`=purchase with cashback, `20`=refund | Terminal |
| 9F02 | Amount, Authorized | 6 | Valor autorizado em centavos (BCD) | Terminal |
| 9F03 | Amount, Other | 6 | Cashback ou valor adicional (BCD). `000000000000` se não aplicável | Terminal |
| 82 | Application Interchange Profile (AIP) | 2 | Capacidades da aplicação do cartão (SDA, DDA, CDA, CVM) | Card |
| 84 | Dedicated File Name (AID) | 5-16 | Application Identifier selecionado (ex: `A0000000031010` = Visa Credit) | Card |
| 95 | Terminal Verification Results (TVR) | 5 | Bitmap de 40 bits com resultado de cada verificação do terminal | Terminal |
| 9B | Transaction Status Information (TSI) | 2 | Quais etapas do processamento EMV foram executadas | Terminal |
| 5F34 | PAN Sequence Number | 1 | Diferenciador de cartões com mesmo PAN | Card |

### Tags de Resposta (Adquirente → Huginn → Terminal)

O Huginn recebe estas tags na resposta ISO8583 e as repassa ao terminal no campo `emv_response`:

| Tag | Nome | Descrição |
| :--- | :--- | :--- |
| 91 | Issuer Authentication Data | ARPC (Authorization Response Cryptogram) + dados de autenticação do emissor. Terminal usa para EXTERNAL AUTHENTICATE |
| 8A | Authorization Response Code | Código de resposta (`00`=aprovado, `05`=recusado, `Z3`=unable to go online). Terminal usa no 2nd Generate AC |
| 71 | Issuer Script Template 1 | Scripts do emissor executados ANTES do 2nd Generate AC (ex: atualizar PIN offline, bloquear aplicação) |
| 72 | Issuer Script Template 2 | Scripts do emissor executados DEPOIS do 2nd Generate AC (ex: atualizar contadores internos) |
| 89 | Authorization Code | Código de autorização alfanumérico (6 chars) |

> **Segurança:** O `emv_data` é tratado como opaco pelo Huginn — ele é empacotado no DE55 do ISO8583 sem parsing. O `huginn-protocol-module` faz parsing apenas para extrair `brand` (tag 84) e `ATC` (tag 9F36) para métricas e roteamento. Dados sensíveis nunca são logados.

---

## Carga de Tabelas EMV (Table Loading / Inicialização)

Antes de processar transações EMV, o terminal precisa ser inicializado com 3 conjuntos de tabelas. Este processo é chamado de **carga de tabelas** ou **inicialização do terminal**. As tabelas são gerenciadas pelo [Vanir](vanir.md) (Control Plane / Master Data) e distribuídas ao terminal sob demanda.

### Tabela de AIDs (Application Identifiers)

Cada AID define uma aplicação de pagamento que o terminal suporta. O terminal e o cartão negociam qual AID utilizar durante o Application Selection.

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

A tabela de BINs mapeia os primeiros dígitos do cartão (BIN range) para a bandeira, tipo de produto e capacidades. O `huginn-protocol-module` usa esta tabela como **source of truth** para:
- **Derivar `brand`** a partir do BIN (campo não enviado no request — Huginn resolve internamente)
- **Validar `product`** — o endpoint chamado (`/credit/`, `/debit/`, `/voucher/`) deve ser compatível com o `product_type` do BIN. Ex: BIN puramente débito + `/credit/authorize` → 400 `PRODUCT_MISMATCH`
- Determinar capacidades do BIN (EMV, contactless, internacional) para roteamento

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

### Fluxo de Carga de Tabelas

```mermaid
sequenceDiagram
    participant T as Terminal
    participant V as Vanir (Control Plane)
    participant PP as PinPad (Biblioteca Compartilhada)

    T->>V: GET /api/v1/tables/version
    V-->>T: { aids_hash, capks_hash, bins_hash }
    Note over T: Compara hashes locais vs remotos
    alt Tabelas desatualizadas
        T->>V: GET /api/v1/tables/aids
        V-->>T: Lista completa de AIDs
        T->>V: GET /api/v1/tables/capks
        V-->>T: Lista completa de CAPKs
        T->>V: GET /api/v1/tables/bins
        V-->>T: Lista completa de BINs
        T->>PP: PP_DownloadTables(aids, capks)
        PP-->>T: OK — tabelas carregadas
    end
    Note over T: Terminal pronto para transações EMV
```

**APIs de tabelas (no [Vanir](vanir.md), não no Huginn):**

| Endpoint | Método | Descrição |
| :--- | :--- | :--- |
| `/api/v1/tables/version` | GET | Retorna hashes das tabelas atuais (para verificação de atualização) |
| `/api/v1/tables/aids` | GET | Lista completa de AIDs configurados |
| `/api/v1/tables/capks` | GET | Lista completa de CAPKs |
| `/api/v1/tables/bins` | GET | Lista completa de BIN ranges |

> **Nota:** O Huginn não gerencia tabelas diretamente — isso é responsabilidade do Vanir. Porém, o `huginn-protocol-module` mantém uma cópia da tabela de BINs no cache L1 (Caffeine) para resolução rápida de brand e validação de BIN no momento da autorização. Invalidação via Kafka `MasterDataChanged`.

---

## Dados do Cartão (CardData)

O objeto `card_data` contém todos os dados do instrumento de pagamento. Os campos obrigatórios variam conforme o `input_mode`.

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `input_mode` | ENUM | Sim | Modo de captura: `CHIP_EMV`, `CONTACTLESS_EMV`, `MAGNETIC_STRIPE`, `TYPED`, `FALLBACK_MAGNETIC` |
| `pan_token` | VARCHAR(64) | Sim | Token do cartão. Nunca PAN real. Gerado pelo [Svalinn](svalinn.md) ou vault externo |
| `expiration_date` | VARCHAR(4) | Sim (typed/mag) | Formato MMYY |
| `pan_sequence_number` | VARCHAR(3) | Condicional | Diferencia cartões com mesmo PAN (tag EMV 5F34). Obrigatório em CHIP_EMV |
| `service_code` | VARCHAR(3) | Condicional | 3 dígitos do Service Code (tarja magnética). Obrigatório em MAGNETIC_STRIPE e FALLBACK_MAGNETIC |
| `track2_equivalent` | VARCHAR(37) | Condicional | Track 2 data tokenizada. Obrigatório em MAGNETIC_STRIPE e FALLBACK_MAGNETIC |
| `emv_data` | HEX STRING | Condicional | TLV hex string com dados EMV. Obrigatório em CHIP_EMV e CONTACTLESS_EMV. Mapeado para DE55 |
| `pin_block` | OBJECT | Condicional | Bloco de PIN criptografado. Obrigatório quando `authentication_method` = `ONLINE_PIN` |
| `security_code_status` | ENUM | Condicional | `PROVIDED`, `UNREADABLE`, `NOT_PRESENT`. Obrigatório em TYPED |

### Sub-objeto `pin_block`

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `encrypted_pin_block` | HEX STRING (16 chars) | Sim | PIN criptografado conforme ISO 9564 (Format 0 ou Format 4) |
| `encryption_type` | ENUM | Sim | `DUKPT_3DES` (legado), `DUKPT_AES` (preferencial) |
| `ksn` | HEX STRING (20 chars) | Sim | Key Serial Number — identifica a chave derivada DUKPT usada na criptografia |

> **Segurança:** O `pin_block` é transmitido criptografado end-to-end. O Huginn repassa ao conector ISO8583 sem decrypt (o decrypt acontece no HSM da adquirente). O KSN permite à adquirente derivar a chave de sessão e recuperar o PIN.

---

## Informações do Terminal (TerminalInfo)

O objeto `terminal_info` identifica o dispositivo de captura e suas capacidades.

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `terminal_id` | VARCHAR(8) | Sim | Identificador lógico do terminal (TID). Registrado no [Vanir](vanir.md). Mapeado para DE41 |
| `serial_number` | VARCHAR(20) | Sim | Número de série físico do PinPad |
| `physical_characteristics` | ENUM | Sim | Capacidades do hardware do terminal |
| `authentication_method` | ENUM | Sim | Resultado de CVM: `NO_PASSWORD`, `ONLINE_PIN`, `OFFLINE_PIN` |
| `return_data_info` | VARCHAR(256) | Não | Retorno de `PP_GetInfo()` da biblioteca compartilhada (informações do firmware, versão) |

**Valores de `physical_characteristics`:**

| Valor | Descrição |
| :--- | :--- |
| `PINPAD_CHIP` | PinPad com leitor de chip |
| `PINPAD_CHIP_SAM` | PinPad com chip + módulo SAM |
| `PINPAD_CHIP_CONTACTLESS` | PinPad com chip + contactless (NFC) |
| `PINPAD_CHIP_SAM_CONTACTLESS` | PinPad com chip + SAM + contactless |
| `MPOS_CHIP` | mPOS com leitor de chip |
| `MPOS_CHIP_CONTACTLESS` | mPOS com chip + contactless |

---

## Facilitador de Pagamento / Sub-Adquirente (PaymentFacilitator)

Quando o merchant opera como facilitador de pagamento (sub-adquirente), campos adicionais são **obrigatórios por regulamentação** das bandeiras (Visa, Mastercard) e do Banco Central do Brasil. A ausência desses campos resulta em multas aplicadas pela bandeira.

| Campo | Tipo | Obrigatório | Descrição | ISO8583 Mapping |
| :--- | :--- | :--- | :--- | :--- |
| `facilitator_id` | VARCHAR(11) | Sim | CNPJ do facilitador (registrado na bandeira via adquirente) | DE48-SE26 (MC) / DE63 (Visa) |
| `sub_merchant.id` | VARCHAR(15) | Sim | ID único do sub-merchant (atribuído pelo facilitador) | DE48-SE33 (MC) / DE63 (Visa) |
| `sub_merchant.name` | VARCHAR(22) | Sim | Nome do sub-merchant (visível na fatura do portador) | DE43 |
| `sub_merchant.mcc` | VARCHAR(4) | Sim | MCC do sub-merchant (ISO 18245). Ex: `5411`=supermercado, `5812`=restaurante | DE18 |
| `sub_merchant.address` | VARCHAR(48) | Sim | Endereço do sub-merchant | DE43 |
| `sub_merchant.city` | VARCHAR(13) | Sim | Cidade | DE43 |
| `sub_merchant.state` | VARCHAR(2) | Sim | UF (ex: `SP`, `RJ`) | DE43 |
| `sub_merchant.country_code` | VARCHAR(3) | Sim | Código do país ISO 3166 (`076`=Brasil) | DE43 |
| `sub_merchant.postal_code` | VARCHAR(9) | Sim | CEP (ex: `01310-100`) | DE43 |
| `sub_merchant.phone` | VARCHAR(13) | Não | Telefone do sub-merchant | — |
| `sub_merchant.tax_id` | VARCHAR(14) | Sim | CNPJ/CPF do sub-merchant (obrigatório BACEN — Circular 3.886) | DE48 |
| `soft_descriptor` | VARCHAR(13) | Sim | Texto que aparece na fatura do portador. Obrigatório para facilitadores | DE43 |

**Regras de negócio:**
- Se o merchant está cadastrado como facilitador no [Vanir](vanir.md), o campo `payment_facilitator` é **obrigatório** em toda transação. Huginn valida isso na etapa de negócio.
- O Huginn mapeia estes campos nos Data Elements ISO8583 específicos de cada bandeira. O formato varia: Mastercard usa DE48 com subelementos (SE26, SE33), Visa usa DE63.
- `soft_descriptor` é truncado a 13 caracteres e concatenado com o nome do facilitador no DE43.

---

## Parcelas (Installments)

O objeto `installments` detalha o parcelamento da transação. **Aceito apenas no endpoint `/api/v1/credit/authorize`** — débito e voucher não parcelam. Se enviado em outros endpoints, retorna 400 `INSTALLMENT_NOT_ALLOWED`.

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `quantity` | INTEGER | Não (default=1) | Número de parcelas (1–99). `1` = à vista |
| `type` | ENUM | Condicional | Tipo de parcelamento. Obrigatório se `quantity` > 1 |
| `first_amount` | BIGINT | Não | Valor da primeira parcela (centavos). Se omitido, `amount / quantity` (arredondamento na primeira) |
| `interest` | ENUM | Condicional | Se o parcelamento tem juros. Obrigatório se `quantity` > 1 |

**Valores de `type`:**

| Valor | Descrição | DE3 (ISO8583) |
| :--- | :--- | :--- |
| `NO_INSTALLMENT` | Transação à vista | `003000` (crédito à vista) |
| `MERCHANT_INSTALLMENT` | Parcelado lojista (sem juros para o portador, lojista assume) | `003800` (parcelado lojista) |
| `ISSUER_INSTALLMENT` | Parcelado emissor/ADM (juros do emissor ao portador) | `003900` (parcelado emissor) |

**Valores de `interest`:**

| Valor | Descrição |
| :--- | :--- |
| `WITHOUT_INTEREST` | Sem juros para o portador. Lojista recebe valor descontado |
| `WITH_INTEREST` | Com juros. Portador paga valor total + juros |

**Regras de negócio:**
- Parcelamento só é aceito em `/api/v1/credit/authorize`. O endpoint de débito e voucher rejeita o campo.
- Quantidade máxima de parcelas é configurável por merchant (no [Vanir](vanir.md)). Default global: 12.
- Valor mínimo por parcela é configurável por merchant. Default global: R$ 5,00 (500 centavos).

---

## Transações de Transporte (Transit)

Campos específicos para transações de transporte público (MCC 4111 — Transporte Urbano, MCC 4112 — Ferroviário). Transações de transporte seguem regras especiais definidas pelas bandeiras (Visa Transit Solution, Mastercard Transit).

| Campo | Tipo | Obrigatório | Descrição |
| :--- | :--- | :--- | :--- |
| `transportation_mode` | ENUM | Sim | `BUS`, `METRO`, `RAIL`, `FERRY`, `TRAM`, `PARKING`, `TOLL` |
| `transaction_type` | ENUM | Sim | Tipo de transação de transporte (ver tabela abaixo) |
| `deferred_authorization` | BOOLEAN | Não (default=false) | Se true, autorização diferida — valor nominal no tap, valor real calculado depois |
| `aggregation_id` | VARCHAR(36) | Condicional | ID do período de agregação. Obrigatório se `transaction_type` = `AGGREGATED` |
| `debt_recovery_original_id` | VARCHAR(36) | Condicional | Referência à transação original que gerou dívida. Obrigatório se `transaction_type` = `DEBT_RECOVERY` |
| `route_id` | VARCHAR(20) | Não | Identificador da rota/linha (ex: `"Linha 4 - Amarela"`) |

**Tipos de transação transit:**

| Valor | Descrição | Regras |
| :--- | :--- | :--- |
| `TAP_IN` | Entrada no sistema de transporte (tap no validador) | Autorização diferida com valor nominal (ex: R$ 0.00 ou tarifa fixa). Contactless obrigatório |
| `TAP_OUT` | Saída do sistema (quando há cobrança por distância) | Complementa TAP_IN. Valor final calculado pela distância |
| `AGGREGATED` | Valor agregado do período de viagem | Soma de múltiplos taps. Mastercard PAYG ou Visa MTT. Usa ODA (Offline Data Authentication) |
| `DEBT_RECOVERY` | Cobrança de dívida pendente | Quando portador retorna ao validador com débito de viagem anterior não cobrado |
| `FULL_FARE` | Tarifa completa em único tap | Transação normal com valor cheio (sem agregação) |

**Regras de negócio transit:**
- Contactless obrigatório (terminais de transporte são não-atendidos — sem PIN, sem assinatura).
- Autorização diferida: valor nominal no momento do tap (flag no DE60 do ISO8583). Valor real cobrado via `AGGREGATED` ou `TAP_OUT`.
- Debt recovery: tentativa de cobrança quando o portador faz novo tap com dívida pendente. Se falhar, operador de transporte acumula a dívida para próximo tap.
- ODA (Offline Data Authentication) é mandatória para transações agregadas em Mastercard.
- `aggregation_id` vincula múltiplos taps a um único período de cobrança.

---

## Idempotency

### Contrato

- **Header:** `X-Bifrost-Idempotency-Key` (obrigatório em todas as operações)
- **Formato:** UUIDv4 ou string opaca, até 64 caracteres
- **Escopo:** chave única por `merchant_id` (mesmo key de merchants diferentes = transações diferentes)

### Comportamento

| Cenário | Ação |
| :--- | :--- |
| Primeira request | Processa normalmente. Cachea resultado no Dragonfly L2 |
| Request duplicada (key já existe no cache) | Retorna resposta cacheada (200 com body original). Sem reprocessamento |
| Request duplicada (cache miss, key existe no PG) | PG UNIQUE constraint previne INSERT. Consulta registro existente e retorna |

### Storage

| Camada | Chave | TTL | Propósito |
| :--- | :--- | :--- | :--- |
| Dragonfly L2 | `idem:{merchant_id}:{idempotency_key}` | 24h | Fast path — evita hit no PG para duplicatas recentes |
| PostgreSQL | `idempotency_key` UNIQUE constraint | Permanente (append-only) | Garantia final — previne duplicata mesmo após cache expirar |

---

## Retry Logic & Failover (Huginn → Adquirente)

Retries acontecem entre Huginn e os conectores ISO8583. O SDK (Muninn) não faz retry automático — retenta apenas em caso de failover de Cell.

| Tipo de Erro | Retries | Backoff | Ação |
| :--- | :--- | :--- | :--- |
| 5xx / Timeout da adquirente | 2 | Exponencial + jitter | No 3º falha: failover para rota alternativa (se configurada nas Routing Rules) |
| 4xx / Erro lógico (recusa) | 0 | — | Fail fast. Retorna `DECLINED` ao SDK |
| Circuit Breaker aberto | 0 | — | Fail fast. Retorna 502 ao SDK |

**Backoff:** `2^attempt + random(0..500ms)`. Attempt 1: ~1s, Attempt 2: ~2s.

**Failover de rota:** se a Routing Rules Engine tiver rota alternativa configurada (`fallback_acquirer`), Huginn tenta a segunda rota após esgotar retries da primeira. Limitado a 1 failover (evita cascata).

---

## Rate Limiting & Backpressure

| Limite | Escopo | Mecanismo | Valor Default |
| :--- | :--- | :--- | :--- |
| TPS por Cell | Infraestrutura | Ingress Controller + K8s HPA | Configurável por Stamp |
| RPS por Merchant | Negócio | Token bucket (Caffeine in-process) | Configurável por merchant (Vanir) |
| Max body size | Segurança | Quarkus config (`quarkus.http.limits.max-body-size`) | 64KB |

**Resposta:** `429 Too Many Requests` com header `Retry-After: <seconds>`.

**Backpressure do SiP:** quando SiP buffer atinge 90% de capacidade, Huginn retorna `503 Service Unavailable` (fail fast). Não aceita novas transações em SiP até buffer drenar abaixo de 70%.

---

## Modelo de Dados

```sql
CREATE TABLE payment_events (
    id BIGSERIAL PRIMARY KEY,
    operation VARCHAR(20) NOT NULL,            -- authorize, capture, cancel, refund, reverse
    status VARCHAR(20) NOT NULL
        CHECK (status IN ('PENDING','AUTHORIZED','CAPTURED','DECLINED','TIMEOUT','CANCELLED','REVERSED','REFUNDED')),
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    merchant_id VARCHAR(36) NOT NULL,
    device_id VARCHAR(36) NOT NULL,
    stamp_id VARCHAR(36) NOT NULL,
    amount BIGINT NOT NULL,                    -- valor em centavos
    currency VARCHAR(3) NOT NULL,              -- ISO 4217 (BRL, USD)

    -- Dados do produto e cartão (derivados, não enviados no request)
    product VARCHAR(10) NOT NULL,              -- credit, debit, voucher (derivado do endpoint chamado)
    input_mode VARCHAR(20) NOT NULL,           -- CHIP_EMV, CONTACTLESS_EMV, MAGNETIC_STRIPE, TYPED, FALLBACK_MAGNETIC
    brand VARCHAR(20) NOT NULL,                -- VISA, MASTERCARD, ELO, AMEX, HIPERCARD (derivado da tabela BIN / tag 84 AID)
    pan_token VARCHAR(64) NOT NULL,            -- Token do cartão (nunca PAN)

    -- Parcelas
    installments_qty INTEGER DEFAULT 1,        -- número de parcelas
    installments_type VARCHAR(20),             -- MERCHANT_INSTALLMENT, ISSUER_INSTALLMENT, NO_INSTALLMENT

    -- Resposta da adquirente
    authorization_code VARCHAR(6),             -- código de autorização (DE38)
    nsu_acquirer VARCHAR(20),                  -- NSU da adquirente
    nsu_terminal VARCHAR(20),                  -- STAN do terminal (DE11)
    acquirer_id VARCHAR(20),                   -- identificador da adquirente roteada
    response_code VARCHAR(2),                  -- código de resposta ISO8583 (DE39)

    -- Facilitador de pagamento
    is_payment_facilitator BOOLEAN DEFAULT FALSE,
    facilitator_id VARCHAR(14),                -- CNPJ do facilitador
    sub_merchant_id VARCHAR(15),               -- ID do sub-merchant

    -- Transporte
    transit_type VARCHAR(20),                  -- NULL se não é transporte

    -- Dados complementares (JSONB para flexibilidade)
    acquirer_response JSONB,                   -- resposta completa da adquirente (inclui EMV response tags)
    request_metadata JSONB,                    -- terminal info, EMV data hash, routing info (sem dados sensíveis)

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Índices para consultas frequentes
CREATE INDEX idx_payment_events_merchant ON payment_events (merchant_id, created_at DESC);
CREATE INDEX idx_payment_events_status ON payment_events (status) WHERE status IN ('PENDING', 'AUTHORIZED');
CREATE INDEX idx_payment_events_facilitator ON payment_events (facilitator_id, sub_merchant_id) WHERE is_payment_facilitator = TRUE;

-- RBAC: role 'huginn_writer' tem apenas INSERT. Nenhuma role tem UPDATE/DELETE.
```

### Fluxo de Escrita

```mermaid
flowchart TD
    subgraph Transaction ["Fluxo Transacional"]
        direction TB
        Huginn[Huginn Gateway] -->|1. INSERT append-only| PG[(PostgreSQL Cell)]
        Huginn -->|2. Kafka.publish| Kafka[(Kafka Global)]
        Huginn -->|2b. Se Kafka falha| Fallback[(kafka_fallback PG Cell)]
        Huginn -->|3. Cache contexto| L1[Caffeine L1 In-Process ~10MB/pod]
        Huginn -->|4. Cache miss L1| DF[(Dragonfly L2 por Stamp)]
    end

    subgraph Centralization ["Centralização Async"]
        direction TB
        Kafka -.->|Consumer| ReportingDB[(PG Reporting Stamp-MGMT)]
        Fallback -.->|Drainer @Scheduled| Kafka
    end
```

---

## Mapeamento ISO8583 (API REST ↔ ISO8583)

O conector ISO8583 do Huginn converte os campos da API REST para Data Elements da mensagem ISO8583:1987. Esta tabela serve como referência de implementação.

### Message Type Indicators (MTI)

| Operação Bifrost | MTI Request | MTI Response | Descrição |
| :--- | :--- | :--- | :--- |
| authorize | 0100 | 0110 | Authorization request/response |
| capture | 0200 | 0210 | Financial transaction request/response |
| cancel (void) | 0200 | 0210 | Financial com processing code de cancelamento |
| refund | 0200 | 0210 | Financial com processing code de estorno |
| reverse | 0400 | 0410 | Reversal request/response |

### Mapeamento de Data Elements

| API REST (Bifrost) | DE | Nome ISO8583 | Formato | Notas |
| :--- | :--- | :--- | :--- | :--- |
| `card_data.pan_token` (detokenizado) | 2 | Primary Account Number | LLVAR n..19 | Detokenizado apenas no conector ISO8583 (nunca em log/PG) |
| (gerado pelo conector) | 3 | Processing Code | n 6 | `003000`=crédito à vista, `003800`=parcelado lojista, `003900`=parcelado emissor, `200000`=refund |
| `amount` | 4 | Transaction Amount | n 12 | Centavos → formato ISO (12 dígitos, leading zeros). Ex: 15000 → `000000015000` |
| (gerado) | 7 | Transmission Date/Time | n 10 | MMDDHHmmss (UTC) |
| (gerado — STAN) | 11 | Systems Trace Audit Number | n 6 | Sequencial por conector. Usado como `nsu_terminal` |
| (gerado) | 12 | Time, Local Transaction | n 6 | HHmmss |
| (gerado) | 13 | Date, Local Transaction | n 4 | MMDD |
| `card_data.expiration_date` | 14 | Date, Expiration | n 4 | YYMM |
| `card_data.input_mode` | 22 | Point of Service Entry Mode | n 3 | `051`=chip, `071`=contactless, `021`=mag, `012`=typed, `801`=fallback |
| `card_data.pan_sequence_number` | 23 | Card Sequence Number | n 3 | Tag EMV 5F34 |
| `terminal_info.authentication_method` | 26 | POS PIN Capture Code | n 2 | `04`=4 dígitos, `06`=6 dígitos, `12`=12 dígitos |
| `card_data.track2_equivalent` | 35 | Track 2 Data | LLVAR z..37 | Detokenizado no conector |
| (gerado — RRN) | 37 | Retrieval Reference Number | an 12 | Referência de recuperação |
| (resposta) | 38 | Authorization ID Response | an 6 | → `authorization_code` |
| (resposta) | 39 | Response Code | an 2 | → `response_code`. `00`=aprovado, `05`=recusado, `51`=saldo insuficiente |
| `terminal_info.terminal_id` | 41 | Card Acceptor Terminal ID | ans 8 | TID de 8 caracteres |
| `merchant_id` | 42 | Card Acceptor ID Code | ans 15 | Código do merchant na adquirente |
| `sub_merchant.*` / merchant data | 43 | Card Acceptor Name/Location | ans 40 | Nome + cidade + estado + país (formatação conforme adquirente) |
| `payment_facilitator.*` | 48 | Additional Data (Private) | LLLVAR | Subfields variam por bandeira: SE26 (PF ID MC), SE33 (sub-merchant MC) |
| `currency` | 49 | Currency Code, Transaction | n 3 | ISO 4217 numérico: `986`=BRL, `840`=USD |
| `card_data.pin_block.encrypted_pin_block` | 52 | PIN Data | b 8 | 8 bytes criptografados (DUKPT 3DES ou AES) |
| `card_data.emv_data` | 55 | ICC System Related Data | LLLVAR | TLV hex string com todas as tags EMV |
| `payment_facilitator.*` (Visa) | 62/63 | Private Data | LLLVAR | Dados de facilitador (formato Visa) |

> **Segurança:** O detokenização do PAN (DE2) e Track2 (DE35) acontece **exclusivamente** dentro do conector ISO8583, que opera em ambiente PCI DSS. O PAN nunca é exposto em logs, cache, ou na tabela `payment_events`.

---

## Stand-in Processing (SiP)

### Ativação

Quando circuit breaker do PostgreSQL local abre (3 falhas consecutivas):

1. Huginn ativa modo SiP, persiste eventos em PVC local criptografado.
2. Continua respondendo conforme política (aprovar/recusar conservadoramente).
3. Formato: arquivo append-only com registros delimitados, cada um com `idempotency_key`.

### State Machine do SiP

```mermaid
stateDiagram-v2
    [*] --> HEALTHY

    HEALTHY --> DEGRADED: db_error_count > 3 (circuit breaker abre)
    DEGRADED --> DRAINING: health probe retorna success
    DRAINING --> HEALTHY: fila do buffer vazia
    DRAINING --> DEGRADED: DB falha novamente durante drenagem
```

### Parâmetros de Drenagem

| Parâmetro | Valor | Justificativa |
| :--- | :--- | :--- |
| **Drain rate** | 10 req/s | Protege DB de shock após recovery |
| **Batch size** | 50 registros | Controle de memória |
| **CPU threshold** | 70% | Pausa drenagem se CPU alta — prioriza tráfego live |

Drenagem (circuit breaker half-open → closed):

1. Scheduler interno lê PVC sequencialmente, em batches de 50.
2. Cada evento é reenviado com `idempotency_key` original (rate-limited a 10 req/s).
3. INSERT duplicado ignorado via conflict clause.
4. Se CPU > 70%, drenagem pausa automaticamente (yield para tráfego live).
5. Métricas emitidas: `huginn_sip_drain_events_total`, `huginn_sip_drain_duration_seconds`.

### Regras do SiP

| Regra                   | Descrição                                                                         |
| :---------------------- | :-------------------------------------------------------------------------------- |
| Transações em SiP       | Apenas `authorize` com valor ≤ limite configurado (limita risco financeiro)       |
| Encriptação do buffer   | PVC criptografado at-rest (requisito PCI-DSS). Detalhes na modelagem do Huginn.   |
| Drenagem                | Idempotency-based: `idempotency_key` garante exactly-once na reconciliação        |
| Backpressure            | Buffer > 90% → rejeita novas transações (503). Retoma abaixo de 70%              |

---

## Blind Reversal (Cross-Cell Failover)

Quando o [Muninn](muninn.md) SDK faz failover de Cell-01 (indisponível) para Cell-02, Cell-02 pode executar um estorno "cego" — sem consultar o banco da Cell-01 (que está offline).

### Fluxo

1. SDK envia transação para Cell-01 → não recebe resposta (timeout ou conexão recusada).
2. SDK faz failover para Cell-02 com: `POST /api/v1/reverse` + header `x-failover-origin: cell-01`.
3. Payload: `idempotency_key` + `merchant_id` da transação original.
4. Cell-02 valida assinatura do request (mTLS — merchant_id no certificado).
5. Cell-02 envia 0400 Void à adquirente via conector ISO8583.
6. Resultado registrado como `REVERSED` no PG da Cell-02.
7. Evento publicado no Kafka para reconciliação: `bifrost.transactions.<stamp>.cell-02.reversal`.

### Regras

| Regra | Descrição |
| :--- | :--- |
| Validação | `merchant_id` do certificado mTLS deve coincidir com `merchant_id` do payload |
| Idempotency | Mesma `idempotency_key` da transação original — previne reversal duplicado |
| Escopo | Apenas `authorize` (não se aplica a capture/refund) |
| Reconciliação | Evento no Kafka permite ao Stamp-MGMT cruzar com dados da Cell-01 quando ela retornar |

---

## Interfaces

### Expõe (REST/JSON)

**Autorização por produto:**

| Endpoint                         | Método | Descrição                      | SLO Latência (p95) | SLO Disponibilidade |
| :------------------------------- | :----- | :----------------------------- | :------------------ | :------------------ |
| `/api/v1/credit/authorize`       | POST   | Autorização de crédito (aceita `installments`) | < 150ms | 99.95%           |
| `/api/v1/debit/authorize`        | POST   | Autorização de débito          | < 150ms             | 99.95%              |
| `/api/v1/voucher/authorize`      | POST   | Autorização de voucher/benefício | < 150ms           | 99.95%              |

**Operações pós-autorização (produto já conhecido pela transação original):**

| Endpoint                | Método | Descrição                      | SLO Latência (p95) | SLO Disponibilidade |
| :---------------------- | :----- | :----------------------------- | :------------------ | :------------------ |
| `/api/v1/capture`       | POST   | Captura de transação           | < 150ms             | 99.95%              |
| `/api/v1/cancel`        | POST   | Cancelamento (void pré-captura) | < 150ms             | 99.95%              |
| `/api/v1/refund`        | POST   | Estorno (pós-captura)          | < 150ms             | 99.95%              |
| `/api/v1/reverse`       | POST   | Blind reversal (cross-cell failover) | < 150ms       | 99.95%              |
| `/admin/audit/events`   | GET    | Consulta de auditoria on-demand | < 500ms             | 99.9%               |

> **Por que endpoints separados por produto?**
> - **Observabilidade nativa:** métricas por path são automáticas (`rate(http_requests_total{path="/api/v1/credit/authorize"})`). Taxa de aprovação crédito vs débito sem parsear body.
> - **Rate limiting granular:** token bucket por path no Ingress/Quarkus. Limites diferentes para crédito vs débito sem lógica custom.
> - **Validação simplificada:** o handler de `/credit/authorize` sabe que `installments` é válido; `/debit/authorize` rejeita `installments` sem lógica condicional.
> - **Contratos OpenAPI distintos:** cada endpoint tem schema próprio — credit aceita `installments`, debit e voucher não. Sem `oneOf` complexos.
> - **Routing Rules Engine:** pode usar path como condição direta.
>
> Capture, cancel, refund e reverse são genéricos porque operam sobre uma transação já existente (o `product` já está registrado no `payment_events`). O blind reversal não precisa de produto (envia 0400 Void diretamente).

**Headers obrigatórios:**

| Header | Formato | Descrição |
| :--- | :--- | :--- |
| `X-Bifrost-Idempotency-Key` | UUIDv4 ou string até 64 chars | Garantia de exactly-once |
| `x-failover-origin` | `cell-<id>` | Apenas em `/api/v1/reverse` — indica Cell de origem |

**Exemplo 1 — `POST /api/v1/credit/authorize` (CHIP_EMV com parcelas):**

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "device_id": "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
  "idempotency_key": "7c9e6679-7425-40de-944b-e07fc1f90ae7",
  "amount": 15000,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_abc123def456",
    "expiration_date": "1228",
    "pan_sequence_number": "01",
    "emv_data": "9F2608A1B2C3D4E5F678...9F2701809F100706011203A00000...",
    "pin_block": {
      "encrypted_pin_block": "A1B2C3D4E5F6A7B8",
      "encryption_type": "DUKPT_3DES",
      "ksn": "FFFF9876543210E00001"
    }
  },
  "terminal_info": {
    "terminal_id": "BIF00001",
    "serial_number": "SN123456789",
    "physical_characteristics": "PINPAD_CHIP_SAM_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  },
  "installments": {
    "quantity": 3,
    "type": "MERCHANT_INSTALLMENT",
    "interest": "WITHOUT_INTEREST"
  }
}
```

> `brand` não está no payload — será derivada pelo `huginn-protocol-module` via BIN table (pan_token → BIN → VISA) e confirmada pela tag 84 do `emv_data`.

**Exemplo 2 — `POST /api/v1/credit/authorize` (TYPED sem EMV):**

```json
{
  "merchant_id": "550e8400-e29b-41d4-a716-446655440000",
  "device_id": "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
  "idempotency_key": "8d9e7780-8536-51ef-a55c-f18gd2g01bf8",
  "amount": 5000,
  "currency": "BRL",
  "card_data": {
    "input_mode": "TYPED",
    "pan_token": "tok_xyz789ghi012",
    "expiration_date": "0627",
    "security_code_status": "PROVIDED"
  },
  "terminal_info": {
    "terminal_id": "BIF00001",
    "serial_number": "SN123456789",
    "physical_characteristics": "PINPAD_CHIP_SAM_CONTACTLESS",
    "authentication_method": "NO_PASSWORD"
  }
}
```

> Sem `emv_data` (digitação manual). Sem `installments` = à vista. `brand` derivada do BIN.

**Exemplo 3 — `POST /api/v1/debit/authorize` (Transit CONTACTLESS):**

```json
{
  "merchant_id": "transit-operator-uuid",
  "device_id": "validator-gate-uuid",
  "idempotency_key": "transit-tap-uuid",
  "amount": 0,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CONTACTLESS_EMV",
    "pan_token": "tok_transit_abc",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "VLD00042",
    "serial_number": "SN-VALIDATOR-042",
    "physical_characteristics": "PINPAD_CHIP_CONTACTLESS",
    "authentication_method": "NO_PASSWORD"
  },
  "transit": {
    "transportation_mode": "METRO",
    "transaction_type": "TAP_IN",
    "deferred_authorization": true
  }
}
```

> Endpoint `/debit/authorize` — transporte usa débito. `amount: 0` porque é autorização diferida (TAP_IN). `brand` derivada do EMV tag 84.

**Exemplo 4 — `POST /api/v1/debit/authorize` (PaymentFacilitator):**

```json
{
  "merchant_id": "facilitator-uuid",
  "device_id": "sub-merchant-device-uuid",
  "idempotency_key": "pf-txn-uuid",
  "amount": 8500,
  "currency": "BRL",
  "card_data": {
    "input_mode": "CHIP_EMV",
    "pan_token": "tok_pf_abc",
    "pan_sequence_number": "01",
    "emv_data": "9F2608...9F270180..."
  },
  "terminal_info": {
    "terminal_id": "PF000123",
    "serial_number": "SN-PF-123",
    "physical_characteristics": "MPOS_CHIP_CONTACTLESS",
    "authentication_method": "ONLINE_PIN"
  },
  "payment_facilitator": {
    "facilitator_id": "12345678901",
    "sub_merchant": {
      "id": "SUB001",
      "name": "Loja do Joao",
      "mcc": "5411",
      "address": "Rua Augusta 1234",
      "city": "Sao Paulo",
      "state": "SP",
      "country_code": "076",
      "postal_code": "01310100",
      "tax_id": "12345678000199"
    },
    "soft_descriptor": "JOAO*LOJA"
  }
}
```

> `brand` e `product_type` derivados do BIN. Huginn valida que o BIN suporta débito (já que endpoint é `/debit/`).

**Response schema (autorização aprovada):**

```json
{
  "status": "AUTHORIZED",
  "authorization_code": "123456",
  "response_code": "00",
  "response_message": "Approved",
  "nsu_acquirer": "987654321",
  "nsu_terminal": "000123",
  "idempotency_key": "7c9e6679-7425-40de-944b-e07fc1f90ae7",
  "trace_id": "w3c-trace-id-abc123",
  "brand": "VISA",
  "product": "credit",
  "input_mode": "CHIP_EMV",
  "acquirer_id": "CIELO",
  "installments": {
    "quantity": 3,
    "type": "MERCHANT_INSTALLMENT"
  },
  "emv_response": {
    "issuer_authentication_data": "91 0A 1234567890ABCDEF1234",
    "authorization_response_code": "3030",
    "issuer_script_1": "71 1A ...",
    "issuer_script_2": "72 0E ..."
  }
}
```

> **Nota:** `brand` e `product` aparecem no **response** (derivados pelo Huginn), mas **não são enviados no request**. O `brand` vem da tabela BIN/AID, e o `product` vem do endpoint chamado.

**Error codes:**

| HTTP | Cenário | `status` no body | Ação do SDK |
| :--- | :--- | :--- | :--- |
| 200 | Sucesso (aprovado ou recusado) | `AUTHORIZED`, `DECLINED` | Exibe resultado ao usuário |
| 400 | Request inválido (schema ou validação de negócio) | `ERROR` | Corrigir payload. Não retentar |
| 401 | mTLS inválido, certificado revogado (CRL) ou cert mismatch | — | Renovar certificado via [Svalinn](svalinn.md) |
| 429 | Rate limit excedido | — | Retentar após `Retry-After` header |
| 500 | Erro interno Huginn | `ERROR` | Retentar com mesma `idempotency_key` |
| 502 | Adquirente inalcançável / circuit breaker aberto | `ERROR` | Retentar ou failover de Cell |
| 503 | SiP backpressure (buffer > 90%) | — | Failover para Spare Cell |
| 504 | Context deadline excedido (15s) | `TIMEOUT` | Retentar com mesma `idempotency_key` |

### Consome (Requires)

| Origem     | Interface                        | Protocolo     | Propósito                                   |
| :--------- | :------------------------------- | :------------ | :------------------------------------------ |
| PostgreSQL | JDBC (local à Cell)              | SQL           | Log transacional + dados de contexto        |
| Dragonfly  | `GET/SET context:*`              | RESP          | Cache L2 (contexto, idempotency, routing rules) |
| Kafka      | Producer: `bifrost.transactions.<stamp>.<cell>` | Kafka protocol | Centralização de transações       |
| Kafka      | Consumer: `bifrost.masterdata.changes`           | Kafka protocol | Invalidação de cache L1 (contexto + regras) |
| Adquirentes | Conexão TCP direta              | ISO 8583      | Autorização/captura junto a bandeiras       |

---

## Métricas e Alertas

### Métricas Técnicas (Infraestrutura)

| Métrica                                         | Warning        | Critical       | Ação                                             |
| :---------------------------------------------- | :------------- | :------------- | :----------------------------------------------- |
| `huginn_authorize_duration_seconds{q="0.99"}`   | > 150ms        | > 200ms        | Investigar cache miss rate, DB latency, network  |
| `up{job="huginn"}` + blackbox probe             | < 99.99% (5m)  | < 99.95% (5m)  | Verificar pods, readiness probes, DB health      |
| `rate(huginn_requests_total{status=~"5.."}[5m])` | > 1%           | > 5%           | Verificar logs, circuit breakers, DB errors      |
| `huginn_sip_active{stamp="*"}`                  | = 1            | = 1 por > 5min | DB down. Verificar PostgreSQL health             |
| `huginn_sip_buffer_bytes / capacity`            | > 70%          | > 90%          | Buffer quase cheio. DB precisa voltar urgente    |
| `huginn_sip_state`                              | = 1 (DEGRADED) | = 1 por > 5min | Verificar PostgreSQL health e drain progress     |

### Métricas de Negócio

| Métrica                                 | Tipo      | Descrição                                            |
| :-------------------------------------- | :-------- | :--------------------------------------------------- |
| `huginn_approval_rate`                  | Gauge     | Taxa de aprovação (window 5min). KPI primário de negócio |
| `huginn_volume_cents_total`             | Counter   | Volume financeiro processado (centavos)              |
| `huginn_timeout_total`                  | Counter   | Transações que atingiram context deadline (504)      |
| `huginn_routing_rule_latency_ms`        | Histogram | Overhead do Routing Rules Engine                     |
| `huginn_sip_drain_rate`                 | Gauge     | Taxa atual de drenagem do SiP (req/s)                |
| `huginn_emv_input_mode_total`           | Counter   | Transações por input_mode (labels: mode, brand)      |
| `huginn_installments_total`             | Counter   | Transações parceladas (labels: type, quantity_bucket) |
| `huginn_facilitator_total`              | Counter   | Transações de facilitadores (labels: facilitator_id)  |
| `huginn_transit_total`                  | Counter   | Transações de transporte (labels: mode, txn_type)    |

---

## Dependências

### Hard (Obrigatórias)

- PostgreSQL local da Cell (journal)
- Dragonfly do Stamp (cache L2 compartilhado)

### Soft (Degradáveis)

- Kafka Global (centralização async — `kafka_fallback` absorve indisponibilidade)
- Adquirentes (ISO8583)

### Contingência

- SiP buffer absorve indisponibilidade do DB (state machine: HEALTHY → DEGRADED → DRAINING → HEALTHY)
- Caffeine L1 absorve indisponibilidade do Dragonfly por até 30s
- `kafka_fallback` absorve indisponibilidade do Kafka

---

## Localização

Dentro de cada **Cell** em Stamps Regionais (Nível 3). Deployment: `huginn-core` (stateless, com PVC para SiP buffer). Namespace: `cell-<tenant>-<n>`.
