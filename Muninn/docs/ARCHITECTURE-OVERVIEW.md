---
id: muninn-smart-sdk
title: Muninn
type: Client-SDK-Spec
version: 3.0.0 (Bifrost Chain Architecture)
compatibility: ["huginn-v3.0", "heimdall-v3.0", "svalinn-v3.0"]
tech_stack:
  [
    "Kotlin (Android)",
    "Swift (iOS)",
    "C++17 (Shared Core)",
    "TypeScript (Node.js SDK)",
    "Go (Backend SDK)",
  ]
domain: Edge-Integration
owners: ["Bifrost SDK Team"]
status: Final
---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                             |
| :----- | :--------- | :-------------------- | :-------------------------------------------------------------------- |
| 3.1.0  | 2026-02-06 | Technical Writer (AI) | Refatoração estrutural, inclusão de diagramas SDK/PoA e links de ADR. |
| 3.0.0  | 2026-01-09 | Technical Writer (AI) | Definição da arquitetura Thin Client e Client-Side Load Balancing.    |
| 2.0.0  | 2025-11-20 | Bifrost Architect     | Versão inicial com suporte a EMV e NFC.                               |

**Versão:** 3.0.0 (Bifrost Chain Architecture)
**Plataformas:** Mobile (Android/iOS), PoA (Linux/Proprietário) e Backend.
**Status:** Final
**Papel:** Smart SDK (cliente), com roteamento client-side, failover,
idempotência e telemetria.

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo               | Definição                                                                                                                        |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| **Muninn**          | O "Mensageiro". SDK inteligente que roda no dispositivo do cliente, responsável por coleta de dados e roteamento (CSLB).         |
| **Smart SDK**       | Cliente oficial que executa lógica de `muninn-router` e `muninn-security` na borda, removendo complexidade do backend.           |
| **CSLB**            | _Client‑Side Load Balancing_. O cliente decide para qual servidor (UBC) enviar a requisição, eliminando Load Balancers centrais. |
| **Heimdall**        | O "Vigia". Serviço que fornece o Mapa de Topologia assinado digitalmente para o SDK.                                             |
| **Seed Node**       | Endereço DNS Regional (ex: `seed-br.bifrost.io`) que resolve via GeoDNS para múltiplos Load Balancers de emergência.             |
| **Idempotency‑Key** | Chave única (UUID v4) gerada no dispositivo para garantir "Exactly-Once Delivery" em caso de retries.                            |
| **panToken**        | O envelope criptografado (E2EE) contendo os dados sensíveis do cartão. O SDK não tem a chave para abri-lo.                       |
| **Svalinn**         | Serviço de PKI que emite o certificado digital do dispositivo durante o Onboarding.                                              |
| **Secure Enclave**  | Hardware seguro do celular/PoA onde a chave privada é gerada e armazenada.                                                       |
| **UBC**             | **Unified Business Cell**. Unidade de infraestrutura isolada (Pod) que processa transações.                                      |
| **Blind Reversal**  | Estorno "às cegas" enviado para uma Célula de Failover quando a Célula Home está offline.                                        |
| **Panic Mode**      | Estado de erro crítico onde o SDK bloqueia operações por falta de segurança ou conectividade mínima.                             |
| **Store & Forward** | Mecanismo de persistência local para reenvio posterior de transações (limitado a confirmações/estornos).                         |
| **Sticky Session**  | Preferência do SDK por manter a conexão com a `Home Cell` para maximizar o hit ratio de cache no backend.                        |
| **Topology Map**    | JSON assinado pelo Heimdall contendo a lista de Cells disponíveis para o Merchant.                                               |
| **Home Cell**       | Célula primária atribuída ao Merchant pelo Heimdall.                                                                             |
| **Spare Cell**      | Célula de backup para onde o SDK deve migrar em caso de falha da Home Cell.                                                      |

---

## 1. Sumário Executivo

O **Muninn** é a única porta de entrada para a plataforma Bifrost.

> **Nota Mitológica:** Na mitologia nórdica, Muninn é um dos corvos de Odin,
> representando a "Memória". Ele voa pelo mundo coletando informações e as traz
> de volta ao deus. Analogamente, este SDK é o agente que viaja até o
> dispositivo do cliente, coleta os dados da transação e "lembra" o caminho de
> volta para casa (Topologia), garantindo que a informação chegue ao destino
> correto.

O SDK foi desenhado sob o princípio de **"Thin Client, Fat Backend"**: ele é
leve, seguro e focado em transporte. Ele coleta apenas os dados dinâmicos da
jornada (o "quê" e o "quanto"), enquanto toda a inteligência estática (regras de
negócio, taxas, cadastro) reside no backend. Além disso, ele implementa o padrão
**Client-Side Load Balancing (CSLB)**, eliminando a necessidade de Load
Balancers de Hardware centralizados e reduzindo a latência do primeiro salto.

---

## 2. Stack Tecnológico

O Muninn é agnóstico de plataforma, mas possui implementações nativas para
garantir performance e acesso a hardware seguro.

| Domínio         | Componente          | Tecnologia / Padrão                       | Justificativa Arquitetural                                                                                                |
| :-------------- | :------------------ | :---------------------------------------- | :------------------------------------------------------------------------------------------------------------------------ |
| **Core**        | **`muninn-router`** | **Shared C++ Core / Kotlin / Swift**      | Lógica unificada de CSLB e tratamento de mapas para garantir comportamento idêntico em todas as plataformas.              |
| **Segurança**   | **Criptografia**    | **E2EE (AES-256-GCM / DUKPT)**            | O dado do cartão nasce criptografado no hardware e só é aberto no HSM do Adquirente. [INFERIDO - Padrão de Mercado]       |
|                 | **Identidade**      | **mTLS (TLS 1.3 / X.509)**                | Autenticação mútua obrigatória. A chave privada (ECDSA P-256) nunca sai do Secure Enclave. [INFERIDO - Padrão de Mercado] |
| **Rede**        | **Protocolo**       | **HTTP/2 (RFC 7540) + Protobuf (proto3)** | Multiplexação e payload binário compacto para redes móveis instáveis (3G/4G).                                             |
| **Resiliência** | **Fallback**        | **DNS Seed List**                         | Lista de sementes DNS hardcoded para bootstrapping em caso de falha da CDN.                                               |

### Contratos de Compatibilidade (Muninn 2.2.0)

Muninn 2.2.0 é testado e suportado com a seguinte matriz de componentes da
plataforma:

- **Heimdall 3.0.0** (origin/CDN)
- **Svalinn 3.0.0** (cert/CRL)
- **Bifrost 3.0.0** (contrato 3.0+)

Implementações fora dessa matriz são consideradas **best-effort** e podem não
receber suporte pleno em produção.

### 2.1 Artefatos Distribuídos

O Muninn é distribuído como um conjunto de bibliotecas nativas para diferentes
plataformas:

| Nome do Artefato | Linguagem  | Plataforma Alvo       | Responsabilidade                                                          | Origem / ADR |
| :--------------- | :--------- | :-------------------- | :------------------------------------------------------------------------ | :----------- |
| `muninn-android` | Kotlin     | Android (PoA/Mobile)  | SDK nativo para terminais Android e Apps. Implementa CSLB, mTLS e Jitter. | `Muninn.md`, |
| `muninn-ios`     | Swift      | iOS (Mobile)          | SDK nativo para iPhones/iPads (Tap to Pay).                               | `Muninn.md`, |
| `muninn-pos-cpp` | C++17      | Linux Embarcado (PoA) | SDK de alta performance para terminais PoA legados ou RTOS.               | `Muninn.md`, |
| `muninn-node`    | TypeScript | Backend (Node.js)     | SDK para integrações Server-to-Server (E-commerce).                       | `Muninn.md`, |
| `muninn-go`      | Go         | Backend (Go)          | SDK para serviços internos ou parceiros Go.                               | `Muninn.md`, |

### 2.2 Detalhamento dos Componentes

Para clarificar o funcionamento interno do SDK, dividimos sua arquitetura em
quatro módulos lógicos principais:

#### 1. Muninn Runtime (The Agent)

- **Nome Técnico:** `muninn-runtime`
- **Papel:** Interface Pública e Ciclo de Vida.
- **Responsabilidade:** Ponto único de contato para o App (`MuninnClient`).
  Gerencia a inicialização, o thread pool e o estado global do SDK.
- **Por que existe:** Abstrai a complexidade interna, oferecendo uma API simples
  e Thread-Safe para o desenvolvedor do App.

#### 2. Muninn Router (The Navigator)

- **Nome Técnico:** `muninn-router`
- **Papel:** Motor de decisão CSLB (Client-Side Load Balancing).
- **Responsabilidade:** Mantém o mapa de topologia em memória, seleciona a
  melhor Cell (Home vs Spares) e aplica estratégias de Retry e Jitter.
- **Por que existe:** Elimina a necessidade de Load Balancers centrais,
  reduzindo latência e custo.

#### 3. Muninn Security (The Guard)

- **Nome Técnico:** `muninn-security`
- **Papel:** Gestor de Identidade e Criptografia.
- **Responsabilidade:** Gerencia o par de chaves (Secure Enclave), realiza o
  handshake mTLS com o Yggdrasil Sidecar e valida as assinaturas digitais do
  Heimdall.
- **Por que existe:** Garante que o dispositivo seja autenticado e que ninguém
  adultere as rotas (Zero trust na borda).

#### 4. Muninn Journal (The Safe)

- **Nome Técnico:** `muninn-journal`
- **Papel:** Persistência, Idempotência e **Verificação**.
- **Responsabilidade:** Garante que cada transação tenha um ID único
  (`idempotency_key`) e armazena **Recibos Criptográficos (Merkle Proofs)**
  retornados pelo backend.
- **Por que existe:** Previne cobranças duplicadas e permite que o cliente
  **prove** que pagou, mesmo se o Stamp original desaparecer.

### 2.3 Bibliotecas e SDKs Internos

| Nome da Lib             | Linguagem | Propósito                                                              | Origem |
| :---------------------- | :-------- | :--------------------------------------------------------------------- | :----- |
| `boringssl` / `openssl` | C/C++     | Primitivas criptográficas para mTLS e validação de assinatura do mapa. |        |

### 2.4 Mobile Integrity & Attestation

Para garantir que o SDK rode apenas em ambientes seguros, utilizamos mecanismos
nativos de **Remote Attestation**.

- **Android:** Integração com **Play Integrity API**. O SDK valida o
  `integrityToken` antes do handshake. Dispositivos com root, bootloader
  desbloqueado ou emuladores não-assinados são rejeitados (`REJECT_RISK`).
- **iOS:** Uso de **DeviceCheck / App Attest**. Garante que o App é autêntico e
  foi assinado pela Apple, prevenindo versões "re-signed" rodando em jailbreak.

> [!SECURITY] > **Chaves de Hardware:** A chave privada mTLS é gerada dentro do
> **Android Keystore (StrongBox)** ou **Secure Enclave (iOS)** com a flag
> `setUserAuthenticationRequired(true)`. Isso torna a exportação da chave
> matematicamente impossível.

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

A construção do Muninn é guiada por decisões fundamentais (ADRs) que garantem
segurança e disponibilidade na borda:

1. **Thin Client (ADR-SDK-001):** O SDK deve ser "burro" em regras de negócio e
   "inteligente" em infraestrutura. Ele não calcula taxas nem valida
   parcelamento; ele apenas entrega o payload.
2. **Client-Side Load Balancing (ADR-SDK-002):** O SDK é responsável por
   escolher a Célula (UBC) de destino baseada no mapa do Heimdall, removendo o
   SPOF do Load Balancer central.
3. **Zero Trust na Borda (ADR-SDK-003):** O dispositivo não é confiável. Toda
   comunicação deve ser assinada e criptografada via mTLS com chaves
   rotacionadas periodicamente.

### 3.1.1 Armazenamento Local (`muninn-journal`)

O SDK utiliza armazenamento local seguro para garantir performance de boot e
resiliência:

| Nome Lógico      | Tipo           | Engine          | Papel                                                                                                         |
| :--------------- | :------------- | :-------------- | :------------------------------------------------------------------------------------------------------------ |
| `topology-cache` | **Local File** | JSON / SQLite   | **Cache:** Armazena o último mapa de topologia válido para boot rápido.                                       |
| `offline-queue`  | **Local File** | Encrypted Queue | **Resiliência:** (Opcional) Fila de transações para envio posterior em caso de falha total (Store & Forward). |

### Diagrama de Contexto (C4 Nível 1)

Visão de alto nível das interações do Muninn com o ecossistema Bifrost.

```mermaid
graph TB
    Person["Merchant / Cardholder"]
    System["📱 Muninn SDK"]

    subgraph Bifrost_Cloud ["Bifrost Cloud"]
        Heimdall["🔭 Heimdall (CDN)"]
        Svalinn["🛡️ Svalinn (PKI)"]
        UBC["☁️ UBC (Backend)"]
    end

    External["🏦 Adquirente (HSM)"]

    Person -- "Usa App" --> System
    System -- "1. Baixa Mapa" --> Heimdall
    System -- "2. Renova Cert" --> Svalinn
    System -- "3. Processa Tx" --> UBC
    UBC -- "4. Descriptografa" --> External
```

### 3.2 Diagrama de Fluxo de Dados (Thin Client)

Para garantir segurança e minimizar o tráfego de rede, o SDK envia apenas os
**dados de jornada**.

```mermaid
flowchart LR
    subgraph Physical_Layer ["Camada Física - PoA/Pinpad"]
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

### 3.3 Diagrama de Containers (Muninn SDK Internals)

Detalhe da composição modular do SDK e suas interações locais.

```mermaid
C4Container
    title Muninn SDK Internals (Thin Client)

    Container_Boundary(device, "Device (Mobile/PoA)") {
        Container(app, "Host App", "Native", "Aplicação do Parceiro/Lojista.")

        Container_Boundary(sdk, "Muninn SDK Types") {
            Component(runtime, "Muninn Runtime", "Kotlin/Swift/C++", "API Pública e Thread Management.")
            Component(router, "Muninn Router", "C++ Core", "Lógica CSLB e Seleção de Célula.")
            Component(security, "Muninn Security", "Native KeyStore", "Gestão de Chaves e Assinatura.")
            Component(journal, "Muninn Journal", "SQLite/File", "Idempotência e Storage Offline.")
        }

        ComponentDb(enclave, "Secure Enclave", "Hardware", "Armazenamento da Chave Privada (Não exportável).")
    }

    System_Ext(heimdall, "Heimdall CDN", "Public Internet")
    System_Ext(ingress, "Bifrost Ingress", "mTLS Gateway")

    Rel(app, runtime, "Call Methods", "In-Proc")
    Rel(runtime, router, "Get Route", "In-Proc")
    Rel(router, journal, "Check Idempotency", "In-Proc")
    Rel(security, enclave, "Sign Payload", "JNI/FFI")

    Rel(router, heimdall, "1. Get Map", "HTTPS/443")
    Rel(router, ingress, "2. Post Transaction", "mTLS/443")
```

**O que o SDK NÃO envia (Está no Backend):**

- Dados cadastrais do Merchant (CNPJ, Endereço).
- Regras de parcelamento ou taxas.
- Chaves de Adquirente.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.0 Fluxo de Onboarding (Primeiro Uso)

> **Pré-requisito:** O Merchant já deve ter sido cadastrado no Vanir (via
> Portal/Admin) pelo time de backoffice. O Admin cria o Merchant e o Keycloak
> gera um `ActivationCode` que é enviado ao lojista por e-mail/SMS.

Antes de processar qualquer transação, o SDK deve estabelecer uma identidade
segura. Este processo ocorre na primeira inicialização ou após um reset de
fábrica.

1. **User Input:** O lojista digita o `ActivationCode` recebido por e-mail/SMS
   no aplicativo.
2. **Key Generation:** O SDK solicita ao Secure Enclave a geração de um par de
   chaves (ECC P-256).
3. **CSR Request:** O SDK cria um CSR (Certificate Signing Request) e o envia
   para o Svalinn junto com o `ActivationCode`.
4. **Certificate Issue:** O Svalinn valida o código com o Keycloak, confirma o
   status do Merchant no Vanir e emite um certificado X.509 (validade: definida
   pela política do Svalinn).
5. **Storage:** O SDK armazena o certificado e a chave privada (nunca
   exportável) no Keystore seguro.

> [!NOTE] > **Fluxo Completo:** Para ver o fluxo de onboarding completo,
> incluindo a criação do Merchant no backoffice e o provisionamento da célula
> (UBC) sob demanda, consulte a seção 6.2 do documento Bifrost.md.

### 4.1 Arquitetura de Roteamento (Via Heimdall) ()

O SDK não consulta o Gateway para saber onde conectar. Ele consulta o Heimdall
(CDN) para obter um Mapa de Topologia assinado.

#### Algoritmo de CSLB (Client-Side Load Balancing)

Ao receber o mapa, o Muninn deve implementar a seguinte lógica de seleção:

1. **Validação ():** Verificar assinatura (`integrity.signature`) usando a Chave
   Pública embarcada no binário do SDK. Se inválida, descartar e entrar em Panic
   Mode.
2. **Home First:** Tentar sempre a `home_cell` (Sticky Session por design).
3. **Failover:** Em caso de erro de rede (Timeout/5xx), iterar sobre
   `spare_cells` na ordem da lista.
4. **Sticky Context:** Ao mudar para uma Spare Cell, adicionar o header
   `x-failover-origin: {Home-Cell-ID}` para avisar o backend que ele precisa
   buscar dados de outra região (Blind Reversal).

> [!NOTE]
> Durante failover para uma Spare Cell, a transação original pode não estar lá.
> O SDK deve enviar o **Merkle Proof** armazenado no Journal junto com o pedido
> de estorno (Blind Reversal Verificado).

#### Schema do Mapa de Topologia (`M123.json`)

Exemplo anotado do arquivo JSON baixado do Heimdall:

```json
{
  "meta": {
    "version": "v56",
    "ttl_seconds": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "UBC-01",
    "endpoint": "https://br-south.bifrost.io",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "UBC-02",
      "endpoint": "https://br-north.bifrost.io",
      "priority": 1
    }
  ],
  "integrity": {
    "alg": "ES256", // ECDSA P-256
    "kid": "key-br-v1",
    "signature": "MEUCIQ...", // Assinatura digital do payload
    "issued_at": "2023-10-27T10:00:00Z",
    "expires_at": "2023-10-27T11:00:00Z"
  }
}
```

### 4.2 Fluxo de Inicialização e Segurança

Este fluxo demonstra como o SDK utiliza o Mapa do Heimdall para encontrar o
endereço e a Identidade do Svalinn para abrir a porta.

> [!NOTE]
> Este fluxo corresponde à Fase 2 e Fase 3 de Bifrost §6.2 (Onboarding de
> Tenant), do ponto de vista do cliente.

```mermaid
sequenceDiagram
    participant SDK as "Muninn SDK"
    participant CDN as "Heimdall (CDN)"
    participant UBC1 as "UBC-01 (Home)"
    participant Sidecar as "🛡️ Ingress/Yggdrasil Sidecar"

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
    Note right of SDK: **Nota:** O "Sidecar" referenciado nos diagramas é o **Yggdrasil Sidecar** (Backend),<br/>não um componente do SDK. O SDK conecta diretamente ao Ingress.

    SDK->>Sidecar: POST /authorize (mTLS)Payload Assinado)
    Sidecar->>UBC1: Forward (gRPC Local)
    UBC1-->>SDK: 200 OK (Approved)
```

### 4.3 Ciclo de Vida da Identidade (Auto-Rotation)

O SDK deve monitorar a validade do seu próprio certificado e renová-lo
automaticamente.

- **Check:** A cada inicialização ou diariamente em background.
- **Threshold:** Se `validity < 30 days`.
- **Action:** O SDK gera um novo par de chaves e chama
  `Svalinn.RotateIdentity()`, usando o certificado atual (ainda válido) para
  autenticar a requisição de renovação.

#### Máquina de Estados do Certificado

```mermaid
stateDiagram-v2
    [*] --> Uninitialized
    Uninitialized --> Valid : Onboarding Success

    Valid --> NearExpiry : Check Daily (Validity < 30d)
    NearExpiry --> Rotating : Trigger Rotation

    Rotating --> Valid : Success (New Cert)
    Rotating --> Error : Network Fail
    Error --> Rotating : Retry (Backoff)

    Valid --> Expired : Validity < 0
    Expired --> [*] : Panic (Re-Onboarding Required)
```

#### Sequência de Auto-Rotation

```mermaid
sequenceDiagram
    participant SDK as "Muninn SDK"
    participant Enclave as "Secure Enclave"
    participant Svalinn as "Svalinn (PKI)"

    Note over SDK: Trigger: Validity < 30 days
    SDK->>Enclave: GenerateKeyPair(ECC P-256)
    Enclave-->>SDK: Public Key

    SDK->>SDK: Create CSR (Signed with OLD Key)

    SDK->>Svalinn: POST /rotate (CSR + Old Cert)
    Svalinn-->>SDK: 200 OK (New Certificate)

    SDK->>Enclave: Store New Certificate
    SDK->>SDK: Update Trust Store
    SDK->>SDK: Update Trust Store
```

### 4.4 Integração PoA/Pinpad (Fluxo Físico)

Demonstração de como o kernel EMV interage com o SDK.

```mermaid
sequenceDiagram
    participant Pinpad as "📟 Kernel EMV"
    participant SDK as "📱 Muninn SDK"
    participant Ingress as "☁️ Gateway"

    Note over Pinpad: Inserção do Cartão
    Pinpad->>Pinpad: Offline Auth & PIN Entry
    Pinpad->>Pinpad: Encrypt PAN (DUKPT/RSA)

    Pinpad->>SDK: Send IsoMessage (Tag 5F34/57 Encrypted)

    SDK->>SDK: Wrap in panToken (E2AE)
    SDK->>SDK: Attach Meta (DeviceId, Location)

    SDK->>Ingress: ProcessTransaction(panToken)
    Ingress-->>SDK: Approved (00)

    SDK-->>Pinpad: Display Success
    Pinpad->>Pinpad: Print Receipt
```

### 4.5 Atualização de CRL (Lista de Revogação)

Como o SDK garante que não confia em Gateways comprometidos.

```mermaid
flowchart LR
    Boot((Start)) --> CheckCache{Cache CRL < 24h?}

    CheckCache -- "Sim" --> UseCache[Usa Local]
    CheckCache -- "Não" --> Download[GET heimdall/crl.pem]

    Download --> Validate["Verifica Assinatura (Root CA)"]
    Validate -- "Inválida" --> Panic[Panic Mode]
    Validate -- "Válida" --> UpdateDB[Atualiza SQLite]

    UseCache --> Connect[Inicia Handshake mTLS]
    UpdateDB --> Connect
```

---

## 5. Resiliência e Bootstrapping

### 5.1 Infraestrutura de Seed (DNS Rotativo)

O Muninn possui uma lista de **Root Hints** (DNS Records, ex: `seed.bifrost.io`)
que apontam para a infraestrutura de emergência. Diferente da versão anterior,
não usamos IPs fixos (Hardcoded) para permitir a mitigação de DDoS via troca de
DNS (Sinkhole).

### 5.2 Proteção Anti-Thundering Herd (Jitter Obrigatório)

Em caso de falha massiva da CDN, milhões de dispositivos tentarão o fallback
simultaneamente. Para evitar um DDoS autoinfligido nos Seed Nodes, o uso de
Jitter é **obrigatório**.

1. **Random Wait (Jitter):** Antes de realizar a requisição HTTP ao Seed Node, o
   SDK **DEVE** dormir por um período aleatório entre 0 e 5000ms.
   - `Thread.sleep(Random.next(0, 5000))`
2. **Exponential Backoff:** Se o Seed Node falhar, as retentativas devem seguir
   a fórmula:
   - `Delay = min(Base * (2 ^ Attempt), MaxDelay) + Jitter`
   - Ex: 2s -> 4s -> 8s -> 16s (Max).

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

### 5.3 Timeouts e Thresholds

Para garantir a responsividade e evitar travamentos, o SDK impõe limites
estritos de tempo:

| Parâmetro                | Valor Recomendado | Descrição                                                               |
| :----------------------- | :---------------- | :---------------------------------------------------------------------- |
| **CDN Connect Timeout**  | `3000ms`          | Tempo máximo para estabelecer conexão TCP/TLS com a CDN.                |
| **Seed Connect Timeout** | `5000ms`          | Tempo maior para Seed Nodes, pois podem estar sob carga ou longe.       |
| **Transaction Timeout**  | `15000ms`         | Tempo total (incluindo retries) para desistir da transação.             |
| **Max Retries**          | `3`               | Número máximo de tentativas de failover antes de desistir (Panic Mode). |
| **Jitter Range**         | `0-5000ms`        | Atraso aleatório obrigatório antes de conectar aos Seed Nodes.          |

---

## 6. Diagramas Dinâmicos (Safe-Mode)

### Bootstrapping com Jitter (Cache → CDN → Seed)

```mermaid
flowchart LR
    Local["Cache Local (24h)"]
    CDN["CDN (TTL 60s)"]
    Seed["Seed Nodes"]
    Panic["Panic Mode"]

    Local -- "Hit" --> Local
    Local -- "Miss" --> CDN
    CDN -- "200 OK" --> Local
    CDN -- "5xx/Timeout" --> Seed
    Seed -- "200 OK" --> Local
    Seed -- "Falha" --> Panic
```

#### Auto-Rotação de Certificado com Grace

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "Muninn SDK"
    participant Enclave as "Secure Enclave"
    participant Svalinn as "Svalinn"
    participant Heimdall as "Heimdall/CDN"

    SDK->>SDK: Check expiry (<30d)
    SDK->>Enclave: GenerateKeyPair
    SDK->>Svalinn: RotateIdentity(CSR) mTLS old cert
    Svalinn-->>SDK: NewCert (Policy TTL)
    SDK->>SDK: Install NewCert (keep old during grace)
    Heimdall-->>SDK: CRL/Key updates (grace 24h)
```

#### CSLB Failover com Verificação Merkle (Verified Blind Reversal)

Se o Stamp A morre após aprovar, mas antes de confirmar ao cliente, o SDK vai ao
Stamp B.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "Muninn SDK"
    participant Home as "UBC-Home (Morta)"
    participant Spare as "UBC-Spare (Viva)"
    participant Ledger as "Global Ledger"

    SDK->>Home: POST /authorize
    Home-->>SDK: 200 OK (Proof={Hash: 0xAbc, Path: [...]})

    Note over Home: Stamp Home Morre!

    SDK->>Home: POST /cancel (Timeout)
    Home--xSDK: 500 Connection Refused

    SDK->>Spare: POST /cancel (SignedProof + FailoverHeader)

    Spare->>Ledger: Verify(Proof.RootHash)
    Ledger-->>Spare: Valid (Block #500)

    Spare-->>SDK: 200 OK (Estornado com Segurança)
```

#### Store & Forward (Resiliência Offline)

Mecanismo para garantir que transações capturadas offline sejam enviadas quando
a conectividade retornar.

```mermaid
stateDiagram-v2
    [*] --> Idle

    state "Captura Offline" as Offline {
        Idle --> Authorizing : Sem Rede
        Authorizing --> Queued : Store(Tx)
    }

    state "Sincronização" as Sync {
        Queued --> Uploading : Rede Restaurada
        Uploading --> Confirmed : 200 OK
        Uploading --> Error : 5xx
        Error --> Queued : Retry (Backoff)
    }

    Confirmed --> Idle : Remove from Queue
```

## 7. Governança e Operação

### 7.1 Tratamento de Dados Sensíveis (panToken)

O SDK trata o `panToken` como um **blob opaco**. Ele não possui as chaves para
abrir esse envelope e não deve tentar interpretá-lo. Isso reduz o escopo PCI-DSS
da aplicação cliente.

### 7.2 Idempotência ()

O SDK **DEVE** gerar uma `idempotency_key` (UUID v4) única para cada intenção de
pagamento. Se houver um erro de rede e o SDK fizer um retry automático, a
**mesma chave** deve ser enviada, garantindo que o backend processe a venda
apenas uma vez (Exactly-Once Delivery).

### 7.3 Política de Versionamento Semântico

O Muninn segue estritamente o **Semantic Versioning (SemVer 2.0)**:

- **Major (v2.0.0):** Mudanças que quebram a API pública (ex: mudar assinatura
  do `authorize`).
- **Minor (v2.1.0):** Novas funcionalidades compatíveis (ex: suporte a PIX).
- **Patch (v2.1.1):** Correções de bugs e segurança (ex: atualização de
  certificado raiz).

### 7.4 Ciclo de Suporte

Mantemos suporte ativo para as versões **N-2** (Current, Previous, Legacy).
Versões mais antigas entram em _End-of-Life (EOL)_ e podem ser bloqueadas pelo
Heimdall se apresentarem riscos de segurança.

### 7.5 Processo de Deprecação

Features obsoletas seguem um ciclo de 6 meses:

1. **Announcement:** Aviso nos logs e documentação.
2. **Soft-Block:** Retorno de _Warning_ em ambiente de Sandbox.
3. **Hard-Block:** Remoção da feature em nova Major Version.

---

## 8. Observabilidade e Telemetria

O SDK opera em ambiente hostil (dispositivo do cliente). A telemetria é vital
para distinguir "erro de rede" de "bug do SDK".

### 8.1 Métricas do SDK (Client-Side)

| Métrica                           | Tipo      | Descrição                                                                         |
| :-------------------------------- | :-------- | :-------------------------------------------------------------------------------- |
| `sdk_initialization_time_ms`      | Histogram | Tempo desde o `init()` até o SDK estar pronto (Mapa baixado + Chaves carregadas). |
| `sdk_topology_fetch_success_rate` | Gauge     | Taxa de sucesso no download do mapa (CDN vs Seed).                                |
| `sdk_transaction_latency_ms`      | Histogram | Latência percebida pelo App (do `authorize()` até a resposta).                    |
| `sdk_security_violation_count`    | Counter   | Tentativas de uso com Root/Jailbreak ou falha de assinatura.                      |

### 8.2 Logs de Auditoria (Local)

O SDK deve logar eventos críticos para debug, mas **NUNCA** dados sensíveis
(PAN, CVV, Senha).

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

### 8.3 Objetivos de Nível de Serviço (SLOs)

| Métrica                           | SLI  | SLO Target | Ação se Violado                                     |
| --------------------------------- | ---- | ---------- | --------------------------------------------------- |
| `sdk_initialization_time_ms`      | P99  | < 2000ms   | Investigar performance da CDN e tamanho do payload. |
| `sdk_topology_fetch_success_rate` | Taxa | > 99.5%    | Ativar Seed Fallback e investigar CDN.              |
| `sdk_transaction_error_rate`      | Taxa | < 0.1%     | Investigar conectividade e bugs no SDK.             |

---

## 9. Interface Pública (Contrato)

A interface do SDK é simples e orientada a promessas/callbacks. Abaixo exemplos
nas principais linguagens.

### 9.1 TypeScript (React Native / Node)

```typescript
interface MuninnClient {
  authorize(req: AuthorizeRequest): Promise<AuthorizeResponse>;
  confirm(req: ConfirmRequest): Promise<ConfirmResponse>;
  cancel(req: CancelRequest): Promise<CancelResponse>;
}
```

### 9.2 Kotlin (Android)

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

### 9.3 Swift (iOS)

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

### 9.4 Especificação do Campo panToken (E2EE Blob)

O campo panToken é um envelope criptográfico opaco gerado pelo Kernel do
dispositivo (Pinpad/PoA) no momento da leitura do cartão. O SDK não possui a
chave para abrir este envelope; ele apenas o transporta.

#### Estrutura Lógica (Conceitual)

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

#### Detalhamento dos Campos Internos (`panToken`)

A tabela abaixo descreve o que reside dentro do bloco criptografado. A segurança
do Bifrost depende que estes dados **nunca** trafeguem fora deste campo.

| Grupo de Dados          | Campo                     | Descrição Técnica                                                                                                                                                                                                                                                                                                       |
| :---------------------- | :------------------------ | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **1. Gestão de Chaves** | `KSN` (Key Serial Number) | **(Público)** Identificador único da chave derivada usada nesta transação específica (Padrão DUKPT). Permite ao HSM do adquirente saber qual chave usar para descriptografar.                                                                                                                                           |
|                         | `Encr. Type`              | **(Público)** Algoritmo utilizado (ex: `AES-256-GCM` ou `TDES-DUKPT`).                                                                                                                                                                                                                                                  |
| **2. Dados do Cartão**  | `Track 2` (Trilha 2)      | A string magnética completa ou equivalente do chip. Contém o PAN, Validade, Service Code (101/201) e CVV1/iCVV.                                                                                                                                                                                                         |
| **3. Chip EMV (Tags)**  | `EMV Blob`                | Um sub-container TLV contendo as tags críticas para validação do criptograma pelo emissor:<br>• `9F26`: Application Cryptogram (ARQC)<br>• `9F27`: Cryptogram Info Data<br>• `95`: Terminal Verification Results (TVR)<br>• `9B`: Transaction Status Information (TSI)<br>• `82`: Application Interchange Profile (AIP) |
| **4. Senha (Opcional)** | `PIN Block`               | Bloco de senha criptografado (ISO Format 4), presente apenas em transações de débito online com senha.                                                                                                                                                                                                                  |

#### Tabela Mestra de Tags EMV (Data Dictionary)

Esta tabela lista os objetos de dados (Tags) essenciais que compõem o payload
EMV processado pelo Bifrost. Estas tags devem estar presentes no TLV dentro do
`panToken` para garantir a aceitação global.

| Tag (Hex)                          | Nome do Dado (Elemento)               | Descrição Técnica                                                                        | Contexto / Bandeira                 |
| :--------------------------------- | :------------------------------------ | :--------------------------------------------------------------------------------------- | :---------------------------------- |
| **Transacional (Dinâmico)**        |                                       |                                                                                          |                                     |
| `9F02`                             | Amount, Authorized                    | Valor da transação (numérico, sem separadores). Ex: `000000001050` ($10.50).             | **Global**                          |
| `9F03`                             | Amount, Other                         | Valor secundário (ex: Cashback ou Taxa de saque).                                        | Global                              |
| `5F2A`                             | Transaction Currency Code             | Código da moeda ISO 4217 (Ex: `986` para BRL).                                           | Global                              |
| `9A`                               | Transaction Date                      | Data da transação no formato `YYMMDD`.                                                   | Global                              |
| `9F21`                             | Transaction Time                      | Hora da transação no formato `HHMMSS`.                                                   | Global                              |
| `9C`                               | Transaction Type                      | Código do tipo de processamento (Ex: `00` Compra, `01` Saque).                           | Global                              |
| `9F41`                             | Transaction Sequence Counter          | Contador sequencial do chip (aumenta a cada uso). Vital para detectar clonagem.          | Global                              |
| **Identificação do Cartão**        |                                       |                                                                                          |                                     |
| `5A`                               | Application PAN                       | O número do cartão. Deve estar mascarado ou criptografado.                               | Global                              |
| `5F24`                             | Application Expiration Date           | Data de validade (`YYMMDD`).                                                             | Global                              |
| `5F34`                             | PAN Sequence Number (PSN)             | Identifica se é a 1ª ou 2ª via do cartão (ex: `00`, `01`).                               | Global                              |
| `5F20`                             | Cardholder Name                       | Nome do portador.                                                                        | Global                              |
| `84`                               | AID (Dedicated File Name)             | Identificador da aplicação (Ex: `A0000000031010` = Visa Credit). Define a bandeira.      | Global (Define a Rede)              |
| **Segurança e Risco (Crítico)**    |                                       |                                                                                          |                                     |
| `9F26`                             | Application Cryptogram (AC)           | O criptograma (ARQC/TC) gerado pela chave secreta do chip. **O dado mais importante.**   | Global                              |
| `9F27`                             | Cryptogram Info Data (CID)            | Indica o tipo de criptograma gerado (Aprovado, Recusado ou Online).                      | Global                              |
| `95`                               | Terminal Verification Results (TVR)   | Bit-map indicando falhas (ex: Senha errada, Data inválida, Offline forçado).             | Global                              |
| `9B`                               | Transaction Status Info (TSI)         | Indica quais funções de risco foram executadas (ex: Autenticação do Cartão, CVM).        | Global                              |
| `82`                               | App Interchange Profile (AIP)         | Indica as capacidades do cartão (ex: Se suporta SDA/DDA, se pede senha).                 | Global                              |
| `9F10`                             | Issuer Application Data (IAD)         | Dados proprietários do emissor para validar o criptograma no Host.                       | **Formato varia por Bandeira**      |
| **Terminal e Capacidades**         |                                       |                                                                                          |                                     |
| `9F33`                             | Terminal Capabilities                 | O que o terminal suporta (Chip, Tarja, Senha, Assinatura).                               | Global (Crítico p/ **Mastercard**)  |
| `9F1A`                             | Terminal Country Code                 | Código do país do terminal (Ex: `076` para Brasil).                                      | Global                              |
| `9F35`                             | Terminal Type                         | Tipo do ambiente (ex: `22` = Atendente, `14` = ATM).                                     | Global                              |
| `9F06`                             | AID (Terminal)                        | O AID que o terminal selecionou para processar.                                          | Global                              |
| **Tags Específicas / Contactless** |                                       |                                                                                          |                                     |
| `9F66`                             | Terminal Transaction Qualifiers (TTQ) | Bit-map específico para ditar regras em transações Contactless (ex: Pede senha online?). | **Visa / Amex / Elo** (Contactless) |
| `9F6E`                             | Form Factor Indicator                 | Indica se é um cartão físico, celular (Apple Pay) ou Relógio.                            | **Visa / Discover**                 |

| `9F6C` | Card Transaction Qualifiers (CTQ) | Versão do cartão para o TTQ. | **Visa / Amex** |
| `9F5B` | DSDOL | Lista de objetos para geração de script seguro. | **Mastercard** (M/Chip) |
| `DFxx` | Tags Proprietárias do Kernel | Tags que começam com `DF` (ex: `DF01`, `DF8F`) são definidas pelo fabricante do Kernel (ex: PayPass Kernel). | Varia por Kernel |

### 9.5 Schemas de Resposta (Protobuf Definitions)

#### AuthorizeResponse

```protobuf
message AuthorizeResponse {
  enum Status {
    APPROVED = 0;
    DECLINED = 1;
    ERROR = 2;
  }

  Status status = 1;
  string authorization_code = 2; // Código da Adquirente (ex: "123456")
  string network_response = 3;   // Mensagem amigável (ex: "Transação Aprovada")

  repeated string errors = 4;    // Lista de erros não-bloqueantes
  map<string, string> metadata = 5; // Dados extras (NSU, Data, etc)

  // Prova criptográfica de inclusão no bloco
  MerkleProof proof = 6;
}

message MerkleProof {
    bytes root_hash = 1;
    repeated bytes siblings = 2;
    int64 block_height = 3;
}
```

#### ErrorResponse

```protobuf
message ErrorResponse {
  string code = 1;      // Código de erro interno (ex: "MUNINN_001")
  string message = 2;   // Mensagem técnica (ex: "Certificate Expired")
  bool retryable = 3;   // Se true, o SDK pode tentar novamente

  map<string, string> details = 4; // Contexto adicional
}
```

### 9.6 Códigos de Erro do SDK

| Código       | Mensagem             | Ação Recomendada                                                 |
| :----------- | :------------------- | :--------------------------------------------------------------- |
| `MUNINN_001` | Certificate Expired  | Forçar renovação de identidade (Svalinn).                        |
| `MUNINN_002` | Topology Invalid     | Assinatura do mapa inválida. Tentar Seed Node.                   |
| `MUNINN_003` | Network Unreachable  | Verificar conexão internet (Panic Mode se persistir).            |
| `MUNINN_004` | Security Violation   | Dispositivo com Root/Jailbreak detectado. Bloquear App.          |
| `MUNINN_005` | Idempotency Conflict | Reutilização de chave para valores diferentes. Gerar nova chave. |

---

## 10. Dependências Explícitas

O Muninn é a ponta da lança, mas depende de uma cadeia de confiança para operar:

| Componente | Dependência         | Criticidade | Impacto da Falha                  | Mitigação                                  | Origem |
| :--------- | :------------------ | :---------- | :-------------------------------- | :----------------------------------------- | :----- |
| **Muninn** | **Hardware Seguro** | **Crítica** | Falha na criptografia (Keystore). | **Panic:** O App não inicia sem segurança. | -      |

---

## 11. Registros de Decisão Arquitetural (ADRs)

<!-- markdownlint-disable MD013 -->

| ID          | Nome                 | Descrição                                                                      | Justificativa                                                                                      |
| :---------- | :------------------- | :----------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------- |
| ADR-SDK-001 | **Thin Client**      | SDK focado em transporte seguro e telemetria, sem regras de negócio complexas. | Facilita a portabilidade entre plataformas (Android/iOS/PoA/Web) e centraliza a lógica no backend. |
| ADR-SDK-002 | **Client-Side LB**   | O SDK decide para qual Cell enviar a transação com base no mapa do Heimdall.   | Elimina o gargalo e custo de Load Balancers de hardware centrais.                                  |
| ADR-SDK-003 | **Zero Trust Edge**  | Todo dispositivo deve ter identidad (mTLS) e validar o servidor.               | A rede pública (4G/WiFi) é hostil e insegura por definição.                                        |
| ADR-SDK-004 | **Map Integrity**    | O Mapa de Topologia deve ser assinado digitalmente (ECDSA) pelo Heimdall.      | Previne ataques de Man-in-the-Middle ou DNS Spoofing redirecionando para servidores falsos.        |
| ADR-SDK-005 | **Topology Fetch**   | Download de arquivo JSON estático via CDN com cache agressivo.                 | Simples, escalável e barato de distribuir globalmente.                                             |
| ADR-SDK-006 | **Seed Nodes**       | Uso de DNS rotativo para lista de servidores de bootstrapping de emergência.   | Garante recuperação se a CDN principal cair.                                                       |
| ADR-SDK-007 | **Jitter & Backoff** | Uso obrigatório de atraso aleatório em retries.                                | Previne ataque DDoS autoinfligido (Thundering Herd) após falhas massivas.                          |
| ADR-SDK-008 | **Idempotency Key**  | Geração de UUID v4 no cliente para cada intenção de transação.                 | Garante consistência (Exactly-Once) mesmo com retries de rede.                                     |
| ADR-SDK-009 | **Opaque panToken**  | O SDK trata dados de cartão como blob criptografado sem tentar ler.            | Reduz o escopo PCI do aplicativo integrador.                                                       |
| ADR-SDK-010 | **Auto-Enrollment**  | Fluxo automatizado de geração de chaves e CSR no dispositivo.                  | Escala a emissão de identidades sem intervenção manual para milhões de devices.                    |
| ADR-SDK-011 | **Panic Mode**       | Estado de bloqueio total se a segurança for violada (Root/Cert Inválido).      | Protege o ecossistema de dispositivos comprometidos.                                               |
| ADR-SDK-012 | **Auto-Rotation**    | SDK renova seu próprio certificado antes da expiração.                         | Garante continuidade operacional sem exigir update do App.                                         |

<!-- markdownlint-enable MD013 -->

### Grafo de Dependências

```mermaid
flowchart LR
    Muninn(("📱 Muninn SDK"))

    style Muninn fill:#fff,stroke:#333,stroke-width:4px

    %% Dependencies
    Heimdall["🔭 Heimdall (CDN)"]
    Svalinn["🛡️ Svalinn (PKI)"]
    SecureHW["🔒 Hardware Seguro"]
    Seeds["🌱 DNS Seeds"]

    %% Styles
    style Heimdall fill:#ffcdd2,stroke:#b71c1c
    style Svalinn fill:#ffcdd2,stroke:#b71c1c
    style SecureHW fill:#ffcdd2,stroke:#b71c1c
    style Seeds fill:#fff9c4,stroke:#fbc02d

    %% Relations
    Muninn -- "Crítica" --> Heimdall
    Muninn -- "Crítica" --> Svalinn
    Muninn -- "Crítica" --> SecureHW

    Heimdall -. "Fallback" .-> Seeds
```

---

## 12. Recomendações de Remoção

- **Legacy EMV Kernel:** Remover kernels de bandeiras descontinuadas (ex:
  Hipercard Legacy).
- **USB Support (Android):** Descontinuar suporte a conexão USB direta em favor
  de Bluetooth/BLE para pareamento.
