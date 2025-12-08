---
id: svalinn-pki-service
title: Svalinn
type: Security-Spec
version: 2.3.0 (Stamp-MGMT CRL & Audit Storage)
compatibility: ["muninn-v2.2", "huginn-v2.2", "bifrost-v2.2", "vanir-v2.2"]
tech_stack:
  [
    "Go 1.22",
    "HashiCorp Vault v1.15+",
    "Cert-Manager v1.12+",
    "SPIFFE/SPIRE v1.8+",
    "YugabyteDB 2.20.x (LTS)",
    "MinIO Global (S3-compatible, Stamp‑MGMT)",
  ]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Draft
---

# 🛡️ Svalinn

**Tipo:** Global PKI Authority / Certificate Manager
**Versão:** 2.3.0 (Stamp-MGMT CRL & Audit Storage)
**Status:** Draft
**Escopo:** Global (Control Plane)
**Responsabilidade:** Gerenciar o ciclo de vida de identidades criptográficas (mTLS) para dispositivos (Muninn) e serviços (Huginn/Sidecars).

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo               | Definição                                                                                                                                                                               |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Svalinn**         | O "Escudo". Autoridade Certificadora (CA) que emite certificados digitais para proteger a comunicação.                                                                                  |
| **mTLS**            | _Mutual TLS_. Protocolo onde Cliente e Servidor apresentam certificados X.509 para provar identidade antes de trocar dados.                                                             |
| **CSR**             | _Certificate Signing Request_. Arquivo gerado no dispositivo contendo a Chave Pública, enviado ao Svalinn para assinatura.                                                              |
| **Secure Enclave**  | Área de hardware do dispositivo (Mobile/POS) onde a Chave Privada é gerada e nunca sai.                                                                                                 |
| **SPIFFE ID**       | Identificador padronizado (URI) embutido no certificado (ex: `spiffe://bifrost.io/merchant/M-123/device/POS-01`).                                                                       |
| **CRL / OCSP**      | Mecanismos de revogação para invalidar certificados comprometidos antes da expiração.                                                                                                   |
| **Shamir (SSS)**    | _Shamir's Secret Sharing_. Algoritmo criptográfico que divide um segredo (ex: Chave Mestra) em múltiplas partes distribuídas, exigindo um quórum mínimo para reconstrução (ex: 3 de 5). |
| **Offline Root CA** | Autoridade Certificadora Raiz mantida desconectada da rede (air-gapped) para segurança máxima.                                                                                          |
| **Stamp**           | Unidade de infraestrutura padronizada (Cluster K8s) onde rodam as aplicações.                                                                                                           |
| **Heimdall**        | Serviço de descoberta global e roteamento inteligente do Bifrost.                                                                                                                       |
| **Huginn**          | O "Pensamento". Backend transacional que processa as requisições de negócio validadas pelo Svalinn.                                                                                     |
| **Vanir**           | Master Data Hub. Fonte da verdade sobre Merchants e suas permissões.                                                                                                                    |
| **SPIFFE/SPIRE**    | _Secure Production Identity Framework for Everyone_. Padrão e Runtime para identidade de cargas de trabalho (Workload Identity) em ambientes dinâmicos, usado para mTLS entre serviços. |
| **Cell ID**         | Identificador único de uma célula de negócio (ex: `cell-br-01`), embarcado no certificado como parte do SPIFFE ID.                                                                      |

---

## 1. Sumário Executivo

O **Svalinn** é o pilar de segurança **Zero Trust** do Bifrost. Ele elimina a necessidade de tokens de sessão (JWT/OAuth2) no fluxo transacional crítico, substituindo logins efêmeros por identidades criptográficas fortes e duradouras.

> **Nota Mitológica:** Na mitologia nórdica, Svalinn ("O Resfriador") é o escudo lendário que se posta diante do Sol para impedir que as montanhas e o mar queimem com seu calor. Analogamente, este componente é o escudo criptográfico que protege a plataforma Bifrost, interceptando e validando cada conexão antes que ela possa tocar o núcleo do sistema.

Em vez de "fazer login", cada dispositivo (SDK Muninn) e cada microserviço possui uma identidade criptográfica forte (Certificado X.509) emitida pelo Svalinn. Isso permite que a autenticação seja feita matematicamente na camada de rede (Handshake TCP/TLS), removendo a latência de validação de token e garantindo que, mesmo se o Banco de Dados de Identidade cair, as transações continuem fluindo.

O sistema opera sob o princípio de **"Identity as Perimeter"**: não existem redes confiáveis, apenas identidades confiáveis provadas criptograficamente.

---

## 2. Stack Tecnológico ([ADR-SVALINN-02])

A arquitetura de segurança utiliza componentes de mercado robustos para gestão de chaves e segredos, evitando implementações criptográficas proprietárias ("Don't roll your own crypto").

| Domínio              | Componente           | Nome Técnico              | Tecnologia / Padrão             | Justificativa Arquitetural                                                                                        |
| :------------------- | :------------------- | :------------------------ | :------------------------------ | :---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------- |
| **Core PKI**         | **PKI Engine**       | `hashicorp-vault`         | **HashiCorp Vault v1.15+**      | Engine de segredos open-source que armazena as chaves privadas intermediárias e assina certificados.              |
| **Segurança Mestra** | **Unseal Mechanism** | N/A                       | **Shamir's Secret Sharing**     | Mecanismo matemático que divide a chave mestra em fragmentos humanos, eliminando dependência de HSM proprietário. |
| **Intermediate CA**  | **Service Layer**    | `svalinn-api`             | **Go (Golang) 1.22**            | Interface de negócio que valida regras (Activation Code, Fingerprint) antes de pedir ao Vault para assinar.       |
| **Revogação**        | **Distributor**      | `svalinn-crl-distributor` | **Worker** (CronJob/Deployment) | Go 1.22                                                                                                           | Gera periodicamente a CRL a partir de Vault/DB e publica em MinIO Global (Stamp‑MGMT); Heimdall/SDK consomem a CRL deste origin. CDN é apenas cache opcional. | `ADR-SVALINN-08` |
| **Workload ID**      | **K8s Integration**  | `cert-manager`            | **K8s Operator**                | Automação de certificados para Pods internos (mTLS) integrando K8s com Vault.                                     |
| **Storage**          | **Audit Log**        | `svalinn-audit-db`        | **YugabyteDB 2.20.x**           | Armazena metadados de auditoria e logs de emissão com replicação multi-regional.                                  |
| **Protocolo**        | **Automation**       | N/A                       | **ACME v2 / SCEP RFC8894**      | Padrões de automação para renovação de certificados sem intervenção humana.                                       |
| **Identity**         | **Auth Provider**    | `keycloak`                | **Keycloak v22+**               | Gestão de identidade humana para operadores e validação de códigos de ativação.                                   |

### 2.1 Especificações Criptográficas

| Parâmetro               | Especificação   | Justificativa                                                                       |
| :---------------------- | :-------------- | :---------------------------------------------------------------------------------- |
| **Device Keys**         | **ECDSA P-256** | Equilíbrio ideal entre segurança e performance em dispositivos móveis/IoT.          |
| **CA Keys**             | **ECDSA P-384** | Maior segurança para a autoridade emissora, com menor overhead que RSA 4096.        |
| **Shamir Threshold**    | **3 de 5**      | Exige comitê de 3 operadores para reconstruir a chave mestra (Unseal).              |
| **Root CA TTL**         | **20 Anos**     | Longa duração para evitar cerimônias frequentes de rotação de raiz (Air-gapped).    |
| **Intermediate CA TTL** | **5 Anos**      | Rotação planejada a cada 2-3 anos.                                                  |
| **Device Cert TTL**     | **90 Dias**     | Curta duração para forçar rotação automática e minimizar janela de comprometimento. |

### 2.2 Detalhamento dos Componentes

Para clarificar as responsabilidades dentro da orquestração global:

#### 1. Svalinn API (The Gatekeeper)

- **Nome Técnico:** `svalinn-api`
- **Papel:** Interface de Emissão e Validação.
- **Responsabilidade:** Recebe requisições gRPC de dispositivos (CSRs) e validadores (OCSP-like). Autentica códigos de ativação (via Keycloak) e autoriza a assinatura no Vault.
- **Por que existe:** Isola o motor de PKI (Vault) do mundo externo, aplicando políticas de negócio (rate limit, validação de fraude) antes de permitir acesso às chaves.

#### 2. Svalinn PKI Engine (The Vault)

- **Nome Técnico:** `svalinn-pki-engine`
- **Papel:** Motor Criptográfico (HashiCorp Vault).
- **Responsabilidade:** Gera e armazena as chaves privadas da CA Intermediária, assina CSRs e mantém o "root of trust" online segredo (via Shamir).
- **Por que existe:** Evita "roll your own crypto". Centraliza a gestão de segredos em hardware/software auditado.

#### 3. Svalinn CRL Distributor (The Town Crier)

- **Nome Técnico:** `svalinn-crl-distributor`
- **Papel:** Publicador de Listas de Revogação.
- **Responsabilidade:** Worker que periodicamente compila a lista de certificados revogados a partir do banco de dados e publica arquivos estáticos (`crl.pem`) no Heimdall Origin (MinIO Global).
- **Por que existe:** Garante que a informação de revogação chegue à borda (Sidecars) de forma assíncrona e resiliente, sem sobrecarregar a API principal.

#### 4. Svalinn Audit DB (The Ledger)

- **Nome Técnico:** `svalinn-audit-db`
- **Papel:** Registro Imutável de Emissões.
- **Responsabilidade:** Armazena metadados de todos os certificados emitidos (Serial, Subject, Data) em YugabyteDB para fins de auditoria e compliance (PCI-DSS).
- **Por que existe:** Permite rastreabilidade total (quem emitiu o que e quando) mesmo se o logs efêmeros do Kubernetes forem perdidos.

---

## 3. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a estrutura de confiança e os componentes que compõem o sistema de PKI.

### 3.1 Drivers Arquiteturais

1. **Zero Trust Networking ([ADR-SVALINN-01]):** Nenhuma conexão é confiável por padrão. A autenticação é mútua e obrigatória para todos os saltos de rede.
2. **Offline Root CA:** A chave raiz nunca toca a rede. Ela vive em um cofre físico e só é usada em cerimônias solenes para assinar CAs Intermediárias.
3. **Validação Descentralizada:** A verificação de identidade ocorre na borda (Sidecars), sem chamadas síncronas ao Svalinn, garantindo baixa latência e resiliência a falhas do Control Plane.

### 3.2 Componentes e Serviços

A arquitetura é materializada nos seguintes componentes deployáveis:

| Nome Técnico                   | Tipo                            | Stack           | Responsabilidade                                                                                                                       | Origem / ADR     |
| :----------------------------- | :------------------------------ | :-------------- | :------------------------------------------------------------------------------------------------------------------------------------- | :--------------- |
| `svalinn-api`                  | **Service** (Deployment)        | Go 1.21+ / gRPC | Interface principal para emissão (`SignIdentity`), rotação (`RotateIdentity`) e revogação. Valida Activation Codes com Keycloak.       | `ADR-SVALINN-09` |
| `svalinn-crl-distributor`      | **Worker** (CronJob/Deployment) | Go 1.21+        | Gera periodicamente a CRL a partir do Vault/DB e publica em MinIO Global (Stamp‑MGMT) como origin S3‑compatible; CDN é cache opcional. | `ADR-SVALINN-08` |
| `cert-manager`                 | **Operator**                    | Cert-Manager    | Operador padrão da CNCF para gestão de certificados em K8s. Deve ser configurado para usar o Svalinn (Vault) como Issuer.              | -                |
| `svalinn-cert-manager-webhook` | **Service** (K8s Webhook)       | Go              | Integração com `cert-manager` para emitir certificados de workload (Pods) automaticamente via Svalinn CA.                              | `Svalinn.md`     |
| `external-secrets`             | **Operator**                    | ExternalSecrets | Sincroniza segredos do Vault para Kubernetes Secrets (se necessário).                                                                  | -                |

### 3.2.1 Recursos Customizados (CRDs)

| Nome do Operador   | CRDs Gerenciados        | Escopo | Origem     | Descrição                                                                                                                 |
| :----------------- | :---------------------- | :----- | :--------- | :------------------------------------------------------------------------------------------------------------------------ |
| `cert-manager`     | `Certificate`, `Issuer` | Global | _Standard_ | Operador padrão da CNCF para gestão de certificados em K8s. Deve ser configurado para usar o Svalinn (Vault) como Issuer. |
| `external-secrets` | `ExternalSecret`        | Global | _Standard_ | Sincroniza segredos do Vault para Kubernetes Secrets (se necessário).                                                     |

> Dev/CI: publicação/consumo de CRL via Object Storage deve usar **LocalStack** como mock S3 conforme [ADR-BIFROST-23](../Bifrost/ADR/ADR-BIFROST-23.md). Em staging/prod, a CRL é sempre publicada em **MinIO Global** no **Stamp‑MGMT** e servida via Heimdall/Origin; a CDN real, quando configurada, é apenas uma camada de cache opcional.

### 3.2 Visão C4 (Contexto e Containers)

#### 3.2.1 Diagrama de Contexto (Nível 1)

O Svalinn atua como a Autoridade Certificadora central, interagindo com dispositivos, serviços internos e operadores humanos.

```mermaid
C4Context
    title Diagrama de Contexto - Svalinn PKI

    Person(operator, "Security Operator", "Guardião dos fragmentos Shamir")
    Person(merchant, "Lojista", "Solicita ativação de POS")

    System_Boundary(bifrost_boundary, "Bifrost Platform") {
        System(svalinn, "Svalinn", "Global PKI Authority")
        System(muninn, "Muninn SDK", "Cliente que requer identidade")
        Component(ipp, "Identity Provisioner", "Go", "Injeta identidades nos Pods das Cells")
        System(huginn, "Huginn", "Serviço que valida identidade")
    }

    System_Ext(vanir, "Vanir", "Master Data Hub")
    System_Ext(keycloak, "Keycloak", "Validação de Código de Ativação")
    System_Ext(vault, "HashiCorp Vault", "Motor de Assinatura (PKI)")

    Rel(merchant, muninn, "Digita Código", "UI")
    Rel(muninn, svalinn, "Envia CSR", "gRPC/mTLS")
    Rel(svalinn, keycloak, "Valida Código", "HTTPS")
    Rel(svalinn, vanir, "Valida Merchant", "gRPC")
    Rel(svalinn, vault, "Assina CSR", "Mecanismo Interno")
    Rel(svalinn, ipp, "Assina certs para", "gRPC/mTLS")
    Rel(ipp, huginn, "Injenta SVIDs", "K8s API")
    Rel(operator, vault, "Unseal (Shamir)", "UI/CLI")
    Rel(huginn, svalinn, "Busca CRLs", "Async")
```

#### 3.2.2 Diagrama de Containers (Nível 2)

Detalha a separação entre a lógica de negócio (Svalinn Service) e o motor criptográfico (Vault).

```mermaid
graph TB
    subgraph Control_Plane ["🔒 Control Plane"]
        style Control_Plane fill:#e8f5e9,stroke:#4caf50

        Svalinn_Svc["🛡️ svalinn-api (Go)"]
        Vault["🔐 HashiCorp Vault (PKI)"]
        YB_Audit[("🐘 YugabyteDB (Audit Log)")]
    end

    subgraph Offline_World ["🚫 Offline / Air-Gapped"]
        style Offline_World fill:#eceff1,stroke:#607d8b
        RootCA["🔑 Bifrost Root CA"]
    end

    subgraph Edge_Device ["📱 Dispositivo"]
        SDK["📦 Muninn SDK"]
        Enclave["🔒 Secure Enclave"]
    end

    SDK -- "1. CSR" --> Svalinn_Svc
    Svalinn_Svc -- "2. Audit" --> YB_Audit
    Svalinn_Svc -- "3. Sign" --> Vault
    Vault -.->|Assinado por| RootCA
    Enclave -.->|Gera| SDK
```

### 3.3 Topologia de Infraestrutura

O Svalinn é um serviço global, mas sua influência é replicada para todos os Stamps.

1. **Global:** O Svalinn roda no Stamp‑MGMT (Control Plane Global), em Kubernetes, utilizando apenas dependências também Kubernetes-native: Vault (PKI engine), o banco de auditoria `svalinn-audit-db` em YugabyteDB e o MinIO Global para CRL e storage de auditoria fria.
2. **Regional:** As CAs Intermediárias e as CRLs são distribuídas para os Stamps Regionais para permitir validação local.
3. **Local (Device):** O certificado final reside no hardware do usuário.

> **Nota sobre Heimdall:** O Svalinn utiliza o **Heimdall** (Global Discovery) para distribuir as Listas de Revogação (CRLs) para todos os pontos da rede, garantindo que a informação de segurança chegue à borda rapidamente.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Onboarding (Ativação de Dispositivo) ([ADR-SVALINN-05])

Este é o único momento em que a autenticação humana (Activation Code) é necessária para "bootstrapar" a confiança.

> [!NOTE] > **Pré-requisito:** O Merchant deve ter sido previamente criado no Vanir pelo backoffice, e o Keycloak deve ter gerado um `ActivationCode` válido. Para o fluxo completo de onboarding (incluindo criação de Merchant e provisionamento de célula), consulte a seção 6.2 do documento Bifrost.md.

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
    Svalinn->>Vault: Write PKI/Sign (CSR, TTL=90d)
    Vault-->>Svalinn: Certificado X.509 Assinado

    Svalinn->>Svalinn: Grava Audit Log

    Svalinn-->>SDK: Retorna Certificado + Chain

    Note over SDK: 4. Armazenamento Seguro
    SDK->>SDK: SaveToKeychain(Cert + PrivKey)
```

### 4.2 Eventos de Auditoria (RabbitMQ)

O Svalinn emite eventos para auditoria e monitoramento de segurança.

| Tópico / Subject       | Tipo      | Produtores    | Consumidores                        | Origem           |
| :--------------------- | :-------- | :------------ | :---------------------------------- | :--------------- |
| `svalinn.audit.events` | **Event** | `svalinn-api` | `svalinn-audit-db` (via sink), SIEM | `ADR-SVALINN-08` |

### 4.2 Renovação Automática (Rotation) ([ADR-SVALINN-06])

Para evitar outages por certificados expirados, o SDK inicia a renovação proativamente.

- **Trigger:** O SDK detecta que o certificado expira em < 30 dias.
- **Ação:** O SDK gera um novo par de chaves e envia um novo CSR para o Svalinn, autenticando-se com o certificado atual (mTLS).
- **Troca:** O Svalinn emite o novo certificado. O SDK substitui o antigo atomicamente.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "📱 Muninn (SDK)"
    participant Svalinn as "🛡️ Svalinn API"
    participant Vault as "🔐 HashiCorp Vault"

    Note over SDK: 1. Check Expiry
    SDK->>SDK: if (expiry < 30d) { Rotate() }

    Note over SDK: 2. Generate New Key
    SDK->>SDK: GenerateKeyPair() -> (NewPriv, NewPub)
    SDK->>SDK: CreateCSR(NewPub)

    Note over SDK, Svalinn: 3. Request Rotate (Auth: Old Cert)
    SDK->>Svalinn: POST /rotate (CSR) [mTLS: OldCert]

    Svalinn->>Svalinn: Validate(OldCert)
    Svalinn->>Vault: Sign(CSR)
    Vault-->>Svalinn: NewCert

    Svalinn-->>SDK: NewCert

    Note over SDK: 4. Replace Key
    SDK->>SDK: Keychain.Replace(Old, New)
```

#### Distribuição de CRL via Heimdall/CDN

```mermaid
flowchart LR
    Vault["Vault (CRL Source)"]
    SvalinnDist["Svalinn CRL Distributor"]
    Origin["Heimdall / MinIO Global (Stamp‑MGMT, Origin CRL)"]
    CDN["CDN (Opcional)"]
    Sidecar["Yggdrasil Sidecars / SDKs"]

    Vault -- "Gera crl.pem" --> SvalinnDist
    SvalinnDist -- "Publica crl.pem" --> Origin
    Origin -- "Serve /crl.pem" --> Sidecar
    Origin -- "Upload/Purge (Opcional)" --> CDN
    CDN -- "Cache 15 min" --> Sidecar
```

### 4.3 Fluxo Transacional Seguro (Zero Trust) ([ADR-SVALINN-07])

Demonstra como a transação ocorre sem login, utilizando a identidade mTLS e assinatura de payload.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn
    participant Ingress as 🚪 Ingress/Yggdrasil Sidecar (Stamp A/B)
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

## 5. Resiliência e Continuidade

### 5.1 Cadeia de Confiança (Hierarquia Híbrida) ([ADR-SVALINN-03])

Para evitar que a Chave Raiz fique exposta online, adotamos o modelo de **Offline Root CA**.

1. **Bifrost Root CA (Offline):** Gerada em um computador desconectado da internet (Air-gapped) usando OpenSSL. A chave privada fica em um cofre físico (USB Drive criptografado).
2. **Svalinn Intermediate CA (Vault):** O Vault gera um CSR. O Operador leva o CSR para o computador offline, assina com a Root CA e traz o certificado assinado de volta para o Vault.
3. **Resultado:** O Vault tem poder para emitir certificados de dispositivos, mas se for comprometido, basta revogar a Intermediária, sem perder a Raiz.

#### Diagrama de Hierarquia de Confiança

```mermaid
graph TD
    subgraph Offline_Zone ["🚫 Offline Zone (Air-Gapped)"]
        style Offline_Zone fill:#eceff1,stroke:#607d8b
        RootCA["🔑 Bifrost Root CA<br/>(Offline)"]
    end

    subgraph Online_Zone ["☁️ Online Zone (Vault)"]
        style Online_Zone fill:#e8f5e9,stroke:#4caf50
        InterCA["🔐 Svalinn Intermediate CA"]
    end

    subgraph Devices ["📱 Devices"]
        Dev1["📄 POS-01 Cert"]
        Dev2["📄 Mobile-SDK Cert"]
    end

    RootCA -- "Signs (Ceremony)" --> InterCA
    InterCA -- "Signs (Automated)" --> Dev1
    InterCA -- "Signs (Automated)" --> Dev2
```

### 5.2 Validação Descentralizada (O Pulo do Gato) ([ADR-SVALINN-04])

Como o Yggdrasil Sidecar do Huginn possui a **Root CA Pública**, ele pode validar matematicamente se o certificado do SDK é válido **sem consultar o Svalinn**.

- **Cenário:** SDK (Stamp A) conecta no Stamp B.
- **Ação:** O Yggdrasil Sidecar do Stamp B verifica: "Este certificado foi assinado pelo Svalinn? Sim. A assinatura é válida? Sim. Expirou? Não."

### 5.3 SLIs/SLAs de Emissão e Distribuição

| Indicador                        | Meta / Threshold            | Observação                               |
| :------------------------------- | :-------------------------- | :--------------------------------------- |
| **Latência de Emissão (Sign)**   | P95 < 2s                    | Inclui validação Keycloak/Vanir + Vault. |
| **Latência de Rotação (Rotate)** | P95 < 2s                    | Requer mTLS com cert atual.              |
| **Disponibilidade da CA**        | 99.9%                       | Janela 30 dias.                          |
| **Freshness da CRL**             | Atualização a cada 15 min   | Distribuída via Heimdall/CDN.            |
| **Grace-period de Rotação**      | 24h coexistência old/new    | SDK mantém keyring com ambas.            |
| **Erro de Assinatura**           | 0%; alerta crítico imediato | Qualquer falha interrompe emissão.       |

- **Resultado:** Conexão aceita. O MerchantID é extraído do campo Subject Alternative Name (SAN) do certificado.

---

## 6. Governança e Operação

### 6.1 Matriz de Autenticação

| Persona         | Método              | Provedor | Contexto                         |
| --------------- | ------------------- | -------- | -------------------------------- |
| **Dispositivo** | mTLS + Payload Sign | Svalinn  | Transações financeiras.          |
| **Serviço**     | mTLS (SPIFFE)       | Svalinn  | Comunicação interna (East-West). |
| **Humano**      | OIDC                | Keycloak | Acesso ao Portal e Backoffice.   |

### 6.2 Revogação Rápida (CRL/OCSP) ([ADR-SVALINN-08])

O que acontece se um POS for roubado?

1. **Comando:** O Lojista clica em "Bloquear Maquininha" no Portal.
2. **Publicação:** O Svalinn adiciona o Serial Number do certificado na CRL (Certificate Revocation List).
3. **Distribuição:** A CRL é publicada no origin global de CRL (Heimdall / MinIO Global no Stamp‑MGMT). Os Sidecars/Ingresses atualizam o cache periodicamente via `GET /crl/latest` (ordem de minutos, ex.: 5 min).
4. **Bloqueio:** Na próxima tentativa de conexão, o Sidecar consulta a CRL local, vê o serial bloqueado e rejeita o Handshake TLS.

#### Fluxo de Revogação

```mermaid
sequenceDiagram
    autonumber
    participant Merchant as "👤 Lojista"
    participant Portal as "💻 Portal Web"
    participant Svalinn as "🛡️ Svalinn API"
    participant Heimdall as "👁️ Heimdall"
    participant Sidecar as "🚪 Sidecar (Edge)"
    participant POS as "📱 POS Device"

    Note over Merchant, Portal: 1. Solicitação de Bloqueio
    Merchant->>Portal: Clica "Bloquear POS"
    Portal->>Svalinn: RevokeCertificate(Serial)

    Note over Svalinn, Heimdall: 2. Publicação da CRL (origin)
    Svalinn->>Svalinn: Add to CRL
    Svalinn->>Heimdall: Publish CRL (/crl.pem)

    Note over Sidecar, Heimdall: 3. Atualização de cache via fetch
    Sidecar->>Heimdall: GET /crl/latest
    Heimdall-->>Sidecar: 200 OK (CRL vN)

    Note over POS, Sidecar: 4. Tentativa de Uso
    POS->>Sidecar: Connect (mTLS Handshake)
    Sidecar->>Sidecar: Check CRL (Serial Blocked)
    Sidecar--xPOS: Connection Rejected (TLS Alert)
```

> [!NOTE]
> A implementação pode usar polling periódico, revalidação em handshake TLS ou mecanismo de notificação assíncrona, mas o contrato do ponto de vista do cliente é sempre um fetch HTTP (`GET /crl/latest`).

#### Garantias de propagação e falha parcial

- **Tempo de propagação:** a partir do momento em que o certificado entra na CRL, o tempo esperado até que todos os Sidecars/Ingresses passem a rejeitar o terminal comprometido é da ordem de minutos, alinhado ao intervalo de atualização da CRL (15 min) e ao período de polling (`GET /crl/latest`).
- **Seed Nodes e falha parcial:** mesmo em cenários de falha parcial de rede ou de Stamps, os Seed Nodes do Heimdall no Stamp‑MGMT continuam expondo o origin de CRL. Os Sidecars mantêm em cache a última CRL válida e podem operar em modo fail-safe (por exemplo, endurecendo políticas de aceitação quando não conseguem revalidar por um período configurado), garantindo que um terminal comprometido não consiga contornar a revogação apenas devido a uma falha regional.

> **Nota:** Logs de emissão de certificados são gravados com garantia de persistência multi-regional. É matematicamente impossível um atacante comprometer uma região e apagar os rastros da emissão de um certificado malicioso.

### 6.3 Política de Retenção de Auditoria

| Tipo de Dado          | Storage                                             | Retenção    | Justificativa                                         |
| :-------------------- | :-------------------------------------------------- | :---------- | :---------------------------------------------------- |
| **Audit Logs (Hot)**  | YugabyteDB                                          | **90 Dias** | Consulta imediata para incidentes recentes e suporte. |
| **Audit Logs (Cold)** | MinIO Global (S3-compatible, Kubernetes/Stamp‑MGMT) | **5 Anos**  | Compliance regulatório (PCI-DSS / Bacen).             |

> Em ambientes regulados, pode haver replicação assíncrona do bucket de **MinIO Global** para um serviço de Object Storage S3 gerenciado pelo provedor de nuvem, exclusivamente para fins de compliance e arquivamento externo. O funcionamento do sistema, entretanto, depende apenas do storage em MinIO Global rodando em Kubernetes no Stamp‑MGMT.

---

## 7. Observabilidade e Telemetria

O Svalinn é a raiz da confiança. Sua monitoria foca na validade das identidades e na performance da assinatura.

### 7.1 Métricas de PKI

| Métrica                             | Tipo    | Descrição                                                         | Labels                            |
| :---------------------------------- | :------ | :---------------------------------------------------------------- | :-------------------------------- |
| `svalinn_certificates_issued_total` | Counter | Total de certificados emitidos com sucesso.                       | `requester_type` (device/service) |
| `svalinn_cert_expiry_days`          | Gauge   | Dias restantes para expiração do certificado da CA Intermediária. | `ca_id`                           |
| `svalinn_revocation_list_size`      | Gauge   | Número de certificados atualmente revogados na CRL.               | `region`                          |

### 7.2 Métricas de Performance

| Métrica                           | Tipo      | Descrição                                | Labels                 |
| :-------------------------------- | :-------- | :--------------------------------------- | :--------------------- |
| `svalinn_signing_latency_seconds` | Histogram | Tempo para o Vault assinar um CSR (p99). | `key_type` (rsa/ecdsa) |

### 7.3 Logs de Auditoria

```json
{
  "level": "info",
  "ts": "2023-10-27T10:00:00Z",
  "component": "svalinn-ca",
  "event": "cert_issued",
  "serial": "55:A1:...",
  "requester": "M-123-POS-01",
  "valid_days": 365,
  "fingerprint": "sha256:..."
}
```

### 7.4 Bibliotecas e SDKs Internos

| Nome da Lib         | Linguagem | Propósito                                                       | Origem           |
| :------------------ | :-------- | :-------------------------------------------------------------- | :--------------- |
| `svalinn-go-client` | Go        | Client gRPC para serviços internos consumirem a API do Svalinn. | `ADR-SVALINN-09` |
| `svalinn-proto`     | Protobuf  | Contratos `.proto` da API de Autoridade de Certificação.        | `ADR-SVALINN-09` |

---

## 8. Especificações de Interfaces (Contratos)

### 8.1 API de Gestão (gRPC) ([ADR-SVALINN-09])

```protobuf
syntax = "proto3";
package bifrost.svalinn.v1;

service CertificateAuthority {
  // Usado no Onboarding (com token de ativação)
  rpc SignIdentity (SignRequest) returns (SignResponse);

  // Usado na Renovação (autenticado via mTLS atual)
  rpc RotateIdentity (RotateRequest) returns (SignResponse);

  // Usado pelo Portal para revogar
  rpc RevokeCertificate (RevokeRequest) returns (RevokeResponse);
}

message SignRequest {
  bytes csr_pem = 1;           // O CSR gerado no device
  string activation_code = 2;  // Prova de autorização inicial
  string device_fingerprint = 3;
}

message SignResponse {
  bytes certificate_pem = 1;   // O certificado assinado
  bytes ca_chain_pem = 2;      // A cadeia de confiança (Intermediate + Root)
  int64 expires_at = 3;
}

message RotateRequest {
  bytes csr_pem = 1;           // Novo CSR assinado com a nova chave privada
  // A autenticação é feita via mTLS com o certificado antigo (Identity existente)
}

message RevokeRequest {
  string serial_number = 1;    // Serial do certificado a revogar
  string reason = 2;           // Motivo (ex: "key_compromise", "cessation_of_operation")
  string operator_id = 3;      // ID do operador solicitante
}

message RevokeResponse {
  bool success = 1;
  int64 revocation_time = 2;
}
```

> **Nota de Reconciliação de Protocolos:** Os diagramas de sequência utilizam terminologia REST (`POST /sign`, `POST /rotate`) para clareza conceitual e legibilidade. A implementação real deve seguir estritamente os contratos gRPC definidos acima.

### 8.2 Matriz de APIs e SLAs

| Endpoint/Serviço            | Protocolo/Porta       | Segurança                | Timeout/Retry         | Payload/Campos-chave                               | Códigos de Erro                                  |
| :-------------------------- | :-------------------- | :----------------------- | :-------------------- | :------------------------------------------------- | :----------------------------------------------- |
| `SignIdentity`              | gRPC @ 443 [INFERIDO] | mTLS + `activation_code` | 2s; 2 retries backoff | `csr_pem`, `activation_code`, `device_fingerprint` | INVALID_ARGUMENT, PERMISSION_DENIED, UNAVAILABLE |
| `RotateIdentity`            | gRPC @ 443 [INFERIDO] | mTLS (cert atual)        | 2s; 2 retries backoff | `csr_pem`                                          | UNAUTHENTICATED, INVALID_ARGUMENT, UNAVAILABLE   |
| `RevokeCertificate`         | gRPC @ 443 [INFERIDO] | mTLS + RBAC              | 2s; 1 retry           | `serial_number`, `reason`, `operator_id`           | NOT_FOUND, PERMISSION_DENIED, UNAVAILABLE        |
| `GET /crl.pem`              | HTTPS @ 443           | TLS                      | 3s; cache CDN 15 min  | n/a                                                | 200, 304, 404, 503                               |
| `GET /keys/{kid}.pub` (KDC) | HTTPS @ 443           | TLS + pinning            | 3s; 1 retry           | Path `kid`; assinatura da nova chave pela antiga   | 200, 404, 409 (assinatura inválida)              |

### 8.3 Política de Rotação e Rollback

- **Grace-period:** 24h com coexistência `old` + `new`; CRL inclui a chave revogada somente após grace expirar.
- **Rollback:** Se a assinatura da chave nova falhar ou o SDK não validar, interromper distribuição, remover chave nova do KDC, manter CRL e chave antiga ativas.

---

## 9. Dependências Explícitas

| Componente  | Dependência         | Criticidade | Impacto da Falha                                | Mitigação                                      | Origem           |
| :---------- | :------------------ | :---------- | :---------------------------------------------- | :--------------------------------------------- | :--------------- |
| **Svalinn** | **HashiCorp Vault** | **Crítica** | Incapacidade total de assinar certificados.     | **Unseal Manual:** Operador restaura serviço.  | `ADR-SVALINN-02` |
| **Svalinn** | **Keycloak**        | **Alta**    | Falha no Onboarding de novos devices.           | **Retry:** Lojista tenta novamente.            | `ADR-SVALINN-05` |
| **Svalinn** | **Vanir**           | **Alta**    | Falha na validação de status do Merchant.       | **Retry:** Lojista tenta novamente.            | -                |
| **Svalinn** | **YugabyteDB**      | **Média**   | Perda de logs de auditoria (não para operação). | **Queue:** Logs em disco até DB voltar.        | `ADR-SVALINN-08` |
| **Svalinn** | **Heimdall**        | **Média**   | CRLs desatualizadas na borda.                   | **Cache:** Sidecars usam última CRL conhecida. | -                |

### 9.1 Mapa de Dependências

```mermaid
graph LR
    Svalinn("🛡️ Svalinn Service")

    Vault("🔐 HashiCorp Vault")
    Keycloak("🔑 Keycloak")
    Vanir("🔮 Vanir")
    YB("🐘 YugabyteDB")
    Heimdall("👁️ Heimdall")

    Svalinn -- "Assinatura (Crítica)" --> Vault
    Svalinn -- "Auth (Alta)" --> Keycloak
    Svalinn -- "Status (Alta)" --> Vanir
    Svalinn -- "Audit (Média)" --> YB
    Svalinn -- "Distribuição (Média)" --> Heimdall

    style Vault fill:#ffcdd2,stroke:#c62828,stroke-width:2px
    style Keycloak fill:#fff9c4,stroke:#fbc02d,stroke-width:2px
    style Vanir fill:#fff9c4,stroke:#fbc02d,stroke-width:2px
    style YB fill:#c8e6c9,stroke:#2e7d32
    style Heimdall fill:#c8e6c9,stroke:#2e7d32
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

| **[ADR-SVALINN-01]** | **Svalinn como PKI Global** | Define o Svalinn como a autoridade central de identidade Zero Trust. | Centraliza a emissão de identidades fortes para dispositivos e serviços. |
| **[ADR-SVALINN-02]** | **Vault + Shamir** | Uso de HashiCorp Vault e Shamir's Secret Sharing para proteção de chaves. | Garante segurança da chave mestra sem dependência de HSM proprietário. |
| **[ADR-SVALINN-03]** | **Offline Root CA** | Hierarquia de confiança com Root CA desconectada (Air-Gapped). | Protege a raiz da confiança contra comprometimento online. |
| **[ADR-SVALINN-04]** | **Validação Descentralizada** | Sidecars validam certificados localmente sem depender do Svalinn online. | Garante baixa latência e resiliência em falhas de rede. |
| **[ADR-SVALINN-05]** | **Onboarding via CSR** | Geração de chaves no Secure Enclave do dispositivo e assinatura via CSR. | Garante que a chave privada nunca saia do hardware do usuário. |
| **[ADR-SVALINN-06]** | **Renovação Automática** | Processo de rotação iniciado pelo SDK para evitar expiração de certificados. | Mantém a continuidade do serviço sem intervenção manual. |
| **[ADR-SVALINN-07]** | **Fluxo Zero Trust** | Combinação de mTLS e assinatura de payload para segurança total. | Elimina a necessidade de tokens de sessão no fluxo transacional. |
| **[ADR-SVALINN-08]** | **Governança e Revogação** | Auditoria multi-regional e distribuição de CRLs para bloqueio rápido. | Permite revogar dispositivos comprometidos em tempo hábil. |
| **[ADR-SVALINN-09]** | **API gRPC** | Contrato de serviço via gRPC/Protobuf para gestão de certificados. | Define interfaces estritas e eficientes para automação e integração. |
