---
id: bifrost-smart-sdk
title: Muninn
type: Client-SDK-Spec
version: 2.1.0
compatibility: [ "huginn-v2.1", "heimdall-v2.1" ]
tech_stack: [ "Kotlin (Android)", "Swift (iOS)", "C++ (POS)", "Java", ".NET", "Node.js", "Go" ]
domain: Edge-Integration
owners: [ "Bifrost SDK Team" ]
status: Draft
---

# 📦 Muninn

**Tipo:** Biblioteca de Software (Smart SDK)  
**Versão:** 2.1.0 (Thin Client & Smart Routing)  
**Plataformas:** Mobile (Android/iOS), POS (Linux/Proprietário) e Backend.

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Smart SDK** | Cliente oficial que executa lógica de CSLB e segurança na borda. |
| **CSLB** | *Client‑Side Load Balancing*. O cliente decide para qual servidor (UBC) enviar a requisição. |
| **Heimdall** | Serviço que fornece o Mapa de Topologia assinado digitalmente. |
| **Seed Node** | Endereço DNS Regional (ex: seed-br.bifrost.io) que resolve via GeoDNS para múltiplos Load Balancers. Não utilizamos IPs fixos para permitir rotação de infraestrutura. |
| **Idempotency‑Key** | Chave única gerada no dispositivo para garantir "Exactly-Once Delivery". |
| **panToken** | O envelope criptografado (E2EE) contendo os dados sensíveis do cartão. |
| **Svalinn** | Serviço de PKI que emite o certificado digital do dispositivo durante o Onboarding. |
| **Secure Enclave** | Hardware seguro do celular/POS onde a chave privada é gerada e armazenada. |

---

## 1. Sumário Executivo

O **Muninn** é a única porta de entrada para a plataforma Bifrost. Ele foi desenhado sob o princípio de **"Thin Client, Fat Backend"**: o SDK coleta apenas os dados dinâmicos da jornada (o "quê" e o "quanto"), enquanto toda a inteligência estática reside no backend.

O SDK implementa o padrão **Client-Side Load Balancing (CSLB)** para distribuir carga entre as Células (UBCs) e garantir alta disponibilidade sem a necessidade de hardware de balanceamento centralizado, utilizando mapas de topologia seguros fornecidos pelo **Heimdall**.

---

## 2. Princípio "Thin Client" (Coleta Mínima)

Para garantir segurança e minimizar o tráfego de rede, o SDK envia apenas os **dados de jornada**. O SDK nunca possui acesso às chaves de criptografia do cartão (apenas transporta o blob fechado).

```mermaid
flowchart LR
    subgraph Physical_Layer [Camada Física - POS/Pinpad]
        direction TB
        A[Chip EMV / NFC] -->|Lê Tags & Criptografa| B(E2EE Block)
        C[Teclado] -->|Digita Valor| D(Amount)
        E[Menu] -->|Seleciona| F(Product: Credit/Debit)
    end

    subgraph SDK_Layer [Muninn SDK]
        B --> P1(pan_token)
        D --> P2(amount)
        F --> P3(product)
        G{Config Local} -->|Injeta| P4(merchant_id)
        G -->|Injeta| P5(device_id)
        H{Gerador UUID} -->|Cria| P6(idempotency_key)
    end

    Physical_Layer --> SDK_Layer
```

**O que o SDK NÃO envia (Está no Backend):**

- Dados cadastrais do Merchant (CNPJ, Endereço).
- Regras de parcelamento ou taxas.
- Chaves de Adquirente.

## 3. Arquitetura de Roteamento e Descoberta (Via Heimdall)

O SDK não consulta o Gateway para saber onde conectar. Ele consulta o Heimdall (CDN) para obter um Mapa de Topologia assinado.

### 3.1 Contrato de Topologia (JSON Assinado)

O SDK deve validar o campo integrity antes de aceitar o mapa.

Para mitigar o risco da "Chave Mestra Única", o SDK deve suportar validação baseada em `key_id`.

**Lógica:** "O SDK verifica o header `kid` (Key ID) do JWT/Assinatura. Se o mapa foi assinado com `key-br-2025`, o SDK valida contra a chave pública da região BR embarcada no bundle. Isso limita o raio de explosão: se a chave BR vazar, a chave US e EU continuam seguras."

Endpoint: GET ```/v1/topology/{merchant_id}.json```

```json
{
  "meta": {
    "version": "2025-11-23-v55",
    "ttl_seconds": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": { 
    "id": "UBC-01", 
    "endpoint": "https://ubc01.bifrost.api",
    "weight": 100 
  },
  "spare_cells": [
    { "id": "UBC-02", "endpoint": "https://ubc02.bifrost.api", "role": "failover" }
  ],
  "integrity": {
    "alg": "ECDSA-SHA256",
    "signature": "MEUCIQD..." 
  }
}
```

### 3.2 Algoritmo de CSLB (Client-Side Load Balancing)

Ao receber o mapa, o Muninn deve implementar a seguinte lógica de seleção:

1. Validação: Verificar assinatura (integrity.signature) usando a Chave Pública embarcada no binário do SDK. Se inválida, descartar e entrar em Panic Mode.
2. Home First: Tentar sempre a home_cell.
3. Failover: Em caso de erro de rede (Timeout/5xx), iterar sobre spare_cells na ordem da lista.
4. Sticky Context: Ao mudar para uma Spare Cell, adicionar o header x-failover-origin: {Home-Cell-ID} para avisar o backend que ele precisa buscar dados de outra região.

>Nota: Ao rotear para uma Spare Cell (Failover), o SDK deve estar ciente de que o Backend executará uma lógica de Blind Reversal (ver Huginn.md Sec 4.3), pois a nova célula não possui o estado da anterior (Cold Start).

### 3.3 Estratégia de Atualização (Lazy Refresh)

| Cenário | Ação do SDK |
| --- | --- |
| Boot | Bloqueante. Baixa e valida o mapa. Se falhar, tenta Seed Nodes. |
| Transação | Usa Cache em Memória. |
| TTL Expirado | Dispara thread em background para atualizar (não bloqueia venda). |
| Panic | Se todas as células falharem, força atualização síncrona ignorando cache. |

### 3.4 Ciclo de Vida da Identidade (Integração Svalinn)

O SDK não pode realizar transações sem uma identidade criptográfica válida.

```mermaid
sequenceDiagram
    autonumber
    participant App as App/PDV
    participant SDK as Muninn SDK
    participant Svalinn as 🛡️ Svalinn API
    participant KeyStore as 🔐 Secure Enclave

    Note over App, SDK: 1. Input do Lojista
    App->>SDK: Initialize(ActivationCode="12345")
    
    Note over SDK: 2. Geração de Material Criptográfico
    SDK->>KeyStore: GenerateKeyPair(RSA/ECC)
    KeyStore-->>SDK: PublicKey + PrivateKey (Bloqueada)
    SDK->>SDK: Gera CSR (Certificate Signing Request)

    Note over SDK, Svalinn: 3. Troca de Confiança (Bootstrap)
    SDK->>Svalinn: POST /sign (CSR + ActivationCode)
    Svalinn-->>SDK: 200 OK (X.509 Certificate + Chain)

    Note over SDK, KeyStore: 4. Persistência
    SDK->>KeyStore: Store(Certificate)
    SDK->>App: Ready (Identity Active)
```

### 4. Diagrama de Sequência e Classses

#### 4.1 Fluxo de Inicialização e Segurança

Este fluxo demonstra como o SDK utiliza o Mapa do Heimdall para encontrar o endereço e a Identidade do Svalinn para abrir a porta.

```mermaid
sequenceDiagram
    participant SDK as Muninn SDK
    participant CDN as Heimdall (CDN)
    participant UBC1 as UBC-01 (Home)
    participant Sidecar as 🛡️ Ingress/Sidecar

    Note over SDK: 1. Discovery (Via Public Internet)
    SDK->>CDN: GET /topology/M123.json
    CDN-->>SDK: 200 OK (Signed Map)
    SDK->>SDK: Valida Assinatura do Mapa (Pub Key Heimdall)

    Note over SDK: 2. Seleção de Rota
    SDK->>SDK: Select(UBC-01) -> "https://br-south.bifrost.io"

    Note over SDK, Sidecar: 3. Handshake mTLS (Zero Trust)
    SDK->>Sidecar: ClientHello + 🎫 Certificate (Svalinn-Issued)
    
    alt Certificado Inválido/Expirado
        Sidecar--xSDK: TLS Alert: Bad Certificate (Drop)
    else Certificado Válido (Assinado pelo Svalinn)
        Sidecar->>Sidecar: Extrai MerchantID do Certificado
        Sidecar-->>SDK: ServerHello (Conexão Segura Estabelecida)
    end

    Note over SDK, UBC1: 4. Transação de Negócio (Túnel Autenticado)
    SDK->>Sidecar: POST /authorize (Payload Assinado)
    Sidecar->>UBC1: Forward (gRPC Local)
    UBC1-->>SDK: 200 OK (Approved)
```

#### 4.2 Exemplo de Uso (Pseudo-código)

```java
// 1. Inicialização (Carrega Identidade mTLS do Keystore seguro)
var identity = KeyStore.load("bifrost-identity"); // Certificado + Chave Privada

var client = new MuninnClient.Builder()
    .setMerchant("M-123")
    .setIdentity(identity) // Autenticação via mTLS
    .build();

// 2. Transação
try {
    var result = client.authorize(new TransactionRequest(
        amount: 100.50,
        panToken: "E2EE_BLOB...",
        installments: 1
    ));
    // ...
}
```

## 5. Resiliência e Bootstrapping

### 5.1 Infraestrutura de Seed (DNS Rotativo)

O Muninn possui uma lista de *Root Hints* (DNS Records, ex: `seed.bifrost.io`) que apontam para a infraestrutura de emergência. Diferente da versão anterior, não usamos IPs fixos (Hardcoded) para permitir a mitigação de DDoS via troca de DNS.

### 5.2 Tratamento de Falhas (Normativo)

#### 5.2.1 Proteção Anti-Thundering Herd (Jitter Obrigatório)

Em caso de falha massiva da CDN, milhões de dispositivos tentarão o fallback simultaneamente. Para evitar um DDoS autoinfligido nos Seed Nodes:

1. **Random Wait (Jitter):** Antes de realizar a requisição HTTP ao Seed Node, o SDK **DEVE** dormir por um período aleatório entre 0 e 5000ms.
    - `Thread.sleep(Random.next(0, 5000))`
2. **Exponential Backoff:** Se o Seed Node falhar, as retentativas devem seguir a fórmula:
    - `Delay = min(Base * (2 ^ Attempt), MaxDelay) + Jitter`
    - Ex: 2s -> 4s -> 8s -> 16s (Max).

Isso "espalha" a carga de milhões de conexões ao longo de vários segundos, permitindo que os Load Balancers absorvam o pico.

### 5.3 Manutenção de Identidade (Auto-Rotation)

O SDK deve monitorar a validade do seu próprio certificado.

- **Check:** A cada inicialização ou diariamente em background.
- **Threshold:** Se validity < 30 days.
- **Action:** O SDK gera um novo par de chaves e chama Svalinn.RotateIdentity(), usando o certificado atual (ainda válido) para autenticar a requisição de renovação.

### 6. Fluxos Transacionais Detalhados

Esta seção descreve o comportamento esperado dos métodos principais do SDK (`authorize` e `cancel`). Compreender estes fluxos é crucial para implementar uma UX resiliente, garantindo que o aplicativo reaja corretamente tanto ao "Caminho Feliz" quanto aos cenários de inconsistência de rede.

### 6.1 Autorização (Sucesso e Recusa)

O método `authorize()` abstrai toda a complexidade de segurança (Criptografia E2EE) e roteamento inteligente (CSLB). Para a aplicação host, a operação é tratada de forma atômica.

- **Abstração**: O SDK decide qual Célula chamar com base no mapa do Heimdall.
- **Resultado**: O retorno será sempre definitivo (`APPROVED ou DENIED`), exceto em casos de erro de rede.
- **Ação do App**: Deve exibir o response_code e a mensagem amigável retornada pelo SDK.

```mermaid
sequenceDiagram
    autonumber
    participant App as App (PDV/Mobile)
    participant SDK as Muninn SDK
    participant Sidecar as 🛡️ Bifrost Gateway
    
    Note over App, SDK: Início da Venda
    App->>SDK: Authorize(Amount=100.00)
    
    SDK->>SDK: 1. Seleciona Célula (Heimdall)<br/>2. Criptografa (panToken)<br/>3. Assina (mTLS)

    SDK->>Sidecar: POST /authorize (Deadline: 15s)
    
    rect rgb(240, 248, 255)
        Note right of SDK: Processamento no Server...
        Sidecar-->>SDK: 200 OK (Response Payload)
    end
    
    SDK->>SDK: Valida Assinatura da Resposta

    alt Transação Aprovada
        SDK-->>App: Result: APPROVED (Code: 00)
    else Transação Negada (Lógica)
        SDK-->>App: Result: DENIED (Code: 51 - Saldo Insuficiente)
    end
```

### 6.2 O Fluxo de Timeout (A "Regra dos 15 Segundos")

Este é o cenário mais crítico para a integridade financeira. O Bifrost impõe um Hard Deadline de 15 segundos para a resposta de autorização.

- **O Evento**: Se o Adquirente não responder dentro de 15s, o Gateway encerra a conexão com o SDK (`504 Gateway Timeout`), mas o processo pode continuar vivo no backend ("Ghost Transaction").
- **Responsabilidade do App**: Deve tratar a exceção `TIMEOUT_INDETERMINATE` exibindo uma mensagem neutra (ex: "Sem resposta do servidor. Verifique o extrato."). Não assuma que a venda falhou.
- **Garantia do Sistema**: O backend Bifrost detectará a orfandade da transação. Se a resposta chegar tardiamente (ex: aos 20s) como "Aprovada", o sistema disparará automaticamente um estorno (Void) para garantir que o cliente não seja cobrado.

```mermaid
sequenceDiagram
    autonumber
    participant App as App
    participant SDK as Muninn SDK
    participant Gateway as 🛡️ Bifrost Gateway

    App->>SDK: Authorize(Amount=50.00)
    SDK->>Gateway: POST /authorize (Timeout=15s)
    
    Note right of Gateway: 🕒 Relógio do Gateway conta até 15s...
    
    par Lado do Cliente (Desistência)
        Note right of Gateway: 15s Esgotado sem resposta do Adquirente.
        Gateway--xSDK: 504 Gateway Timeout
        SDK->>SDK: Trata Erro de Rede
        SDK-->>App: Exception: TIMEOUT_INDETERMINATE
        Note over App: App deve exibir:<br/>"Erro de comunicação.<br/>Verifique extrato ou tente novamente."
    and Lado do Servidor (Limpeza)
        Note right of Gateway: O Bifrost detecta a resposta tardia (20s)<br/>e executa o estorno automático (Void)<br/>para não cobrar o cliente.
    end
```

### 6.3 Fluxo de Cancelamento/Estorno (Iniciado pelo Merchant)

O fluxo de cancelamento (Void) é utilizado para estornar transações aprovadas. Diferente da autorização, este fluxo prioriza a consistência; o SDK só confirma o sucesso após validação do Adquirente.

- **Idempotência:** O App pode tentar cancelar a mesma venda múltiplas vezes. Se já estiver cancelada, o SDK retornará um erro de conflito (`409 Conflict`) informando o estado atual, o que deve ser tratado como "Sucesso Lógico" pela UI.
- **Timeout no Cancelamento:** Se ocorrer timeout neste fluxo, o estado final é desconhecido. O App deve instruir o usuário a consultar o relatório de vendas posteriormente.

```mermaid
sequenceDiagram
    autonumber
    participant App as App
    participant SDK as Muninn SDK
    participant Gateway as 🛡️ Bifrost Gateway

    Note over App: Lojista seleciona venda no histórico
    App->>SDK: Cancel(PaymentID="PAY-123")
    
    SDK->>Gateway: POST /cancel (mTLS)
    
    alt Sucesso no Cancelamento
        Gateway-->>SDK: 200 OK (Status: CANCELED)
        SDK-->>App: Sucesso: "Venda Estornada"
    else Erro (Já cancelada ou Negada)
        Gateway-->>SDK: 409 Conflict (Already Reversed)
        SDK-->>App: Erro: "Transação já estornada anteriormente"
    else Timeout no Cancelamento
        Gateway--xSDK: 504 Timeout
        SDK-->>App: "Solicitação enviada. Verifique status depois."
        Note right of SDK: O Bifrost garante a eventual consistência<br/>do cancelamento via retentativas internas.
    end
```

### 6.4 Desfazimento Técnico (Erro no PDV/Impressora)

Este fluxo ocorre quando a transação é aprovada pelo Bifrost (200 OK), mas o PDV falha em concluir a etapa local (ex: falha na impressora, erro na gravação fiscal ou crash do aplicativo).

- **Regra de Ouro:** Se o PDV não consegue entregar o comprovante ou o produto, ele DEVE chamar o método cancel() imediatamente, passando o motivo do erro.
- **Retry Automático:** O SDK deve garantir que esse pedido de desfazimento chegue ao servidor. Se houver falha de rede neste momento, o SDK deve persistir a intenção e tentar novamente (Background Queue).

```mermaid
sequenceDiagram
    autonumber
    participant App as App (PDV)
    participant SDK as Muninn SDK
    participant Gateway as 🛡️ Bifrost Gateway

    Note over App, Gateway: Cenário: Venda Aprovada, mas PDV falhou

    App->>SDK: Authorize(Amount=50.00)
    SDK->>Gateway: POST /authorize
    Gateway-->>SDK: 200 OK (Status: APPROVED, PayID: 123)
    SDK-->>App: Sucesso (Transação Aprovada)

    rect rgb(255, 230, 230)
        Note right of App: ⚠️ CRITICAL ERROR ⚠️<br/>Impressora sem papel ou Travada.
        App->>App: Catch Exception
    end

    Note over App: O App inicia o desfazimento automático
    App->>SDK: Reverse(PaymentID="123", Reason="PRINTER_ERROR")

    SDK->>Gateway: POST /reverse (Reason: TECHNICAL_FAILURE)
    
    alt Sucesso no Desfazimento
        Gateway-->>SDK: 200 OK (Reversed)
        SDK-->>App: Desfazimento Confirmado
        Note over App: App exibe: "Erro na impressão.<br/>Venda estornada automaticamente."
    else Falha de Rede no Desfazimento
        Gateway--xSDK: Timeout / Network Error
        Note over SDK: SDK salva em fila persistente<br/>para retentar em background.
        SDK-->>App: Accepted (Will Retry)
    end
```

## X. Interface Pública (Contrato)

```typescript
interface MuninnClient {
  authorize(req: AuthorizeRequest): Promise<AuthorizeResponse>;
  confirm(req: ConfirmRequest): Promise<ConfirmResponse>;
  cancel(req: CancelRequest): Promise<CancelResponse>;
}

type AuthorizeRequest = {
  merchantId: string;
  amount: number;
  panToken: string; // Opaque E2EE Blob
  idempotencyKey: string; // UUID v4
};

type AuthorizeResponse = {
  paymentId: string;
  approved: boolean;
  responseCode: string; // ISO Code
  processedByCell: string; // Debug Info
};
```

## Z. Dependências Explícitas

- SDK depende de Heimdall (Topologia/Segurança) e Huginn (Transacional).
- SDK deve embarcar a Chave Pública do Heimdall (rotação via App Store update).
- SDK não contém regras de negócio (parcelamento, juros).
- SDK depende de Svalinn para Onboarding e Renovação de Certificados.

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

- **Integridade:** O token deve possuir um **MAC (Message Authentication Code)** ou assinatura digital para garantir que não foi alterado em trânsito (Man-in-the-Middle).
- **Formato:** O `panToken` deve ser tratado como uma string única. O SDK não deve tentar fazer "parse" ou concatenação manual de partes dele.
- **Rotação de Chaves:** Utiliza-se **DUKPT (Derived Unique Key Per Transaction)**. Cada transação gera uma chave de criptografia nova, garantindo que, se uma chave for comprometida, as transações passadas e futuras continuam seguras (*Forward Secrecy*).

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
