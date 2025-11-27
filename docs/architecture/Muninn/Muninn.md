---
id: muninn-smart-sdk
title: Muninn
type: Client-SDK-Spec
version: 2.1.0
compatibility: ["huginn-v2.1", "heimdall-v2.1"]
tech_stack:
  [
    "Kotlin (Android)",
    "Swift (iOS)",
    "C++ (POS)",
    "Java",
    ".NET",
    "Node.js",
    "Go",
  ]
domain: Edge-Integration
owners: ["Bifrost SDK Team"]
status: Draft
---

## Histórico de Versões

| Versão | Data       | Autor             | Descrição                                                                                                                                              |
| ------ | ---------- | ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 2.1.0  | 2025-11-27 | Bifrost Architect | Refatoração completa para o Golden Template. Adição de ADRs 01-09. Inclusão de analogia mitológica. Preservação de tabelas EMV e detalhes de panToken. |

# 📦 Muninn

**Tipo:** Biblioteca de Software (Smart SDK)
**Versão:** 2.1.0 (Thin Client & Smart Routing)
**Plataformas:** Mobile (Android/iOS), POS (Linux/Proprietário) e Backend.
**Status:** Draft

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo               | Definição                                                                                                                        |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| **Muninn**          | O "Mensageiro". SDK inteligente que roda no dispositivo do cliente, responsável por coleta de dados e roteamento (CSLB).         |
| **Smart SDK**       | Cliente oficial que executa lógica de roteamento e segurança na borda, removendo complexidade do backend.                        |
| **CSLB**            | _Client‑Side Load Balancing_. O cliente decide para qual servidor (UBC) enviar a requisição, eliminando Load Balancers centrais. |
| **Heimdall**        | O "Vigia". Serviço que fornece o Mapa de Topologia assinado digitalmente para o SDK.                                             |
| **Seed Node**       | Endereço DNS Regional (ex: `seed-br.bifrost.io`) que resolve via GeoDNS para múltiplos Load Balancers de emergência.             |
| **Idempotency‑Key** | Chave única (UUID v4) gerada no dispositivo para garantir "Exactly-Once Delivery" em caso de retries.                            |
| **panToken**        | O envelope criptografado (E2EE) contendo os dados sensíveis do cartão. O SDK não tem a chave para abri-lo.                       |
| **Svalinn**         | Serviço de PKI que emite o certificado digital do dispositivo durante o Onboarding.                                              |
| **Secure Enclave**  | Hardware seguro do celular/POS onde a chave privada é gerada e armazenada.                                                       |

---

## 1. Sumário Executivo

O **Muninn** é a única porta de entrada para a plataforma Bifrost.

> **Nota Mitológica:** Na mitologia nórdica, Muninn é um dos corvos de Odin, representando a "Memória". Ele voa pelo mundo coletando informações e as traz de volta ao deus. Analogamente, este SDK é o agente que viaja até o dispositivo do cliente, coleta os dados da transação e "lembra" o caminho de volta para casa (Topologia), garantindo que a informação chegue ao destino correto.

O SDK foi desenhado sob o princípio de **"Thin Client, Fat Backend"**: ele é leve, seguro e focado em transporte. Ele coleta apenas os dados dinâmicos da jornada (o "quê" e o "quanto"), enquanto toda a inteligência estática (regras de negócio, taxas, cadastro) reside no backend. Além disso, ele implementa o padrão **Client-Side Load Balancing (CSLB)**, eliminando a necessidade de Load Balancers de Hardware centralizados e reduzindo a latência do primeiro salto.

---

## 2. Stack Tecnológico

O Muninn é agnóstico de plataforma, mas possui implementações nativas para garantir performance e acesso a hardware seguro.

| Domínio         | Componente               | Tecnologia / Padrão                  | Justificativa Arquitetural                                                                                   |
| :-------------- | :----------------------- | :----------------------------------- | :----------------------------------------------------------------------------------------------------------- |
| **Core**        | **Lógica de Roteamento** | **Shared C++ Core / Kotlin / Swift** | Lógica unificada de CSLB e tratamento de mapas para garantir comportamento idêntico em todas as plataformas. |
| **Segurança**   | **Criptografia**         | **E2EE (DUKPT)**                     | O dado do cartão nasce criptografado no hardware e só é aberto no HSM do Adquirente.                         |
|                 | **Identidade**           | **mTLS (X.509)**                     | Autenticação mútua obrigatória. A chave privada nunca sai do Secure Enclave do dispositivo.                  |
| **Rede**        | **Protocolo**            | **HTTP/2 + Protobuf**                | Multiplexação e payload binário compacto para redes móveis instáveis (3G/4G).                                |
| **Resiliência** | **Fallback**             | **DNS Seed List**                    | Lista de sementes DNS hardcoded para bootstrapping em caso de falha da CDN.                                  |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A construção do Muninn é guiada por decisões fundamentais (ADRs) que garantem segurança e disponibilidade na borda:

1.  **Thin Client ([ADR-01]):** O SDK deve ser "burro" em regras de negócio e "inteligente" em infraestrutura. Ele não calcula taxas nem valida parcelamento; ele apenas entrega o payload.
2.  **Client-Side Load Balancing ([ADR-02]):** O SDK é responsável por escolher a Célula (UBC) de destino baseada no mapa do Heimdall, removendo o SPOF do Load Balancer central.
3.  **Zero Trust na Borda ([ADR-03]):** O dispositivo não é confiável. Toda comunicação deve ser assinada e criptografada via mTLS com chaves rotacionadas periodicamente.

### 3.2 Diagrama de Fluxo de Dados (Thin Client)

Para garantir segurança e minimizar o tráfego de rede, o SDK envia apenas os **dados de jornada**.

```mermaid
flowchart LR
    subgraph Physical_Layer ["Camada Física - POS/Pinpad"]
        direction TB
        A["Chip EMV / NFC"] -- "Lê Tags & Criptografa" --> B("E2EE Block")
        C["Teclado"] -- "Digita Valor" --> D("Amount")
        E["Menu"] -- "Seleciona" --> F("Product: Credit/Debit")
    end

    subgraph SDK_Layer ["Muninn SDK"]
        B --> P1("pan_token")
        D --> P2("amount")
        F --> P3("product")
        G{"Config Local"} -- "Injeta" --> P4("merchant_id")
        G -- "Injeta" --> P5("device_id")
        H{"Gerador UUID"} -- "Cria" --> P6("idempotency_key")
    end

    Physical_Layer --> SDK_Layer
```

**O que o SDK NÃO envia (Está no Backend):**

- Dados cadastrais do Merchant (CNPJ, Endereço).
- Regras de parcelamento ou taxas.
- Chaves de Adquirente.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Arquitetura de Roteamento (Via Heimdall)

O SDK não consulta o Gateway para saber onde conectar. Ele consulta o Heimdall (CDN) para obter um Mapa de Topologia assinado.

#### Algoritmo de CSLB (Client-Side Load Balancing)

Ao receber o mapa, o Muninn deve implementar a seguinte lógica de seleção:

1.  **Validação:** Verificar assinatura (`integrity.signature`) usando a Chave Pública embarcada no binário do SDK. Se inválida, descartar e entrar em Panic Mode.
2.  **Home First:** Tentar sempre a `home_cell` (Sticky Session por design).
3.  **Failover:** Em caso de erro de rede (Timeout/5xx), iterar sobre `spare_cells` na ordem da lista.
4.  **Sticky Context:** Ao mudar para uma Spare Cell, adicionar o header `x-failover-origin: {Home-Cell-ID}` para avisar o backend que ele precisa buscar dados de outra região (Blind Reversal).

### 4.2 Fluxo de Inicialização e Segurança

Este fluxo demonstra como o SDK utiliza o Mapa do Heimdall para encontrar o endereço e a Identidade do Svalinn para abrir a porta.

```mermaid
sequenceDiagram
    participant SDK as "Muninn SDK"
    participant CDN as "Heimdall (CDN)"
    participant UBC1 as "UBC-01 (Home)"
    participant Sidecar as "🛡️ Ingress/Sidecar"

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

### 4.3 Ciclo de Vida da Identidade (Auto-Rotation)

O SDK deve monitorar a validade do seu próprio certificado e renová-lo automaticamente.

- **Check:** A cada inicialização ou diariamente em background.
- **Threshold:** Se `validity < 30 days`.
- **Action:** O SDK gera um novo par de chaves e chama `Svalinn.RotateIdentity()`, usando o certificado atual (ainda válido) para autenticar a requisição de renovação.

---

## 5. Resiliência e Bootstrapping

### 5.1 Infraestrutura de Seed (DNS Rotativo)

O Muninn possui uma lista de **Root Hints** (DNS Records, ex: `seed.bifrost.io`) que apontam para a infraestrutura de emergência. Diferente da versão anterior, não usamos IPs fixos (Hardcoded) para permitir a mitigação de DDoS via troca de DNS (Sinkhole).

### 5.2 Proteção Anti-Thundering Herd (Jitter Obrigatório)

Em caso de falha massiva da CDN, milhões de dispositivos tentarão o fallback simultaneamente. Para evitar um DDoS autoinfligido nos Seed Nodes, o uso de Jitter é **obrigatório**.

1. **Random Wait (Jitter):** Antes de realizar a requisição HTTP ao Seed Node, o SDK **DEVE** dormir por um período aleatório entre 0 e 5000ms.
   - `Thread.sleep(Random.next(0, 5000))`
2. **Exponential Backoff:** Se o Seed Node falhar, as retentativas devem seguir a fórmula:
   - `Delay = min(Base * (2 ^ Attempt), MaxDelay) + Jitter`
   * Ex: 2s -> 4s -> 8s -> 16s (Max).

#### Fluxo de Bootstrapping com Jitter

```mermaid
flowchart TD
    Start("Falha CDN (5xx/Timeout)") --> Jitter["Calcula Jitter (0-5s)"]
    Jitter --> Sleep["Dorme (Thread.sleep)"]
    Sleep --> SeedList["Lê Seed List (DNS)"]

    SeedList --> TrySeed{"Tenta Seed Node"}

    TrySeed -- "Sucesso (200 OK)" --> Validate{"Assinatura Válida?"}
    TrySeed -- "Falha" --> Backoff["Backoff Exponencial (2^N)"]

    Backoff --> MaxRetry{"Max Retries?"}
    MaxRetry -- "Não" --> TrySeed
    MaxRetry -- "Sim" --> Panic["🔥 Panic Mode (Sem Rede)"]

    Validate -- "Sim" --> Success("✅ Bootstrapped")
    Validate -- "Não" --> Panic
```

---

## 6. Governança e Operação

### 6.1 Tratamento de Dados Sensíveis (panToken)

O SDK trata o `panToken` como um **blob opaco**. Ele não possui as chaves para abrir esse envelope e não deve tentar interpretá-lo. Isso reduz o escopo PCI-DSS da aplicação cliente.

### 6.2 Idempotência

O SDK **DEVE** gerar uma `idempotency_key` (UUID v4) única para cada intenção de pagamento. Se houver um erro de rede e o SDK fizer um retry automático, a **mesma chave** deve ser enviada, garantindo que o backend processe a venda apenas uma vez (Exactly-Once Delivery).

---

## 7. Observabilidade e Telemetria

O SDK opera em ambiente hostil (dispositivo do cliente). A telemetria é vital para distinguir "erro de rede" de "bug do SDK".

### 7.1 Métricas do SDK (Client-Side)

| Métrica                           | Tipo      | Descrição                                                                         |
| :-------------------------------- | :-------- | :-------------------------------------------------------------------------------- |
| `sdk_initialization_time_ms`      | Histogram | Tempo desde o `init()` até o SDK estar pronto (Mapa baixado + Chaves carregadas). |
| `sdk_topology_fetch_success_rate` | Gauge     | Taxa de sucesso no download do mapa (CDN vs Seed).                                |
| `sdk_transaction_latency_ms`      | Histogram | Latência percebida pelo App (do `authorize()` até a resposta).                    |
| `sdk_security_violation_count`    | Counter   | Tentativas de uso com Root/Jailbreak ou falha de assinatura.                      |

### 7.2 Logs de Auditoria (Local)

O SDK deve logar eventos críticos para debug, mas **NUNCA** dados sensíveis (PAN, CVV, Senha).

```json
// Exemplo de Log Seguro (Logcat/Console)
{
  "level": "DEBUG",
  "component": "MuninnSDK",
  "event": "TopologyUpdate",
  "details": {
    "source": "CDN",
    "version": "v56",
    "latency_ms": 120
  }
}
```

---

## 8. Interface Pública (Contrato)

A interface do SDK é simples e orientada a promessas/callbacks. Abaixo exemplos nas principais linguagens.

### 8.1 TypeScript (React Native / Node)

```typescript
interface MuninnClient {
  authorize(req: AuthorizeRequest): Promise<AuthorizeResponse>;
  confirm(req: ConfirmRequest): Promise<ConfirmResponse>;
  cancel(req: CancelRequest): Promise<CancelResponse>;
}
```

### 8.2 Kotlin (Android)

```kotlin
interface MuninnClient {
    suspend fun authorize(req: AuthorizeRequest): Result<AuthorizeResponse>
    suspend fun confirm(req: ConfirmRequest): Result<ConfirmResponse>
}

data class AuthorizeRequest(
    val merchantId: String,
    val amount: Long,
    val panToken: String, // Opaque Blob
    val idempotencyKey: UUID
)
```

### 8.3 Swift (iOS)

```swift
protocol MuninnClient {
    func authorize(req: AuthorizeRequest) async throws -> AuthorizeResponse
    func confirm(req: ConfirmRequest) async throws -> ConfirmResponse
}

struct AuthorizeRequest {
    let merchantId: String
    let amount: Int64
    let panToken: String // Opaque Blob
    let idempotencyKey: UUID
}
```

---

## 9. Dependências Explícitas

O Muninn é a ponta da lança, mas depende de uma cadeia de confiança para operar:

| Componente | Dependência         | Criticidade | Impacto da Falha                    | Mitigação                                            |
| :--------- | :------------------ | :---------- | :---------------------------------- | :--------------------------------------------------- |
| **Muninn** | **Heimdall**        | **Crítica** | Falha na descoberta de rotas.       | **Seed Nodes:** Fallback para DNS regional.          |
| **Muninn** | **Svalinn**         | **Crítica** | Falha no Onboarding (Certificados). | **Cache Local:** Usa certificado antigo até expirar. |
| **Muninn** | **Hardware Seguro** | **Crítica** | Falha na criptografia (Keystore).   | **Panic:** O App não inicia sem segurança.           |

---

## 10. Registros de Decisão Arquitetural (ADRs)

Abaixo estão as decisões formais que fundamentam a arquitetura do Muninn.

| ID           | Título                         | Impacto neste Componente                                                                     |
| :----------- | :----------------------------- | :------------------------------------------------------------------------------------------- |
| **[ADR-01]** | **Thin Client Strategy**       | Define que o SDK não contém regras de negócio, apenas coleta e transporte.                   |
| **[ADR-02]** | **Client-Side Load Balancing** | Remove a dependência de Load Balancers centrais, delegando o roteamento ao SDK.              |
| **[ADR-03]** | **Zero Trust (mTLS)**          | Impõe autenticação mútua para todas as conexões, exigindo gestão de certificados no cliente. |
| **[ADR-04]** | **Offline First (Parcial)**    | Define o comportamento do SDK em cenários de falha de rede (Store & Forward limitado).       |
| **[ADR-05]** | **Jitter & Backoff**           | Torna obrigatório o uso de aleatoriedade em retries para evitar Thundering Herd.             |
| **[ADR-06]** | **DNS Seed List**              | Define o mecanismo de bootstrapping via DNS rotativo em vez de IPs fixos.                    |
| **[ADR-07]** | **Key Rotation (Auto)**        | Estabelece que o SDK é responsável por renovar suas próprias credenciais antes que expirem.  |
| **[ADR-08]** | **Idempotency Key**            | Exige a geração de UUIDs únicos por transação para garantir consistência no backend.         |
| **[ADR-09]** | **Opaque panToken**            | Proíbe o SDK de tentar ler ou manipular dados sensíveis do cartão; apenas transporte.        |

---

## Anexo A: Especificação do Campo panToken (E2EE Blob)

O campo panToken é um envelope criptográfico opaco gerado pelo Kernel do dispositivo (Pinpad/POS) no momento da leitura do cartão. O SDK não possui a chave para abrir este envelope; ele apenas o transporta.

### Estrutura Lógica (Conceitual)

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

### Detalhamento dos Campos Internos (`panToken`)

A tabela abaixo descreve o que reside dentro do bloco criptografado. A segurança do Bifrost depende que estes dados **nunca** trafeguem fora deste campo.

| Grupo de Dados          | Campo                     | Descrição Técnica                                                                                                                                                                                                                                                                                                       |
| :---------------------- | :------------------------ | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **1. Gestão de Chaves** | `KSN` (Key Serial Number) | **(Público)** Identificador único da chave derivada usada nesta transação específica (Padrão DUKPT). Permite ao HSM do adquirente saber qual chave usar para descriptografar.                                                                                                                                           |
|                         | `Encr. Type`              | **(Público)** Algoritmo utilizado (ex: `AES-256-GCM` ou `TDES-DUKPT`).                                                                                                                                                                                                                                                  |
| **2. Dados do Cartão**  | `Track 2` (Trilha 2)      | A string magnética completa ou equivalente do chip. Contém o PAN, Validade, Service Code (101/201) e CVV1/iCVV.                                                                                                                                                                                                         |
| **3. Chip EMV (Tags)**  | `EMV Blob`                | Um sub-container TLV contendo as tags críticas para validação do criptograma pelo emissor:<br>• `9F26`: Application Cryptogram (ARQC)<br>• `9F27`: Cryptogram Info Data<br>• `95`: Terminal Verification Results (TVR)<br>• `9B`: Transaction Status Information (TSI)<br>• `82`: Application Interchange Profile (AIP) |
| **4. Senha (Opcional)** | `PIN Block`               | Bloco de senha criptografado (ISO Format 4), presente apenas em transações de débito online com senha.                                                                                                                                                                                                                  |

### Tabela Mestra de Tags EMV (Data Dictionary)

Esta tabela lista os objetos de dados (Tags) essenciais que compõem o payload EMV processado pelo Bifrost. Estas tags devem estar presentes no TLV dentro do `panToken` para garantir a aceitação global.

| Tag (Hex)                          | Nome do Dado (Elemento)               | Descrição Técnica                                                                                            | Contexto / Bandeira                 |
| :--------------------------------- | :------------------------------------ | :----------------------------------------------------------------------------------------------------------- | :---------------------------------- |
| **Transacional (Dinâmico)**        |                                       |                                                                                                              |                                     |
| `9F02`                             | Amount, Authorized                    | Valor da transação (numérico, sem separadores). Ex: `000000001050` ($10.50).                                 | **Global**                          |
| `9F03`                             | Amount, Other                         | Valor secundário (ex: Cashback ou Taxa de saque).                                                            | Global                              |
| `5F2A`                             | Transaction Currency Code             | Código da moeda ISO 4217 (Ex: `986` para BRL).                                                               | Global                              |
| `9A`                               | Transaction Date                      | Data da transação no formato `YYMMDD`.                                                                       | Global                              |
| `9F21`                             | Transaction Time                      | Hora da transação no formato `HHMMSS`.                                                                       | Global                              |
| `9C`                               | Transaction Type                      | Código do tipo de processamento (Ex: `00` Compra, `01` Saque).                                               | Global                              |
| `9F41`                             | Transaction Sequence Counter          | Contador sequencial do chip (aumenta a cada uso). Vital para detectar clonagem.                              | Global                              |
| **Identificação do Cartão**        |                                       |                                                                                                              |                                     |
| `5A`                               | Application PAN                       | O número do cartão. Deve estar mascarado ou criptografado.                                                   | Global                              |
| `5F24`                             | Application Expiration Date           | Data de validade (`YYMMDD`).                                                                                 | Global                              |
| `5F34`                             | PAN Sequence Number (PSN)             | Identifica se é a 1ª ou 2ª via do cartão (ex: `00`, `01`).                                                   | Global                              |
| `5F20`                             | Cardholder Name                       | Nome do portador.                                                                                            | Global                              |
| `84`                               | AID (Dedicated File Name)             | Identificador da aplicação (Ex: `A0000000031010` = Visa Credit). Define a bandeira.                          | Global (Define a Rede)              |
| **Segurança e Risco (Crítico)**    |                                       |                                                                                                              |                                     |
| `9F26`                             | Application Cryptogram (AC)           | O criptograma (ARQC/TC) gerado pela chave secreta do chip. **O dado mais importante.**                       | Global                              |
| `9F27`                             | Cryptogram Info Data (CID)            | Indica o tipo de criptograma gerado (Aprovado, Recusado ou Online).                                          | Global                              |
| `95`                               | Terminal Verification Results (TVR)   | Bit-map indicando falhas (ex: Senha errada, Data inválida, Offline forçado).                                 | Global                              |
| `9B`                               | Transaction Status Info (TSI)         | Indica quais funções de risco foram executadas (ex: Autenticação do Cartão, CVM).                            | Global                              |
| `82`                               | App Interchange Profile (AIP)         | Indica as capacidades do cartão (ex: Se suporta SDA/DDA, se pede senha).                                     | Global                              |
| `9F10`                             | Issuer Application Data (IAD)         | Dados proprietários do emissor para validar o criptograma no Host.                                           | **Formato varia por Bandeira**      |
| **Terminal e Capacidades**         |                                       |                                                                                                              |                                     |
| `9F33`                             | Terminal Capabilities                 | O que o terminal suporta (Chip, Tarja, Senha, Assinatura).                                                   | Global (Crítico p/ **Mastercard**)  |
| `9F1A`                             | Terminal Country Code                 | Código do país do terminal (Ex: `076` para Brasil).                                                          | Global                              |
| `9F35`                             | Terminal Type                         | Tipo do ambiente (ex: `22` = Atendente, `14` = ATM).                                                         | Global                              |
| `9F06`                             | AID (Terminal)                        | O AID que o terminal selecionou para processar.                                                              | Global                              |
| **Tags Específicas / Contactless** |                                       |                                                                                                              |                                     |
| `9F66`                             | Terminal Transaction Qualifiers (TTQ) | Bit-map específico para ditar regras em transações Contactless (ex: Pede senha online?).                     | **Visa / Amex / Elo** (Contactless) |
| `9F6E`                             | Form Factor Indicator                 | Indica se é um cartão físico, celular (Apple Pay) ou Relógio.                                                | **Visa / Discover**                 |
| `9F6C`                             | Card Transaction Qualifiers (CTQ)     | Versão do cartão para o TTQ.                                                                                 | **Visa / Amex**                     |
| `9F5B`                             | DSDOL                                 | Lista de objetos para geração de script seguro.                                                              | **Mastercard** (M/Chip)             |
| `DFxx`                             | Tags Proprietárias do Kernel          | Tags que começam com `DF` (ex: `DF01`, `DF8F`) são definidas pelo fabricante do Kernel (ex: PayPass Kernel). | Varia por Kernel                    |

## Apêndice: Recomendações de Remoção

| Seção Original           | Motivo da Recomendação                                                                     | Ação Tomada                                                                |
| ------------------------ | ------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------- |
| Exemplo de Uso (Java)    | Detalhes de implementação específicos de linguagem podem ficar desatualizados rapidamente. | Mantido como pseudo-código genérico na seção 4.2.                          |
| Detalhamento de panToken | Informação de baixo nível que o SDK não deve manipular (Opaque Blob).                      | Movido para Anexo A para referência, mas mantendo a diretriz de opacidade. |
