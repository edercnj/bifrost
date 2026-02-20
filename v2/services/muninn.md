---
service: muninn
version: v5.0
runtime: Kotlin (Android), Swift (iOS), C++ (embedded), Node.js (web)
location: Device (client-side)
domain: Edge
---

# Muninn — Client SDK

## Objetivo

SDK inteligente que roda no dispositivo do cliente (terminal POS, app mobile). Responsável por roteamento client-side (CSLB), validação de mapas de topologia assinados, e estabelecimento de mTLS.

## Responsabilidades

- Client-Side Load Balancing (CSLB) — resolve o destino da transação no dispositivo.
- Consulta e cache local de mapas de topologia do [Heimdall](heimdall.md).
- Validação de assinatura dos mapas (ES256, chave pública do [Svalinn](svalinn.md) embarcada).
- Estabelecimento de mTLS com o Home Cell (certificado emitido pelo [Svalinn](svalinn.md)).
- Failover automático da Home Cell para Spare Cells (header `x-failover-origin`).
- Coleta de dados de telemetria (geo, device, network) para enriquecimento.
- Fallback: se Heimdall indisponível, usa último mapa cacheado localmente. Se TTL expirou, tenta Anycast DNS.

## Stack Tecnológico

| Componente         | Tecnologia                        | Detalhes                                            |
| :----------------- | :-------------------------------- | :-------------------------------------------------- |
| **Plataformas**    | Kotlin (Android), Swift (iOS), C++ (embedded), Node.js (web) | Cobertura multi-plataforma                          |
| **Segurança**      | mTLS + Secure Enclave             | Par de chaves gerado no Secure Enclave do dispositivo |
| **Cache local**    | Storage nativo do dispositivo     | Mapas de topologia cacheados com TTL                 |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Edge-First:** toda inteligência de roteamento está no SDK, não em load balancers centralizados.
- **CSLB (Client-Side Load Balancing):** SDK decide para qual Cell enviar a transação.
- **Failover automático:** se Home Cell não responde, SDK redireciona para Spare Cells.

## Interfaces

### Expõe (Provides)

Nada (é um SDK client-side).

### Consome (Requires)

| Origem   | Endpoint                                   | Protocolo  | Propósito                        |
| :------- | :----------------------------------------- | :--------- | :------------------------------- |
| [Heimdall](heimdall.md) | `GET /api/v1/topology/merchants/{id}`       | HTTPS GET  | Mapa de topologia assinado       |
| [Svalinn](svalinn.md)  | Certificado X.509 (ativação do dispositivo) | mTLS       | Device Identity                  |
| [Huginn](huginn.md)   | `POST /api/v1/{credit\|debit\|voucher}/authorize` | HTTPS+mTLS | Autorização de pagamento (por produto) |
| [Huginn](huginn.md)   | `POST /api/v1/{undo\|refund\|reverse}` | HTTPS+mTLS | Operações pós-autorização (desfazimento, estorno, blind reversal) |
| [Vanir](vanir.md)     | `GET /api/v1/tables/{version\|aids\|capks\|bins}` | HTTPS      | Carga de tabelas EMV (inicialização) |

## Timeout do SDK

O Muninn não possui timeout hardcoded. O valor do SDK Timeout é recebido como parte da configuração de inicialização distribuída pelo [Vanir](vanir.md) (campo `sdk_timeout_seconds` no contexto do merchant/device) e respeita a **cadeia de timeouts** definida no [Huginn — seção 3.1](huginn.md#31-timeouts--circuit-breakers):

| Parâmetro | Origem | Valor Default | Descrição |
| :--- | :--- | :--- | :--- |
| `sdk_timeout_seconds` | [Vanir](vanir.md) (configuração do merchant/device) | 35s | Tempo máximo que o SDK aguarda resposta do Huginn antes de considerar timeout |

> **Regra da cadeia:** O SDK Timeout (35s default) é sempre maior que o Context Deadline do Huginn (32s default), que por sua vez é maior que o Socket Timeout do Huginn com a adquirente (30s default). Isso garante que o Muninn sempre receba uma resposta adequada do Huginn (aprovação, recusa, ou 504 timeout) antes de estourar seu próprio timer. Ver detalhes em [Huginn — Timeout Cascade](huginn.md#31-timeouts--circuit-breakers).

**Comportamento em caso de timeout do SDK:**

| Cenário | Ação do Muninn |
| :--- | :--- |
| Resposta recebida dentro do `sdk_timeout_seconds` | Processa normalmente (aprovação, recusa, erro) |
| Timeout do SDK excedido sem resposta | Exibe erro ao operador. Pode retentar com mesma `idempotency_key` |
| Timeout do SDK excedido + failover configurado | Redireciona para Spare Cell com `x-failover-origin` (ver jornada 5.12 do [Huginn](huginn.md)) |

## Fluxo Principal (CSLB + Failover)

1. SDK consulta [Heimdall](heimdall.md) → recebe mapa de topologia (Home Cell + Spare Cells, assinado ES256).
2. SDK valida assinatura com chave pública embarcada.
3. SDK envia transação para Home Cell via mTLS.
4. Se Home Cell falha ou SDK Timeout excedido → failover para Spare Cells com `x-failover-origin`.
5. Se Heimdall indisponível → usa mapa cacheado (respeitando TTL) → último recurso: Anycast DNS.

---

## Fluxo de Leitura EMV (CHIP_EMV)

Quando o terminal opera com chip contact (input_mode `CHIP_EMV`), o SDK/terminal executa o fluxo EMV completo antes de enviar os dados ao [Huginn](huginn.md).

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
    T->>H: POST /api/v1/{product}/authorize (payload com emv_data TLV)
    H->>A: ISO8583 X200 (DE55 = EMV TLV) — single-message TEF
    A-->>H: ISO8583 X210 (DE38, DE39, tag 91, 8A, 71, 72)
    Note over H,A: Huginn envia X202 (confirmação) internamente
    H-->>T: Response JSON (com emv_response)
    T->>C: EXTERNAL AUTHENTICATE (tag 91 — ARPC)
    T->>C: ISSUER SCRIPTS (tags 71, 72 se presentes)
    T->>C: GENERATE AC (2nd) — TC (aprovado) ou AAC (recusado)
    C-->>T: TC ou AAC
```

**Etapas do fluxo EMV:**

| Etapa | Comando APDU | Descrição |
| :--- | :--- | :--- |
| Application Selection | SELECT | Terminal seleciona AID com base na tabela de AIDs carregada. Cartão retorna FCI (File Control Information) |
| Get Processing Options | GPO | Cartão retorna AIP (capacidades) e AFL (lista de registros a ler) |
| Read Application Data | READ RECORD | Terminal lê dados do cartão (PAN, expiry, Track2 equivalent, CVM List) |
| Offline Data Authentication | — | Terminal verifica certificados do cartão usando CAPKs (SDA/DDA/CDA) |
| Cardholder Verification | — | Verificação do portador: Online PIN, Offline PIN, Assinatura, ou No CVM |
| Terminal Risk Management | — | Floor limit check, random selection, velocity checking |
| 1st Generate AC | GENERATE AC | Terminal solicita ARQC (go online), TC (offline approve), ou AAC (offline decline) |
| Online Authorization | — | Terminal empacota EMV tags em TLV e envia ao Huginn |
| External Authenticate | EXTERNAL AUTH | Terminal envia ARPC (tag 91) do emissor ao cartão |
| Issuer Scripts | — | Terminal executa scripts do emissor (tags 71, 72) se presentes |
| 2nd Generate AC | GENERATE AC | Cartão gera TC (aprovado final) ou AAC (recusado final) |

---

## Fluxo de Leitura Contactless (CONTACTLESS_EMV)

O fluxo contactless é uma versão simplificada e mais rápida do EMV contact:

1. **Tap:** terminal detecta cartão no campo NFC.
2. **Kernel Selection:** baseado no AID, seleciona kernel contactless apropriado (qVSDC para Visa, MChip para Mastercard, ExpressPay para Amex).
3. **Application Selection + GPO + Read Records** — tudo em uma única interação rápida (otimizado para latência < 500ms).
4. **Generate AC:** chip gera ARQC/TC/AAC.
5. **Dados empacotados:** terminal monta TLV com tags EMV reduzidas.
6. **Envio ao Huginn:** mesmo fluxo REST — `POST /api/v1/{product}/authorize`.

> **Nota:** Em transações contactless de baixo valor (abaixo do `contactless_cvm_limit` do AID), o chip pode gerar TC diretamente (offline approval) sem ir online e sem CVM. O Huginn deve tratar ambos os cenários (online e offline).

---

## Seleção de Produto (BIN MULTIPLE)

Quando o cartão suporta múltiplos produtos (ex: crédito + débito — `product_type: MULTIPLE` na tabela de BINs), o SDK é responsável por apresentar a tela de seleção ao portador:

1. Terminal lê BIN do cartão durante Application Selection.
2. SDK consulta tabela de BINs local (carregada durante inicialização).
3. Se `product_type` = `MULTIPLE`, SDK exibe opções ao portador: "Crédito" ou "Débito".
4. Portador seleciona o produto.
5. SDK chama o endpoint correto: `/api/v1/credit/authorize` ou `/api/v1/debit/authorize`.

> **Nota:** A seleção de produto é responsabilidade do SDK (Muninn), não do Huginn. O Huginn valida que o endpoint chamado é compatível com o BIN (`PRODUCT_MISMATCH` se incompatível).

---

## Carga de Tabelas EMV (Inicialização do Terminal)

Antes de processar transações EMV, o terminal precisa ser inicializado com 3 conjuntos de tabelas gerenciadas pelo [Vanir](vanir.md) (Control Plane / Master Data):

- **AIDs** — Application Identifiers (definem quais aplicações de pagamento o terminal suporta). Ver [Vanir — Tabela de AIDs](vanir.md#tabela-de-aids-application-identifiers).
- **CAPKs** — Certificate Authority Public Keys (chaves para Offline Data Authentication). Ver [Vanir — Tabela de CAPKs](vanir.md#tabela-de-capks-certificate-authority-public-keys).
- **BINs** — Bank Identification Numbers (mapeamento de ranges para bandeira/produto). Ver [Vanir — Tabela de BINs](vanir.md#tabela-de-bins-bank-identification-numbers).

### Fluxo de Inicialização

```mermaid
sequenceDiagram
    participant T as Terminal (Muninn SDK)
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
        PP-->>T: OK — tabelas carregadas no PinPad
        Note over T: BINs armazenados no SDK (não no PinPad)
    end
    Note over T: Terminal pronto para transações EMV
```

### Regras de Inicialização

| Regra | Descrição |
| :--- | :--- |
| **Verificação por hash** | Terminal compara hashes locais vs remotos. Só faz download se diferente (economia de banda) |
| **PP_DownloadTables** | AIDs e CAPKs são carregados na biblioteca compartilhada do PinPad via `PP_DownloadTables()` |
| **BINs no SDK** | A tabela de BINs fica armazenada no SDK (não no PinPad) — usada para seleção de produto e validação |
| **Boot obrigatório** | Terminal não processa transações EMV sem tabelas carregadas |
| **Atualização periódica** | Terminal verifica versão das tabelas a cada boot e periodicamente (configurável, default: 24h) |
| **Fallback** | Se Vanir indisponível no boot, terminal usa tabelas da última inicialização bem-sucedida |

## Dependências

### Hard (Obrigatórias)

- [Heimdall](heimdall.md) (descoberta de topologia)
- [Svalinn](svalinn.md) (certificado para mTLS)
- [Vanir](vanir.md) (tabelas EMV — AID, CAPK, BIN para inicialização do terminal)

### Soft (Degradáveis)

- [Heimdall](heimdall.md) (usa cache local de mapas)
- [Vanir](vanir.md) (usa tabelas da última inicialização bem-sucedida se Vanir indisponível)

## Localização

No **dispositivo do cliente** (terminal POS, app mobile, web). Não roda em infraestrutura Bifrost.
