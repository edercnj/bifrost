---
id: bifrost-smart-sdk
title: Bifrost Smart SDK (Client Integration)
type: Client-SDK-Spec
version: 2.1.0
compatibility: [ "huginn-v2.1", "cell-discovery-v2.1" ]
tech_stack: [ "Java", ".NET", "Node.js", "Python", "Go", "mTLS", "CSLB", "YugabyteDB"]
domain: Edge-Integration
owners: [ "Bifrost SDK Team" ]
status: Draft
---

# 📦 Bifrost Smart SDK (Client Integration)

**Tipo:** Documento de Biblioteca de Software  
**Versão:** 1.1 (Thin Client & Smart Routing)  
**Linguagens Suportadas:** Java, .NET, Node.js, Python, Go  

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Smart SDK** | Cliente oficial que faz discovery e roteamento para a célula certa. |
| **CSLB** | Client‑Side Load Balancing; resolve célula sem LB central. |
| **Cell Discovery** | Serviço do Control Plane que retorna endpoint do Huginn. |
| **Idempotency‑Key** | Chave única por comando para evitar duplicidade. |
| **E2EE Payload** | Token/criptograma do PAN recebido pelo dispositivo. |

---

## 1. Sumário Executivo

O **Bifrost Smart SDK** é a única porta de entrada para a plataforma. Ele foi desenhado sob o princípio de **"Thin Client, Fat Backend"**: o SDK coleta apenas os dados dinâmicos da jornada (o "quê" e o "quanto"), enquanto toda a inteligência estática (quem é o merchant, regras de negócio, configurações de device) reside segura no backend.

O SDK implementa o padrão **Client-Side Load Balancing (CSLB)** para distribuir carga entre as Células (UBCs) e garantir alta disponibilidade sem a necessidade de hardware de balanceamento centralizado.

---

## 2. Princípio "Thin Client" (Coleta Mínima)

Para garantir segurança e minimizar o tráfego de rede, o SDK envia apenas os **dados de jornada**:

| Dado | Origem | Descrição |
| :--- | :--- | :--- |
| **Merchant ID** | Configuração | Identificador único injetado na inicialização do SDK. |
| **Valor** | Input | O valor da transação capturado no momento da venda. |
| **Dados do Cartão** | Input (Pinpad/Form) | PAN/CVV criptografados na origem (E2EE). O SDK nunca vê o cartão aberto. |
| **Metadados de Jornada** | Automático | IP, Geo-localização, Fingerprint do Device, Timestamp. |

**O que o SDK NÃO envia (Está no Backend):**

* Dados cadastrais do Merchant (CNPJ, Endereço).
* Regras de parcelamento ou taxas.
* Configurações de adquirente (Chaves da Cielo/Rede).
* Dados completos do Device (Modelo, Serial - O backend resolve isso pelo ID).

---

## 3. Arquitetura de Roteamento e Descoberta (Heimdall)

Para garantir resiliência sem um Load Balancer central (que seria um ponto único de falha), o SDK implementa uma arquitetura de Client-Side Load Balancing. A inteligência de "para onde enviar a transação" reside no cliente, alimentada por um serviço de descoberta altamente disponível chamado Heimdall.

### 3.1 O Serviço de Descoberta (Heimdall)

O SDK não consulta o Huginn (Transacional) para saber a topologia. Ele consulta o Heimdall, um serviço estático servido via CDN/Edge, desenhado para alta disponibilidade e cache agressivo.
Endpoint: GET /v1/topology?merchantId={id}
Contrato de Resposta (JSON):

```json
{
  "version": "2025-11-23-v55",
  "ttl_seconds": 3600,
  "home_cell": { 
    "id": "UBC-01", 
    "endpoint": "https://ubc01.bifrost.api" 
  },
  "spare_cells": [
    { "id": "UBC-02", "endpoint": "https://ubc02.bifrost.api" },
    { "id": "UBC-03", "endpoint": "https://ubc03.bifrost.api" }
  ]
}
```

### 3.2 Estratégia de Atualização de Topologia

O SDK deve gerenciar o mapa de células localmente para evitar latência na transação. A estratégia de atualização segue o modelo "Lazy Refresh with Panic Mode":

| Cenário | Ação do SDK | Impacto na Latência |
| --- | --- | --- |
| Boot / Inicialização | Bloqueante. Consulta o Heimdall antes de liberar o SDK. Se falhar, o SDK não inicializa. | Médio (1x por boot) |
| Transação Normal | Lê do Cache Local (RAM/Disco). | Zero |
| TTL Expirado (Soft) | Continua usando o mapa atual, mas dispara uma thread em background para atualizar. | Zero |
| Panic Mode | Se Home e Spare falharem (todas 5xx/Timeout), o SDK força uma atualização síncrona no Heimdall e tenta novamente. | Alto (Último recurso) |
| Otimização HTTP | Uso de ETag (If-None-Match). Se a topologia não mudou, o Heimdall retorna 304 Not Modified (payload vazio). | Baixo consumo de dados |

### 3.3 Fluxo de Failover e Contexto

Quando a Home Cell falha, o SDK assume a responsabilidade de redirecionar o tráfego para uma Spare Cell.

1. Detecção: O SDK recebe Timeout, Connection Refused ou 5xx da Home Cell.
2. Seleção: O SDK seleciona a primeira Spare Cell disponível na lista.
3. Propagação de Contexto: O SDK DEVE adicionar o header x-failover-origin: {Home-Cell-ID} na requisição para a Spare Cell. Isso sinaliza ao backend que ele deve buscar as configurações do Merchant no Shard original via Data Mesh, aceitando a latência de "Cold Cache"

### 3.4 Diagramas de Sequência

#### A. Fluxo de Inicialização (Happy Path)

```mermaid
sequenceDiagram
    participant SDK as Bifrost SDK
    participant CDN as Heimdall (Discovery)
    participant UBC1 as UBC-01 (Home)

    Note over SDK: 1. Inicialização (Boot)
    SDK->>SDK: Verifica Cache Local

    alt Cache Vazio ou Expirado
        SDK->>CDN: GET /topology?merchant=M123
        CDN-->>SDK: 200 OK {Home: UBC-01, Spare: [UBC-02]}
        SDK->>SDK: Persiste Mapa (TTL 1h)
    end

    Note over SDK: 2. Transação
    SDK->>SDK: Seleciona Home (UBC-01)
    SDK->>UBC1: POST /authorize (Payload E2EE)
    UBC1-->>SDK: 200 OK (Authorized)
```

#### B. Fluxo de Failover (Resiliência)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as Bifrost SDK
    participant UBC1 as UBC-01 (Home - DOWN)
    participant UBC2 as UBC-02 (Spare - UP)
    participant DB as Yggdrasil Mesh

    Note over SDK: Transação Iniciada
    
    SDK->>UBC1: POST /authorize
    UBC1--xSDK: Timeout / 503 Service Unavailable
    
    Note over SDK: Detectou Falha
    SDK->>SDK: Seleciona Spare (UBC-02)
    
    SDK->>UBC2: POST /authorize
    Note right of SDK: Header: x-failover-origin: UBC-01
    
    Note over UBC2: Cache Miss (Cold)
    UBC2->>DB: Busca Config do Merchant (Shard UBC-01)
    DB-->>UBC2: Retorna Config
    
    UBC2->>UBC2: Processa Transação
    UBC2-->>SDK: 200 OK (Authorized)
    
    Note over SDK: Sucesso (Transparente p/ usuário)
```

---

## 4. Diagrama de Classes e Fluxo

```mermaid
classDiagram
    class BifrostClient {
        +init(merchantId, apiKey)
        +authorize(amount, cardData) : TransactionResult
    }

    class TopologyAwareRouter {
        -Cell homeCell
        -List~Cell~ spareCells
        +routeRequest(request)
    }

    class SecurityLayer {
        +encryptPayload(data)
        +signRequest(data)
    }

    BifrostClient --> SecurityLayer : 1. Encrypt E2EE
    BifrostClient --> TopologyAwareRouter : 2. Select Target UBC
```

### 4.1 Exemplo de Uso (Pseudo-código)

```java
// 1. Inicialização (Dados Estáticos ficam na config local ou nuvem)
var client = new BifrostClient("MERCHANT-123", "API-KEY-XYZ");

// 2. Transação (Apenas dados de jornada)
var result = client.Authorize(new TransactionRequest {
    Amount = 100.50,
    CardToken = "E2EE_PAYLOAD_...",
    Installments = 1
});

if (result.Success) {
    Console.WriteLine("Aprovado na UBC: " + result.ProcessedBy);
}
```

---

## X. Interface Pública do SDK (Contract‑First)

A interface abaixo é o contrato mínimo que toda implementação deve seguir.

```typescript
interface BifrostClient {
  authorize(req: AuthorizeRequest): Promise<AuthorizeResponse>;
  confirm(req: ConfirmRequest): Promise<ConfirmResponse>;
  cancel(req: CancelRequest): Promise<CancelResponse>;
  reverse(req: ReverseRequest): Promise<ReverseResponse>;
}

type AuthorizeRequest = {
  tenantId: string;
  merchantId: string;
  deviceId: string;
  product: "CREDIT" | "DEBIT" | "VOUCHER";
  panToken: string;
  panBin?: string;
  cardBrand?: string;
  amount: number;
  idempotencyKey: string;
  correlationId?: string;
};

type AuthorizeResponse = {
  paymentId: string;
  approved: boolean;
  responseCode: string;
  processedByCell: string;
  processedByAcquirer: string;
};
```

Embora o SDK receba Approved: true, internamente isso significa que o evento AUTHORIZED foi persistido.

```mermaid
flowchart LR
    subgraph Physical_Layer [Camada Física - POS/Pinpad]
        direction TB
        A[Chip EMV / NFC] -->|Lê Tags & Criptografa| B(E2EE Block)
        C[Teclado] -->|Digita Valor| D(Amount)
        E[Menu] -->|Seleciona| F(Product: Credit/Debit)
    end

    subgraph SDK_Layer [Bifrost Smart SDK]
        B --> P1(pan_token)
        D --> P2(amount)
        F --> P3(product)
        G{Config Local} -->|Injeta| P4(merchant_id)
        G -->|Injeta| P5(device_id)
        H{Gerador UUID} -->|Cria| P6(idempotency_key)
    end

    subgraph API_Layer [Huginn Protocol]
        P1 & P2 & P3 & P4 & P5 & P6 --> Request[[AuthorizeRequest Proto]]
    end

    Physical_Layer --> SDK_Layer
    SDK_Layer --> API_Layer
```

---

## Y. Tratamento de Falhas (Normativo)

* **Falha em Discovery:**  
  * tentar novamente com backoff até `discovery_ttl`;  
  * se persistir → retornar erro `NO_CELL_AVAILABLE`.

* **Falha total de células (todas 5xx/timeout):**  
  * retornar erro `ALL_CELLS_UNREACHABLE`;  
  * **não** armazenar dados sensíveis localmente;  
  * opcionalmente emitir evento local de telemetria para o device.

* **Timeout de chamada ao Huginn:**  
  * retry idempotente *somente* para Commands com `idempotencyKey`;  
  * Queries podem ser reexecutadas livremente.

* **Tratamento de Idempotência:**  
  * O uso de Idempotency-Key é obrigatório para todos os comandos. No Event Sourcing, se recebermos o mesmo comando duas vezes, o Sidecar verifica no idx_journal_idempotency. Se encontrar, ele não reprocessa. Ele reconstrói a resposta original (Projection) e retorna 200 OK com o payload original, garantindo que o client (SDK) receba a confirmação mesmo em caso de timeout de rede na resposta anterior.

---

## Z. Dependências Explícitas

* SDK depende de Heimdall Discovery Service (Topologia) e Huginn Gateway (Transacional).
* SDK deve propagar Idempotency‑Key e Correlation‑Id.
* SDK não contém lógica de negócio nem dados persistentes.

## Anexo A: Especificação do Campo panToken (E2EE Blob)

O campo panToken é um envelope criptográfico opaco gerado pelo Kernel do dispositivo (Pinpad/POS) no momento da leitura do cartão. O SDK não possui a chave para abrir este envelope; ele apenas o transporta.

Estrutura Lógica do Payload:

O panToken geralmente segue o padrão TLV (Tag-Length-Value) ou Protobuf binário, serializado em Base64 para transporte. Ele é composto por uma parte pública (Header) e uma parte privada (Body Criptografado).

```mermaid
classDiagram
    direction LR
    class PanToken_Envelope {
        <<Base64 String>>
        +Header (Clear Text)
        +EncryptedBody (Cipher Text)
        +MAC (Integrity Check)
    }

    class Header_Publico {
        +Key Serial Number (KSN)
        +Encryption Type (AES/TDES)
        +Format Version (v1)
    }

    class Encrypted_Body {
        <<Dados Sensíveis>>
        +Track 2 Data
        +EMV Tags Blob
        +PIN Block (Optional)
        +Holder Name
    }

    class Track2_Data {
        +PAN (Primary Account Number)
        +Expiration Date
        +Service Code
        +Discretionary Data
    }

    class EMV_Tags {
        +9F26 (App Cryptogram)
        +9F27 (Crypt info)
        +5F2A (Currency)
        +... (TVR, TSI)
    }

    PanToken_Envelope *-- Header_Publico : Contém
    PanToken_Envelope *-- Encrypted_Body : Protege (DUKPT)
    Encrypted_Body *-- Track2_Data : Inclui
    Encrypted_Body *-- EMV_Tags : Inclui (Se Chip/NFC)
```

### Detalhamento dos Campos Internos (panToken)

A tabela abaixo descreve o que reside dentro do bloco criptografado. A segurança do Bifrost depende que estes dados nunca trafeguem fora deste campo.

### Detalhamento dos Campos Internos (`panToken`)

A tabela abaixo descreve o que reside dentro do bloco criptografado. A segurança do Bifrost depende que estes dados **nunca** trafeguem fora deste campo.

| Grupo de Dados | Campo | Descrição Técnica |
| :--- | :--- | :--- |
| **1. Gestão de Chaves** | `KSN` (Key Serial Number) | **(Público)** Identificador único da chave derivada usada nesta transação específica (Padrão DUKPT). Permite ao HSM do adquirente saber qual chave usar para descriptografar. |
| | `Encr. Type` | **(Público)** Algoritmo utilizado (ex: `AES-256-GCM` ou `TDES-DUKPT`). |
| **2. Dados do Cartão** | `Track 2` (Trilha 2) | A string magnética completa ou equivalente do chip. Contém o PAN, Validade, Service Code (101/201) e CVV1/iCVV. |
| | `PAN` (Mascarado/Hash) | Uma versão parcial do número do cartão para exibição segura no comprovante (ex: `4111********1111`), caso o backend precise sem abrir a criptografia. |
| | `Holder Name` | Nome do portador gravado no cartão (ex: `JOAO DA SILVA`). |
| **3. Chip EMV (Tags)** | `EMV Blob` | Um sub-container TLV contendo as tags críticas para validação do criptograma pelo emissor:<br>• `9F26`: Application Cryptogram (ARQC)<br>• `9F27`: Cryptogram Info Data<br>• `95`: Terminal Verification Results (TVR)<br>• `9B`: Transaction Status Information (TSI)<br>• `82`: Application Interchange Profile (AIP) |
| **4. Senha (Opcional)** | `PIN Block` | Bloco de senha criptografado (ISO Format 4), presente apenas em transações de débito online com senha. |

#### Notas de Implementação e Segurança

* **Integridade:** O token deve possuir um **MAC (Message Authentication Code)** ou assinatura digital para garantir que não foi alterado em trânsito (Man-in-the-Middle).
* **Formato:** O `panToken` deve ser tratado como uma string única. O SDK não deve tentar fazer "parse" ou concatenação manual de partes dele.
* **Rotação de Chaves:** Utiliza-se **DUKPT (Derived Unique Key Per Transaction)**. Cada transação gera uma chave de criptografia nova, garantindo que, se uma chave for comprometida, as transações passadas e futuras continuam seguras (*Forward Secrecy*).

### Tabela Mestra de Tags EMV (Data Dictionary)

Esta tabela lista os objetos de dados (Tags) essenciais que compõem o payload EMV processado pelo Bifrost. Estas tags devem estar presentes no TLV dentro do `panToken` para garantir a aceitação global.

| Tag (Hex) | Nome do Dado (Elemento) | Descrição Técnica | Contexto / Bandeira |
| :--- | :--- | :--- | :--- |
| **Transacional (Dinâmico)** | | | |
| `9F02` | Amount, Authorized | Valor da transação (numérico, sem separadores). Ex: `000000001050` ($10.50). | **Global** |
| `9F03` | Amount, Other | Valor secundário (ex: Cashback ou Taxa de saque). | Global |
| `5F2A` | Transaction Currency Code | Código da moeda ISO 4217 (Ex: `986` para BRL). | Global |
| `9A` | Transaction Date | Data da transação no formato `YYMMDD`. | Global |
| `9F21` | Transaction Time | Hora da transação no formato `HHMMSS`. | Global |
| `9C` | Transaction Type | Código do tipo de processamento (Ex: `00` Compra, `01` Saque). | Global |
| `9F41` | Transaction Sequence Counter | Contador sequencial do chip (aumenta a cada uso). Vital para detectar clonagem. | Global |
| **Identificação do Cartão** | | | |
| `5A` | Application PAN | O número do cartão. Deve estar mascarado ou criptografado. | Global |
| `5F24` | Application Expiration Date | Data de validade (`YYMMDD`). | Global |
| `5F34` | PAN Sequence Number (PSN) | Identifica se é a 1ª ou 2ª via do cartão (ex: `00`, `01`). | Global |
| `5F20` | Cardholder Name | Nome do portador. | Global |
| `84` | AID (Dedicated File Name) | Identificador da aplicação (Ex: `A0000000031010` = Visa Credit). Define a bandeira. | Global (Define a Rede) |
| **Segurança e Risco (Crítico)** | | | |
| `9F26` | Application Cryptogram (AC) | O criptograma (ARQC/TC) gerado pela chave secreta do chip. **O dado mais importante.** | Global |
| `9F27` | Cryptogram Info Data (CID) | Indica o tipo de criptograma gerado (Aprovado, Recusado ou Online). | Global |
| `95` | Terminal Verification Results (TVR) | Bit-map indicando falhas (ex: Senha errada, Data inválida, Offline forçado). | Global |
| `9B` | Transaction Status Info (TSI) | Indica quais funções de risco foram executadas (ex: Autenticação do Cartão, CVM). | Global |
| `82` | App Interchange Profile (AIP) | Indica as capacidades do cartão (ex: Se suporta SDA/DDA, se pede senha). | Global |
| `9F10` | Issuer Application Data (IAD) | Dados proprietários do emissor para validar o criptograma no Host. | **Formato varia por Bandeira** |
| **Terminal e Capacidades** | | | |
| `9F33` | Terminal Capabilities | O que o terminal suporta (Chip, Tarja, Senha, Assinatura). | Global (Crítico p/ **Mastercard**) |
| `9F1A` | Terminal Country Code | Código do país do terminal (Ex: `076` para Brasil). | Global |
| `9F35` | Terminal Type | Tipo do ambiente (ex: `22` = Atendente, `14` = ATM). | Global |
| `9F06` | AID (Terminal) | O AID que o terminal selecionou para processar. | Global |
| **Tags Específicas / Contactless** | | | |
| `9F66` | Terminal Transaction Qualifiers (TTQ) | Bit-map específico para ditar regras em transações Contactless (ex: Pede senha online?). | **Visa / Amex / Elo** (Contactless) |
| `9F6E` | Form Factor Indicator | Indica se é um cartão físico, celular (Apple Pay) ou Relógio. | **Visa / Discover** |
| `9F6C` | Card Transaction Qualifiers (CTQ) | Versão do cartão para o TTQ. | **Visa / Amex** |
| `9F5B` | DSDOL | Lista de objetos para geração de script seguro. | **Mastercard** (M/Chip) |
| `DFxx` | Tags Proprietárias do Kernel | Tags que começam com `DF` (ex: `DF01`, `DF8F`) são definidas pelo fabricante do Kernel (ex: PayPass Kernel). | Varia por Kernel |
