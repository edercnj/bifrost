---
id: svalinn-pki-service
title: Svalinn
type: Security-Spec
version: 3.0.0 (Bifrost Chain Authority)
compatibility: ["muninn-v3.0", "huginn-v3.0", "bifrost-v3.0", "vanir-v3.0"]
tech_stack:
  [
    "Java 21",
    "Quarkus 3.17.2",
    "HashiCorp Vault 1.15.4",
    "Cert-Manager 1.12.6",
    "SPIFFE/SPIRE 1.8.7",
    "YugabyteDB 2.20.2 (LTS)",
    "MinIO Global (S3-compatible, Stamp‑MGMT)",
  ]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Final
---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                          |
| :----- | :--------- | :-------------------- | :----------------------------------------------------------------- |
| 3.1.0  | 2026-02-06 | Technical Writer (AI) | Refatoração estrutural, inclusão de diagramas de Unseal e Rotação. |
| 3.0.0  | 2026-01-09 | Technical Writer (AI) | Expansão completa para suporte a Proof-of-Authority e Zero Trust.  |
| 2.0.0  | 2025-11-20 | Bifrost Architect     | Versão inicial com HashiCorp Vault e mTLS simples.                 |

## 🛡️ Svalinn

**Tipo:** Global PKI Authority / Consensus Authority (PoA)
**Versão:** 3.0.0 (Bifrost Chain Authority)
**Status:** Final
**Escopo:** Global (Control Plane)
**Responsabilidade:** Gerenciar identidades (mTLS), Autoridade de Consenso
(Proof-of-Authority) para validação de blocos, e assinatura de Regras de Negócio
(JSON).

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                   | Definição                                                                                                                                                                               |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Svalinn**             | O "Escudo". Autoridade Certificadora (CA) que emite certificados digitais para proteger a comunicação.                                                                                  |
| **mTLS**                | _Mutual TLS_. Protocolo onde Cliente e Servidor apresentam certificados X.509 para provar identidade antes de trocar dados.                                                             |
| **CSR**                 | _Certificate Signing Request_. Arquivo gerado no dispositivo contendo a Chave Pública, enviado ao Svalinn para assinatura.                                                              |
| **Secure Enclave**      | Área de hardware do dispositivo (Mobile/PoA) onde a Chave Privada é gerada e nunca sai.                                                                                                 |
| **SPIFFE ID**           | Identificador padronizado (URI) embutido no certificado (ex: `spiffe://bifrost.io/merchant/M-123/device/PoA-01`).                                                                       |
| **CRL / OCSP**          | Mecanismos de revogação para invalidar certificados comprometidos antes da expiração.                                                                                                   |
| **Shamir (SSS)**        | _Shamir's Secret Sharing_. Algoritmo criptográfico que divide um segredo (ex: Chave Mestra) em múltiplas partes distribuídas, exigindo um quórum mínimo para reconstrução (ex: 3 de 5). |
| **Offline Root CA**     | Autoridade Certificadora Raiz mantida desconectada da rede (air-gapped) para segurança máxima.                                                                                          |
| **Stamp**               | Unidade de infraestrutura padronizada (Stamp K8s) onde rodam as aplicações.                                                                                                             |
| **Heimdall**            | Serviço de descoberta global e roteamento inteligente do Bifrost.                                                                                                                       |
| **Huginn**              | O "Pensamento". Backend transacional que processa as requisições de negócio validadas pelo Svalinn.                                                                                     |
| **Vanir**               | Master Data Hub. Fonte da verdade sobre Merchants e suas permissões.                                                                                                                    |
| **SPIFFE/SPIRE**        | _Secure Production Identity Framework for Everyone_. Padrão e Runtime para identidade de cargas de trabalho (Workload Identity) em ambientes dinâmicos, usado para mTLS entre serviços. |
| **Cell ID**             | Identificador único de uma célula de negócio (ex: `cell-br-01`), embarcado no certificado como parte do SPIFFE ID.                                                                      |
| **Validator ID**        | Identidade especial emitida para um Stamp (Yggdrasil Sidecar) que lhe dá o direito de selar blocos na rede.                                                                             |
| **Release Key**         | Chave de sistema usada pelo pipeline de CI/CD (via Svalinn) para assinar pacotes de configuração (Regras JSON), garantindo integridade e autoria.                                       |
| **Consensus Authority** | Papel do Svalinn na arquitetura PoA, garantindo que apenas validadores legítimos participem da rede.                                                                                    |

---

## 1. Sumário Executivo

O **Svalinn** é o pilar de segurança **Zero Trust** do Bifrost. Ele elimina a
necessidade de tokens de sessão (JWT/OAuth2) no fluxo transacional crítico,
substituindo logins efêmeros por identidades criptográficas fortes e duradouras.

> **Nota Mitológica:** Na mitologia nórdica, Svalinn ("O Resfriador") é o escudo
> lendário que se posta diante do Sol para impedir que as montanhas e o mar
> queimem com seu calor. Analogamente, este componente é o escudo criptográfico
> que protege a plataforma Bifrost, interceptando e validando cada conexão antes
> que ela possa tocar o núcleo do sistema.

Em vez de "fazer login", cada dispositivo (SDK Muninn) e cada microserviço
possui uma identidade criptográfica forte (Certificado X.509) emitida pelo
Svalinn. Isso permite que a autenticação seja feita matematicamente na camada de
rede (Handshake TCP/TLS), removendo a latência de validação de token e
garantindo que, mesmo se o Banco de Dados de Identidade cair, as transações
continuem fluindo.

O sistema opera sob dois princípios:

1. **Identity as Perimeter**: Para tráfego de rede (mTLS).
2. **Identity as Consensus**: Para integridade de dados (Assinatura de Blocos).
   Apenas identidades autorizadas (Validators) podem escrever no Ledger Global.

---

## 2. Stack Tecnológico ()

A arquitetura de segurança utiliza componentes de mercado robustos para gestão
de chaves e segredos, evitando implementações criptográficas proprietárias
("Don't roll your own crypto").

| Domínio              | Componente           | Nome Técnico              | Tecnologia / Padrão         | Justificativa Arquitetural                                                                                  | Origem / ADR |
| :------------------- | :------------------- | :------------------------ | :-------------------------- | :---------------------------------------------------------------------------------------------------------- | :----------- |
| **Core PKI**         | **PKI Engine**       | `hashicorp-vault`         | **HashiCorp Vault v1.15+**  | Engine de segredos open-source que armazena as chaves privadas intermediárias e assina certificados.        |              |
| **Segurança Mestra** | **Unseal Mechanism** | N/A                       | **Shamir's Secret Sharing** | Mecanismo matemático para "Unseal" (início) do Vault sem dependência de hardware para disponibilidade.      |              |
| **Proteção Raiz**    | **Root Key Storage** | `vault-internal`          | **Vault (AES-256-GCM)**     | A chave Root CA fica dentro do Vault, protegida pela _Encryption Barrier_ e só acessível após Unseal.       |              |
| **Intermediate CA**  | **Service Layer**    | `svalinn-core`            | **Java 21 / Quarkus**       | Interface de negócio que valida regras (Activation Code, Fingerprint) antes de pedir ao Vault para assinar. |              |
| **Revogação**        | **Distributor**      | `svalinn-crl-distributor` | **Java 21 / Quarkus**       | Gera periodicamente a CRL a partir de Vault/DB e publica em MinIO Global (Stamp‑MGMT).                      |              |
| **Workload ID**      | **K8s Integration**  | `cert-manager`            | **K8s Operator**            | Automação de certificados para Pods internos (mTLS) integrando K8s com Vault.                               | -            |
| **Storage**          | **Audit Log**        | `svalinn-audit-db`        | **YugabyteDB 2.20.x**       | Armazena metadados de auditoria e logs de emissão com replicação multi-regional.                            | -            |
| **Protocolo**        | **Automation**       | N/A                       | **ACME v2 / SCEP RFC8894**  | Padrões de automação para renovação de certificados sem intervenção humana.                                 | -            |
| **Identity**         | **Auth Provider**    | `keycloak`                | **Keycloak v22+**           | Gestão de identidade humana para operadores e validação de códigos de ativação.                             | -            |

### 2.1 Especificações Criptográficas

| Parâmetro               | Especificação        | Justificativa                                                                         |
| :---------------------- | :------------------- | :------------------------------------------------------------------------------------ |
| **Device Keys**         | **ECDSA P-256**      | Equilíbrio ideal entre segurança e performance em dispositivos móveis/IoT.            |
| **CA Keys**             | **ECDSA P-384**      | Maior segurança para a autoridade emissora, com menor overhead que RSA 4096.          |
| **Shamir Threshold**    | **3 de 5**           | Exige comitê de 3 operadores para reconstruir a chave mestra (Unseal).                |
| **Root CA TTL**         | **20 Anos**          | Longa duração para evitar cerimônias frequentes de rotação de raiz (Air-gapped).      |
| **Intermediate CA TTL** | **5 Anos**           | Rotação planejada a cada 2-3 anos.                                                    |
| **Device Cert TTL**     | **Dynamic (Policy)** | Definido via configuração (ex: 90 dias, 24h). Permite ajuste de postura de segurança. |
| **Rotation Window**     | **Percentage Based** | Rotação acionada em % do TTL (ex: 75%). Definido pelo Svalinn Core.                   |

> **Governança de Tempo:** O Svalinn é a autoridade temporal. Datas de expiração
> solicitadas em CSRs são **ignoradas**. O Core impõe o TTL configurado na
> política.

---

## 3. Componentes e Tecnologias

O Svalinn é composto por microsserviços especializados que garantem a segurança
e a confiança da plataforma.

| Componente                  | Papel                                                               | Documentação Detalhada                                                    |
| :-------------------------- | :------------------------------------------------------------------ | :------------------------------------------------------------------------ |
| **Svalinn Core**            | **The Gatekeeper.** Interface de Emissão e Validação via gRPC.      | **👉 [svalinn-core](./components/svalinn-core.md)**                       |
| **Svalinn API**             | A interface de entrada (Gateway) para clientes externos e internos. | N/A                                                                       |
| **Svalinn CRL Distributor** | **The Town Crier.** Distribuidor de Listas de Revogação.            | **👉 [svalinn-crl-distributor](./components/svalinn-crl-distributor.md)** |
| **Svalinn Issuer**          | **Workload Identity.** Serviço (K8s) para emissão automática.       | **👉 [svalinn-issuer](./components/svalinn-issuer.md)**                   |

---

## 4. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a estrutura de confiança e os componentes que compõem o
sistema de PKI.

### 4.1 Drivers Arquiteturais

1. **Zero Trust Networking ():** Nenhuma conexão é confiável por padrão. A
   autenticação é mútua e obrigatória para todos os saltos de rede.
2. **Offline Root CA:** A chave raiz nunca toca a rede. Ela vive em um cofre
   físico e só é usada em cerimônias solenes para assinar CAs Intermediárias.
3. **Validação Descentralizada:** A verificação de identidade ocorre na borda
   (Sidecars), sem chamadas síncronas ao Svalinn, garantindo baixa latência e
   resiliência a falhas do Control Plane.

### 4.2 Visão C4 (Contexto e Containers)

#### 4.2.1 Diagrama de Contexto (Nível 1)

O Svalinn atua como a Autoridade Certificadora central, interagindo com
dispositivos, serviços internos e operadores humanos.

```mermaid
C4Context
    title Diagrama de Contexto - Svalinn PKI

    Person(operator, "Security Operator", "Guardião dos fragmentos Shamir")
    Person(merchant, "Lojista", "Solicita ativação de PoA")

    System_Boundary(bifrost_boundary, "Bifrost Platform") {
        System(svalinn, "Svalinn", "Global PKI Authority")
        System(muninn, "Muninn SDK", "Cliente que requer identidade")
        Component(ipp, "Identity Provisioner", "Go", "Injeta identidades nos Pods das Cells")
        System(huginn, "Huginn", "Serviço que valida identidade")
    }

    System_Ext(vanir, "Vanir", "Master Data Hub")
    System_Ext(keycloak, "Keycloak", "Validação de Código de Ativação")
    System_Ext(vault, "HashiCorp Vault", "Motor de Assinatura (PKI)")
    System_Ext(rabbitmq, "RabbitMQ", "Event Bus")

    Rel(merchant, muninn, "Digita Código", "UI")
    Rel(muninn, svalinn, "Envia CSR", "gRPC/mTLS")
    Rel(svalinn, keycloak, "Valida Código", "HTTPS")
    Rel(svalinn, vanir, "Valida Merchant", "gRPC")
    Rel(svalinn, vault, "Assina CSR", "Mecanismo Interno")
    Rel(svalinn, rabbitmq, "Publica Eventos", "AMQP")
    Rel(vanir, rabbitmq, "Publica Suspensão", "AMQP")
    Rel(svalinn, ipp, "Assina certs para", "gRPC/mTLS")
    Rel(ipp, huginn, "Injenta SVIDs", "K8s API")
    Rel(operator, vault, "Unseal (Shamir)", "UI/CLI")
    Rel(huginn, svalinn, "Busca CRLs", "Async")
```

#### 4.2.2 Diagrama de Containers (Nível 2)

Detalha a separação entre a lógica de negócio (Svalinn Service) e o motor
criptográfico (Vault).

```mermaid
graph TB

    subgraph Global_Region ["☁️ Global (Control Plane)"]
        Svalinn_Svc["🛡️ Svalinn Core"]
        Vault["🔐 Vault (Root/Int)"]
    end

    subgraph Engineering ["🧑‍💻 Engineering Dept"]
        Dev["Engineer"]
    end

    subgraph Stamp_Region ["🏙️ Regional Stamp"]
        Sidecar["🧭 Yggdrasil Sidecar (Validator)"]
        Huginn["🐦 Huginn"]
    end

    %% Flow 1: Validator Binding
    Sidecar -- "1. CSR (Role=Validator)" --> Svalinn_Svc
    Svalinn_Svc -- "2. Sign (Policy Check)" --> Vault
    Svalinn_Svc -- "3. Cert (Extension: CanSeal)" --> Sidecar

    %% Flow 2: Block Sealing
    Sidecar -- "4. Seal Block + Sign" --> Block["📦 Block #100"]

    %% Flow 3: Rules Publication
    Dev -- "5. Push Rules (JSON)" --> Rules["📜 Rules.json"]
    Rules -- "6. Request Sign" --> Svalinn_Svc
    Svalinn_Svc -- "7. Sign Hash" --> Vault
    Vault -- "8. Signature" --> Svalinn_Svc

    Svalinn_Svc -- "9. Publish" --> Sidecar
    Sidecar -- "10. Store & Sync" --> Huginn
```

### 4.3 Arquitetura de Consenso (Proof-of-Authority)

O Bifrost não usa mineração (Proof-of-Work). O consenso é determinístico baseado
em identidade.

1. **Emissão de Validator ID:**
    - Um novo Stamp é provisionado pelo **Sindri**.
    - O Sindri solicita ao Svalinn uma identidade de `Role=Validator`.
    - Svalinn emite um certificado X.509 com a extensão OID
      `1.3.6.1.4.1.BIFROST.VALIDATOR`.

2. **Regra de Aceite Global:**
    - O Global Ledger (immuDB) rejeita qualquer tentativa de `AppendBlock` se a
      assinatura do remetente não corresponder a um certificado válido e não
      revogado com a flag `VALIDATOR`.

#### 4.3.1 Fluxo de Emissão de Validator ID

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "🔥 Sindri (Provisioner)"
    participant Sidecar as "🧭 New Sidecar"
    participant Svalinn as "🛡️ Svalinn Core"
    participant Vault as "🔐 Vault (CA)"

    Note over Sindri, Sidecar: Provisionamento de Novo Stamp
    Sindri->>Sidecar: Boot(JoinToken)
    Sidecar->>Sidecar: Generate KeyPair (Ed25519)
    Sidecar->>Svalinn: CSR(CN=stamp-br-01, Role=VALIDATOR)

    Note over Svalinn: Validação de Autoridade
    Svalinn->>Svalinn: ValidateJoinToken(JoinToken)
    Svalinn->>Vault: Sign(CSR, Extensions=[OID_VALIDATOR])
    Vault-->>Svalinn: Certificate (X.509)

    Svalinn-->>Sidecar: Validator Certificate
    Sidecar->>Sidecar: Ready to Seal Blocks
```

1. **Governance & Revogação de Validators:**
    - Se um Stamp for comprometido, sua identidade é revogada na CRL.
    - Imediatamente, todos os outros Stamps e o Global Ledger param de aceitar
      blocos daquele Stamp. O sistema entra em "Partition Mode" para aquela
      região até a remediação.

### 4.4 Topologia de Infraestrutura

### 4.5 Matriz de Topologia (Global vs Stamp)

Como o Bifrost opera em modelo multi-stamp (clusters isolados), é crítico
distinguir onde cada peça do quebra-cabeça de segurança é executada.

| Componente              | Escopo de Execução         | Local (Stamp)                    | Papel na Arquitetura                                                                        |
| :---------------------- | :------------------------- | :------------------------------- | :------------------------------------------------------------------------------------------ |
| **Svalinn Core**        | **Global (Singleton)**     | `Stamp-MGMT`                     | Authority central. Único ponto de escrita no Vault. Valida políticas globais.               |
| **HashiCorp Vault**     | **Global (Singleton)**     | `Stamp-MGMT`                     | Engine criptográfico (PKI). O "Cofre" onde as chaves privadas das CAs Intermediárias vivem. |
| **Yggdrasil Sidecar**   | **Global (Instance)**      | `Stamp-MGMT`                     | Proxy de persistência para o Svalinn Core (Audit Logs).                                     |
| **RabbitMQ Bus**        | **Global (Singleton)**     | `Stamp-MGMT`                     | Barramento de eventos para revogação assíncrona.                                            |
| **Svalinn Issuer**      | **Regional (Distribuído)** | `Stamp-Payment`, `Stamp-Bank`... | Agente local em cada cluster de negócio. Faz a ponte K8s -> Svalinn Global.                 |
| **Svalinn Distributor** | **Global (Worker)**        | `Stamp-MGMT`                     | Gera as CRLs e faz upload para o MinIO.                                                     |
| **Heimdall**            | **Global / Edge**          | `Global CDN`                     | Cache e distribuição de conteúdo estático (CRLs) para a internet pública.                   |
| **MinIO Global**        | **Global (Storage)**       | `Stamp-MGMT`                     | Object Storage fonte da verdade para artefatos públicos (CRLs, Roots).                      |

> **Nota:** Os **Stamps Regionais** não possuem chaves privadas de CA. Eles
> dependem inteiramente do `Svalinn Issuer` para solicitar identidades ao Core
> Global via mTLS.

---

## 5. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 5.1 Onboarding (Ativação de Dispositivo) ()

Este é o único momento em que a autenticação humana (Activation Code) é
necessária para "bootstrapar" a confiança.

> [!NOTE] > **Pré-requisito:** O Merchant deve ter sido previamente criado no
> Vanir pelo backoffice, e o Keycloak deve ter gerado um `ActivationCode`
> válido. Para o fluxo completo de onboarding (incluindo criação de Merchant e
> provisionamento de célula), consulte a seção 6.2 do documento Bifrost.md.

```mermaid
sequenceDiagram
    autonumber
    participant User as 👤 Lojista
    participant SDK as 📱 Muninn (SDK)
    participant Svalinn as 🛡️ Svalinn API
    participant Vanir as 🔮 Vanir
    participant Vault as 🔐 HashiCorp Vault
    participant Keycloak as 🔑 Keycloak (Backoffice)

    Note over User, SDK: 1. Instalação e Ativação
    User->>SDK: Digita Código de Ativação

    Note over SDK: 2. Geração de Chaves (Hardware)
    SDK->>SDK: GenerateKeyPair() -> (PrivKey, PubKey)
    SDK->>SDK: CreateCSR(PubKey, DeviceInfo)

    Note over SDK, Svalinn: 3. Emissão de Identidade
    SDK->>Svalinn: POST /sign (CSR + ActivationCode)

    Svalinn->>Keycloak: ValidateCode(ActivationCode)
    Keycloak-->>Svalinn: OK (Merchant="M-123")

    Svalinn->>Vanir: GetMerchantStatus("M-123")
    Vanir-->>Svalinn: Active

    Note over Svalinn, Vault: Assinatura Delegada
    Svalinn->>Vault: Write PKI/Sign (CSR, TTL=Configured)
    Vault-->>Svalinn: Certificado X.509 Assinado

    Svalinn->>Svalinn: Envia Audit Log (Sidecar)

    Svalinn-->>SDK: Retorna Certificado + Chain

    Note over SDK: 4. Armazenamento Seguro
    SDK->>SDK: SaveToKeychain(Cert + PrivKey)
```

### 5.2 Rotação de CA Intermediária (Planned Rotation)

Processo automatizado de renovação da CA Intermediária sem downtime.

```mermaid
sequenceDiagram
    participant Scheduler as "⏰ Scheduler"
    participant Svalinn as "🛡️ Svalinn Core"
    participant Vault as "🔐 Vault (Root)"
    participant Sidecar as "🧭 Sidecar"

    Note over Scheduler, Vault: 1. Geração de Nova CA
    Scheduler->>Svalinn: TriggerRotation(Type=Intermediate)
    Svalinn->>Vault: GenerateKey(ECDSA P-384)
    Svalinn->>Vault: SignIntermediate(CSR)
    Vault-->>Svalinn: New CA Certificate

    Note over Svalinn, Sidecar: 2. Distribuição (Trust Anchor Update)
    Svalinn->>Svalinn: Publish(NewCA) to Discovery
    Sidecar->>Svalinn: Watch(TrustBundle)
    Svalinn-->>Sidecar: Update(TrustBundle + NewCA)

    Note right of Sidecar: Sidecar passa a confiar<br/>na CA antiga E na nova.
```

### 5.3 Fluxo Transacional Seguro (Zero Trust)

Demonstra como a transação ocorre sem login, utilizando a identidade mTLS e
assinatura de payload.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn
    participant Ingress as 🚪 Ingress Controller (mTLS Terminator)
    participant Huginn as 🐦 Huginn (App)

    Note over SDK: Início da Transação
    SDK->>SDK: Assina Payload (Sign: SHA256 com PrivKey)

    Note over SDK, Ingress: Handshake TCP/TLS
    SDK->>Ingress: ClientHello + Certificate
    Ingress->>Ingress: Validate(Certificate) via Root CA

    alt Certificado Inválido / Revogado
        Ingress--xSDK: TLS Alert: Bad Certificate (Conexão Cai)
    else Certificado Válido
        Ingress->>Ingress: Extrai MerchantID do Certificado
        Ingress->>Huginn: Forward Request (Header: X-Merchant-ID)
    end

    Note over Huginn: Processamento de Negócio
    Huginn->>Huginn: Valida Assinatura do Payload (Integridade)
    Huginn-->>SDK: 200 OK (Authorized)
```

---

### 5.3 Resiliência e Continuidade

#### 5.4.1 Failover do Vault

| Cenário                     | Comportamento                                       | RTO           |
| :-------------------------- | :-------------------------------------------------- | :------------ |
| **Pod Vault Restart**       | Kubernetes reschedule. Raft quorum mantido.         | < 30 sec      |
| **Node Failure**            | Raft elege novo leader. Estado preservado.          | < 60 sec      |
| **Full Vault Cluster Down** | Operação degrada para "offline mode" via cache.     | N/A (degrade) |
| **Unseal Required**         | 3 de 5 operadores disponibilizam shares via CLI/UI. | < 15 min      |

#### 5.4.2 Validação Descentralizada

Mesmo com Svalinn Core indisponível:

1. **Sidecars continuam validando** — Usam CRLs cacheadas localmente
2. **Novas conexões aceitas** — Certificados válidos não expirados funcionam
3. **Emissão de novos certificados pausada** — SDK retenta até Svalinn voltar

#### 5.3.3 Runbook: Unseal Ceremony

    deactivate Forseti

````

### 5.4.3 Runbook: Unseal Ceremony

> [!CAUTION] > **Procedimento Crítico:** O Unseal requer coordenação entre 3 operadores autorizados.

```mermaid
flowchart TD
    Start((Alert: Vault Sealed)) --> Ops{3 Operators Ready?}

    Ops -- "No" --> Wait[Wait Team]
    Ops -- "Yes" --> Op1[Operator 1: Insert Share 1]
    Op1 --> Check1{Threshold Met (1/3)?}

    Check1 -- "No" --> Op2[Operator 2: Insert Share 2]
    Op2 --> Check2{Threshold Met (2/3)?}

    Check2 -- "No" --> Op3[Operator 3: Insert Share 3]
    Op3 --> Unseal[Vault Unsealed!]

    Unseal --> HealthCheck[System Health Check]
    HealthCheck --> End((Service Restored))
````

**Pré-requisitos:**

- 3 operadores com shares Shamir (de 5 distribuídos)

**Pré-requisitos:**

- 3 operadores com shares Shamir (de 5 distribuídos)
- Acesso à rede do Control Plane
- Ticket de mudança aprovado (P1/P2)

**Procedimento:**

```bash
# Operador 1
vault operator unseal <share-1>

# Operador 2 (após sucesso do 1)
vault operator unseal <share-2>

# Operador 3 (após sucesso do 2)
vault operator unseal <share-3>

# Verificar status
vault status

# Expected output:
# Sealed: false
# HA Enabled: true
# HA Mode: active/standby
```

**Validação Pós-Unseal:**

- [ ] Vault status = Unsealed
- [ ] Svalinn Core health check = OK
- [ ] Emissão de certificado de teste bem-sucedida
- [ ] Métricas Prometheus voltando ao normal

---

### 5.4 Observabilidade e Telemetria

#### 5.4.1 Métricas Principais

| Métrica                             | Tipo      | Descrição                                       | Alerta Threshold |
| :---------------------------------- | :-------- | :---------------------------------------------- | :--------------- |
| `svalinn_certs_issued_total`        | Counter   | Certificados emitidos. Labels: role, scheme     | —                |
| `svalinn_certs_revoked_total`       | Counter   | Certificados revogados. Labels: reason          | —                |
| `svalinn_cert_sign_latency_ms`      | Histogram | Latência de assinatura de certificado           | P99 > 500ms      |
| `svalinn_crl_size_bytes`            | Gauge     | Tamanho atual da CRL                            | > 10MB           |
| `svalinn_crl_entries_count`         | Gauge     | Número de entradas na CRL                       | > 100k           |
| `svalinn_vault_seal_status`         | Gauge     | 0 = unsealed, 1 = sealed                        | = 1              |
| `svalinn_active_certs`              | Gauge     | Certificados ativos não expirados. Labels: role | —                |
| `svalinn_cert_expiry_days`          | Gauge     | Dias até expiração. Labels: cert_type           | < 7 dias         |
| `svalinn_validation_failures_total` | Counter   | Falhas de validação de certificado              | > 0 por minuto   |

#### 5.4.2 SLIs/SLOs

| Categoria           | SLI                                       | SLO         | Janela  |
| :------------------ | :---------------------------------------- | :---------- | :------ |
| **Disponibilidade** | Taxa de requisições de sign com sucesso   | **99.95%**  | 30 dias |
| **Latência**        | Tempo de assinatura de certificado (P99)  | **< 500ms** | 5 min   |
| **Freshness**       | Idade da CRL distribuída                  | **< 1h**    | 1h      |
| **Security**        | Taxa de validações bem-sucedidas na borda | **> 99.9%** | 24h     |

#### 5.4.3 Alertas Críticos

| Alerta                        | Severidade | Condição                            | Ação                      |
| :---------------------------- | :--------- | :---------------------------------- | :------------------------ |
| `SvalinnVaultSealed`          | **P1**     | Vault sealed por > 5 min            | Iniciar Unseal Ceremony   |
| `SvalinnCertSignLatencyHigh`  | **P2**     | Latência P99 > 2s por > 10 min      | Escalar Vault/investigar  |
| `SvalinnCRLStale`             | **P2**     | CRL não atualizada por > 2h         | Verificar CRL Distributor |
| `SvalinnCertExpiringCA`       | **P1**     | CA Intermediate expira em < 30 dias | Iniciar rotação planejada |
| `SvalinnBulkRevocationFailed` | **P2**     | Falha em revogação em massa         | Retry manual / investigar |

---

## 6. Governança e Operação

### 6.1 Matriz de Autenticação

| Persona         | Método              | Provedor | Contexto                         |
| --------------- | ------------------- | -------- | -------------------------------- |
| **Dispositivo** | mTLS + Payload Sign | Svalinn  | Transações financeiras.          |
| **Serviço**     | mTLS (SPIFFE)       | Svalinn  | Comunicação interna (East-West). |
| **Humano**      | OIDC                | Keycloak | Acesso ao Portal e Backoffice.   |

### 6.2 Revogação

A revogação de identidade é o mecanismo de defesa contra dispositivos roubados ou comprometidos.

- **[svalinn-core](./components/svalinn-core.md):** Service Layer (Issuer, Rotator & Policy Engine).
- **[svalinn-crl-distributor](./components/svalinn-crl-distributor.md):** Worker de distribuição de revogações.

#### 6.2.1 Bulk Revocation (Event Driven)

Estratégia para bloqueio em massa de um Merchant sem o custo de CAs Intermediárias por tenant.

```mermaid
sequenceDiagram
    participant Vanir as 🔮 Vanir (Core)
    participant Bus as 🐇 RabbitMQ
    participant Svalinn as 🛡️ Svalinn Core
    participant DB as 🐘 YugabyteDB
    participant Vault as 🔐 Vault

    Note over Vanir: Trigger: Suspend Merchant
    Vanir->>Bus: Publish(merchant.suspended, {merchant_id})

    Bus->>Svalinn: Consume(merchant.suspended)

    Note over Svalinn: Batch Processing
    Svalinn->>DB: SELECT serials FROM certs WHERE merchant_id=? AND status=VALID
    DB-->>Svalinn: [Serial1, Serial2... SerialN]

    loop Para cada Serial
        Svalinn->>Vault: Revoke(Serial)
        Svalinn->>DB: UpdateStatus(REVOKED, Reason="Bulk Suspend")
    end
```

### 6.3 Política de Retenção de Auditoria

| Tipo de Dado          | Storage                                             | Retenção    | Justificativa                                         |
| :-------------------- | :-------------------------------------------------- | :---------- | :---------------------------------------------------- |
| **Audit Logs (Hot)**  | YugabyteDB                                          | **90 Dias** | Consulta imediata para incidentes recentes e suporte. |
| **Audit Logs (Cold)** | MinIO Global (S3-compatible, Kubernetes/Stamp‑MGMT) | **5 Anos**  | Compliance regulatório (PCI-DSS / Bacen).             |

### 6.4 Rotação de Raiz (Break-glass Procedure)

Em conformidade com a `US-SVA-11`, o Svalinn suporta um procedimento de emergência para rotação da Root CA caso haja comprometimento suspeito ou confirmado.

1. **Trigger:** Decisão do CISO ou Comitê de Crise.
2. **Cerimônia:** Execução de script de rotação no HSM/Vault (requer Quórum de Operadores).
3. **Cross-Signing:** A nova Root assina a antiga (se possível) para transição suave, ou uma nova cadeia limpa é gerada.
4. **Distribuição (Trust Anchor Update):**
   - **Apps Móveis:** Atualização via App Stores (novo Trust Store no binário).
   - **Serviços Internos:** Atualização via ConfigMap/Secret global (propagado para todos os Stamps).
   - **Sidecars:** Reload automático ao detectar mudança no bundle de CAs confiáveis.

> **Impacto:** A rotação de raiz é disruptiva. O processo deve garantir que a nova raiz seja distribuída _antes_ de invalidar a antiga, num período de sobreposição (overlap).

### 6.5 Distribuição de Confiança (Trust Anchor)

Para que o **Muninn SDK** confie no Svalinn na "primeira conversa" (Onboarding), ele precisa conhecer previamente a Chave Pública da Root CA.

- **SDK (Client-Side):** O certificado da Root CA (`ca.crt`) é **embarcado no binário** do aplicativo (Android/iOS/PoA) como um Asset protegido. O _Certificate Pinning_ é feito contra este arquivo ou seu Hash.
- **Atualização de Confiança:**
  - **Rotina:** Atualização do App via Store (Play Store / App Store / TMS).
  - **Emergência:** O SDK possui lógica para buscar novos Trust Anchors de uma URL pública segura (similar ao Heimdall Seed), verificado via Assinatura de Código (Code Signing) da plataforma, se suportado.
- **Services (Server-Side):** Injetado via **ConfigMaps** ou **Vault Agent** durante o deploy do Pod. A atualização requer restart ou reload da aplicação.

---

## 7. Dependências Explícitas

| Componente  | Dependência         | Criticidade | Impacto da Falha                                | Mitigação                                      | Origem |
| :---------- | :------------------ | :---------- | :---------------------------------------------- | :--------------------------------------------- | :----- |
| **Svalinn** | **HashiCorp Vault** | **Crítica** | Incapacidade total de assinar certificados.     | **Unseal Manual:** Operador restaura serviço.  |        |
| **Svalinn** | **Core**            | **Crítica** | Falha na emissão/rotação de certificados.       | **Failover:** Instância secundária assume.     |        |
| **Svalinn** | **Vanir**           | **Alta**    | Falha na validação de status do Merchant.       | **Retry:** Lojista tenta novamente.            | -      |
| **Svalinn** | **YugabyteDB**      | **Média**   | Perda de logs de auditoria (não para operação). | **Queue:** Logs em disco até DB voltar.        |        |
| **Svalinn** | **Heimdall**        | **Média**   | CRLs desatualizadas na borda.                   | **Cache:** Sidecars usam última CRL conhecida. | -      |

---

## 8. Registros de Decisão Arquitetural (ADRs)

| ID          | Título                        | Decisão                                                                      | Impacto                                                                  |
| :---------- | :---------------------------- | :--------------------------------------------------------------------------- | :----------------------------------------------------------------------- |
| ADR-SEC-001 | **Svalinn como PKI Global**   | Define o Svalinn como a autoridade central de identidade Zero Trust.         | Centraliza a emissão de identidades fortes para dispositivos e serviços. |
| ADR-SEC-002 | **Vault + Shamir**            | Uso de HashiCorp Vault e Shamir's Secret Sharing para proteção de chaves.    | Garante segurança da chave mestra sem dependência de HSM proprietário.   |
| ADR-SEC-003 | **Offline Root CA**           | Hierarquia de confiança com Root CA desconectada (Air-Gapped).               | Protege a raiz da confiança contra comprometimento online.               |
| ADR-SEC-004 | **Validação Descentralizada** | Sidecars validam certificados localmente sem depender do Svalinn online.     | Garante baixa latência e resiliência em falhas de rede.                  |
| ADR-SEC-005 | **Onboarding via CSR**        | Geração de chaves no Secure Enclave do dispositivo e assinatura via CSR.     | Garante que a chave privada nunca saia do hardware do usuário.           |
| ADR-SEC-006 | **Renovação Automática**      | Processo de rotação iniciado pelo SDK para evitar expiração de certificados. | Mantém a continuidade do serviço sem intervenção manual.                 |
| ADR-SEC-007 | **Fluxo Zero Trust**          | Combinação de mTLS e assinatura de payload para segurança total.             | Elimina a necessidade de tokens de sessão no fluxo transacional.         |
| ADR-SEC-008 | **Governança e Revogação**    | Auditoria multi-regional e distribuição de CRLs para bloqueio rápido.        | Permite revogar dispositivos comprometidos em tempo hábil.               |
| ADR-SEC-009 | **API gRPC**                  | Contrato de serviço via gRPC/Protobuf para gestão de certificados.           | Define interfaces estritas e eficientes para automação e integração.     |

---

## 9. Interfaces & Contratos (Protobuf)

### 9.1 Certificate Authority API

```protobuf
syntax = "proto3";
package bifrost.svalinn.ca.v1;

service AuthorityService {
  // Solicita assinatura de um CSR (Certificate Signing Request)
  rpc SignCertificate(SignCertificateRequest) returns (SignCertificateResponse);

  // Solicita revogação de um certificado
  rpc RevokeCertificate(RevokeCertificateRequest) returns
  (RevokeCertificateResponse);
}

message SignCertificateRequest {
  bytes csr = 1;                // PKCS#10 CSR (PEM/DER)
  string role = 2;              // Ex: "MERCHANT", "VALIDATOR", "WORKLOAD"
  map<string, string> metadata = 3; // ActivationCode, CellID, etc.
}

message SignCertificateResponse {
  bytes certificate = 1;        // X.509 Certificate (PEM)
  bytes ca_chain = 2;           // Cadeia completa de confiança
  int64 expires_at = 3;         // Timestamp de expiração
}
```

---

## 10. Recomendações de Remoção

- **Certificados RSA:** Descontinuar emissão de RSA-2048 em favor de ECDSA P-256/P-384 (menor overhead de rede e CPU).
- **CRL Endpoint (Legacy):** Remover endpoint HTTP público de CRL; garantir que todos os clientes consumam via Heimdall/Sidecar.
