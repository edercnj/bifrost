---
id: svalinn-pki-service
title: Svalinn
type: Security-Spec
version: 1.1.0 (Zero-Trust)
compatibility: ["bifrost-v2.1", "muninn-v2.1"]
tech_stack:
  ["Go 1.21", "HashiCorp Vault", "Cert-Manager", "SPIFFE/SPIRE", "YugabyteDB"]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Draft
---

## Histórico de Versões

| Versão | Data       | Autor             | Descrição                                                                                                      |
| ------ | ---------- | ----------------- | -------------------------------------------------------------------------------------------------------------- |
| 1.1.0  | 2025-11-27 | Bifrost Architect | Refatoração completa para o Golden Template. Inclusão de ADRs 01-09. Adição de nota mitológica e diagramas C4. |

# 🛡️ Svalinn

**Tipo:** Global PKI Authority / Certificate Manager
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

---

## 1. Sumário Executivo

O **Svalinn** é o pilar de segurança **Zero Trust** do Bifrost. Ele elimina a necessidade de tokens de sessão (JWT/OAuth2) no fluxo transacional crítico, substituindo logins efêmeros por identidades criptográficas fortes e duradouras.

> **Nota Mitológica:** Na mitologia nórdica, Svalinn ("O Resfriador") é o escudo lendário que se posta diante do Sol para impedir que as montanhas e o mar queimem com seu calor. Analogamente, este componente é o escudo criptográfico que protege a plataforma Bifrost, interceptando e validando cada conexão antes que ela possa tocar o núcleo do sistema.

Em vez de "fazer login", cada dispositivo (SDK Muninn) e cada microserviço possui uma identidade criptográfica forte (Certificado X.509) emitida pelo Svalinn. Isso permite que a autenticação seja feita matematicamente na camada de rede (Handshake TCP/TLS), removendo a latência de validação de token e garantindo que, mesmo se o Banco de Dados de Identidade cair, as transações continuem fluindo.

O sistema opera sob o princípio de **"Identity as Perimeter"**: não existem redes confiáveis, apenas identidades confiáveis provadas criptograficamente.

---

## 2. Stack Tecnológico

A arquitetura de segurança utiliza componentes de mercado robustos para gestão de chaves e segredos, evitando implementações criptográficas proprietárias ("Don't roll your own crypto").

| Domínio              | Componente           | Tecnologia / Padrão         | Justificativa Arquitetural                                                                                        |
| :------------------- | :------------------- | :-------------------------- | :---------------------------------------------------------------------------------------------------------------- |
| **Core PKI**         | **PKI Engine**       | **HashiCorp Vault**         | Engine de segredos open-source que armazena as chaves privadas intermediárias e assina certificados.              |
| **Segurança Mestra** | **Unseal Mechanism** | **Shamir's Secret Sharing** | Mecanismo matemático que divide a chave mestra em fragmentos humanos, eliminando dependência de HSM proprietário. |
| **Intermediate CA**  | **Service Layer**    | **Go (Golang) 1.21+**       | Interface de negócio que valida regras (Activation Code, Fingerprint) antes de pedir ao Vault para assinar.       |
| **Storage**          | **Audit Log**        | **YugabyteDB Global**       | Armazena metadados de auditoria e logs de emissão com replicação multi-regional.                                  |
| **Protocolo**        | **Automation**       | **ACME / SCEP**             | Padrões de automação para renovação de certificados sem intervenção humana.                                       |

---

## 3. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a estrutura de confiança e os componentes que compõem o sistema de PKI.

### 3.1 Drivers Arquiteturais

1.  **Zero Trust Networking:** Nenhuma conexão é confiável por padrão. A autenticação é mútua e obrigatória para todos os saltos de rede.
2.  **Offline Root CA:** A chave raiz nunca toca a rede. Ela vive em um cofre físico e só é usada em cerimônias solenes para assinar CAs Intermediárias.
3.  **Validação Descentralizada:** A verificação de identidade ocorre na borda (Sidecars), sem chamadas síncronas ao Svalinn, garantindo baixa latência e resiliência a falhas do Control Plane.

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
        System(huginn, "Huginn", "Serviço que valida identidade")
    }

    System_Ext(keycloak, "Keycloak", "Validação de Código de Ativação")
    System_Ext(vault, "HashiCorp Vault", "Motor de Assinatura (PKI)")

    Rel(merchant, muninn, "Digita Código", "UI")
    Rel(muninn, svalinn, "Envia CSR", "gRPC/mTLS")
    Rel(svalinn, keycloak, "Valida Código", "HTTPS")
    Rel(svalinn, vault, "Assina CSR", "Mecanismo Interno")
    Rel(operator, vault, "Unseal (Shamir)", "UI/CLI")
    Rel(huginn, svalinn, "Busca CRLs", "Async")
```

#### 3.2.2 Diagrama de Containers (Nível 2)

Detalha a separação entre a lógica de negócio (Svalinn Service) e o motor criptográfico (Vault).

```mermaid
graph TB
    subgraph Control_Plane ["🔒 Control Plane"]
        style Control_Plane fill:#e8f5e9,stroke:#4caf50

        Svalinn_Svc["🛡️ Svalinn Service (Go)"]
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

1.  **Global:** O Cluster Svalinn/Vault reside no Control Plane Global.
2.  **Regional:** As CAs Intermediárias e as CRLs são distribuídas para os Stamps Regionais para permitir validação local.
3.  **Local (Device):** O certificado final reside no hardware do usuário.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 Onboarding (Ativação de Dispositivo)

Este é o único momento em que a autenticação humana (Login/Senha ou Activation Code) é necessária para "bootstrapar" a confiança.

```mermaid
sequenceDiagram
    autonumber
    participant User as 👤 Lojista
    participant SDK as 📱 Muninn (SDK)
    participant Svalinn as 🛡️ Svalinn API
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

    Note over Svalinn, Vault: Assinatura Delegada
    Svalinn->>Vault: Write PKI/Sign (CSR, TTL=1y)
    Vault-->>Svalinn: Certificado X.509 Assinado

    Svalinn->>Svalinn: Grava Audit Log

    Svalinn-->>SDK: Retorna Certificado + Chain

    Note over SDK: 4. Armazenamento Seguro
    SDK->>SDK: SaveToKeychain(Cert + PrivKey)
```

### 4.2 Renovação Automática (Rotation)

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

### 4.3 Fluxo Transacional Seguro (Zero Trust)

Demonstra como a transação ocorre sem login, utilizando a identidade mTLS e assinatura de payload.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn
    participant Ingress as 🚪 Ingress/Sidecar (Stamp A/B)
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

### 5.1 Cadeia de Confiança (Hierarquia Híbrida)

Para evitar que a Chave Raiz fique exposta online, adotamos o modelo de **Offline Root CA**.

1.  **Bifrost Root CA (Offline):** Gerada em um computador desconectado da internet (Air-gapped) usando OpenSSL. A chave privada fica em um cofre físico (USB Drive criptografado).
2.  **Svalinn Intermediate CA (Vault):** O Vault gera um CSR. O Operador leva o CSR para o computador offline, assina com a Root CA e traz o certificado assinado de volta para o Vault.
3.  **Resultado:** O Vault tem poder para emitir certificados de dispositivos, mas se for comprometido, basta revogar a Intermediária, sem perder a Raiz.

### 5.2 Validação Descentralizada (O Pulo do Gato)

Como o Sidecar do Huginn possui a **Root CA Pública**, ele pode validar matematicamente se o certificado do SDK é válido **sem consultar o Svalinn**.

- **Cenário:** SDK (Stamp A) conecta no Stamp B.
- **Ação:** O Sidecar do Stamp B verifica: "Este certificado foi assinado pelo Svalinn? Sim. A assinatura é válida? Sim. Expirou? Não."
- **Resultado:** Conexão aceita. O MerchantID é extraído do campo Subject Alternative Name (SAN) do certificado.

---

## 6. Governança e Operação

### 6.1 Matriz de Autenticação

| Persona         | Método              | Provedor | Contexto                         |
| --------------- | ------------------- | -------- | -------------------------------- |
| **Dispositivo** | mTLS + Payload Sign | Svalinn  | Transações financeiras.          |
| **Serviço**     | mTLS (SPIFFE)       | Svalinn  | Comunicação interna (East-West). |
| **Humano**      | OIDC                | Keycloak | Acesso ao Portal e Backoffice.   |

### 6.2 Revogação Rápida (CRL/OCSP)

O que acontece se um POS for roubado?

1.  **Comando:** O Lojista clica em "Bloquear Maquininha" no Portal.
2.  **Publicação:** O Svalinn adiciona o Serial Number do certificado na CRL (Certificate Revocation List).
3.  **Distribuição:** A CRL é empurrada para todos os Sidecars/Ingresses via **Heimdall** ou atualizada no cache do Sidecar a cada 5 minutos.
4.  **Bloqueio:** Na próxima tentativa de conexão, o Sidecar consulta a CRL local, vê o serial bloqueado e rejeita o Handshake TLS.

> **Nota:** Logs de emissão de certificados são gravados com garantia de persistência multi-regional. É matematicamente impossível um atacante comprometer uma região e apagar os rastros da emissão de um certificado malicioso.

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

---

## 8. Especificações de Interfaces (Contratos)

### X.1 API de Gestão (gRPC)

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
```

---

## 9. Dependências Explícitas

| Componente  | Dependência         | Criticidade | Impacto da Falha                                | Mitigação                                      |
| :---------- | :------------------ | :---------- | :---------------------------------------------- | :--------------------------------------------- |
| **Svalinn** | **HashiCorp Vault** | **Crítica** | Incapacidade total de assinar certificados.     | **Unseal Manual:** Operador restaura serviço.  |
| **Svalinn** | **Keycloak**        | **Alta**    | Falha no Onboarding de novos devices.           | **Retry:** Lojista tenta novamente.            |
| **Svalinn** | **YugabyteDB**      | **Média**   | Perda de logs de auditoria (não para operação). | **Queue:** Logs em disco até DB voltar.        |
| **Svalinn** | **Heimdall**        | **Média**   | CRLs desatualizadas na borda.                   | **Cache:** Sidecars usam última CRL conhecida. |

---

## 10. Registros de Decisão Arquitetural (ADRs)

| ID                   | Título                        | Impacto neste Componente                                                             |
| :------------------- | :---------------------------- | :----------------------------------------------------------------------------------- |
| **[ADR-SVALINN-01]** | **Svalinn como PKI Global**   | Define o Svalinn como a autoridade central de identidade Zero Trust.                 |
| **[ADR-SVALINN-02]** | **Vault + Shamir**            | Estabelece o uso do Vault como engine e Shamir para proteção da chave mestra.        |
| **[ADR-SVALINN-03]** | **Offline Root CA**           | Define a hierarquia de confiança com Root desconectada para segurança máxima.        |
| **[ADR-SVALINN-04]** | **Validação Descentralizada** | Permite que Sidecars validem certificados localmente sem depender do Svalinn online. |
| **[ADR-SVALINN-05]** | **Onboarding via CSR**        | Garante que a chave privada seja gerada no dispositivo e nunca trafegue na rede.     |
| **[ADR-SVALINN-06]** | **Renovação Automática**      | Define o fluxo de rotação iniciado pelo SDK para evitar expiração.                   |
| **[ADR-SVALINN-07]** | **Fluxo Zero Trust**          | Combina mTLS com assinatura de payload para segurança total.                         |
| **[ADR-SVALINN-08]** | **Governança e Revogação**    | Estabelece auditoria global e distribuição de CRLs.                                  |
| **[ADR-SVALINN-09]** | **API gRPC**                  | Define o contrato de serviço para gestão de certificados.                            |

---

## Apêndice: Recomendações de Remoção

_Nenhuma seção foi removida. Todo o conteúdo original foi integrado à nova estrutura para enriquecer as definições técnicas._
