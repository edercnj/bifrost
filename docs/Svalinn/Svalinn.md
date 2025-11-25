---
id: svalinn-pki-service 
title: Svalinn 
type: Security-Spec 
version: 1.0.0 
tech_stack: [ "Go 1.21", "HashiCorp Vault (PKI Engine)", "Cert-Manager", "SPIFFE/SPIRE" ]
domain: 
Security-Core owners: [ "Bifrost Security Team" ] 
status: Draft
---

# 🛡️ Svalinn

**Tipo:** Global PKI Authority / Certificate Manager
**Escopo:** Global (Control Plane)
**Responsabilidade:** Gerenciar o ciclo de vida de identidades criptográficas (mTLS) para dispositivos (Muninn) e serviços (Huginn/Sidecars).

## 0. Glossário Ubíquo (Domain Dictionary)

|Termo|Definição|
|---|---|
|**Svalinn**|O "Escudo". Autoridade Certificadora (CA) que emite certificados digitais para proteger a comunicação.|
|**mTLS**|Mutual TLS. Protocolo onde Cliente e Servidor apresentam certificados X.509 para provar identidade antes de trocar dados.|
|**CSR**|Certificate Signing Request. Arquivo gerado no dispositivo contendo a Chave Pública, enviado ao Svalinn para assinatura.|
|**Secure Enclave**|Área de hardware do dispositivo (Mobile/POS) onde a Chave Privada é gerada e nunca sai.|
|**SPIFFE ID**|Identificador padronizado (URI) embutido no certificado (ex: spiffe://bifrost.io/merchant/M-123/device/POS-01).|
|**CRL / OCSP**|Mecanismos de revogação para invalidar certificados comprometidos antes da expiração.|
| **Shamir (SSS)** | *Shamir's Secret Sharing*. Algoritmo criptográfico que divide um segredo (ex: Chave Mestra) em múltiplas partes distribuídas, exigindo um quórum mínimo para reconstrução (ex: 3 de 5). |

## 1. Sumário Executivo

O **Svalinn** é o pilar de segurança Zero Trust do Bifrost. Ele elimina a necessidade de tokens de sessão (JWT/OAuth2) no fluxo transacional crítico.

Em vez de "fazer login", cada dispositivo (SDK) e cada microserviço possui uma identidade criptográfica forte (Certificado X.509) emitida pelo Svalinn. Isso permite que a autenticação seja feita matematicamente na camada de rede (Handshake TCP/TLS), removendo a latência de validação de token e garantindo que, mesmo se o Banco de Dados de Identidade cair, as transações continuem fluindo.

## 2. Stack Tecnológico

| Componente | Tecnologia | Função |
| :--- | :--- | :--- |
| **Core PKI** | **HashiCorp Vault** | Engine de segredos open-source que armazena as chaves privadas e assina certificados. |
| **Segurança Mestra** | **Shamir's Secret Sharing** | Mecanismo matemático que divide a chave mestra em fragmentos humanos, eliminando dependência de HSM proprietário. |
| **Intermediate CA** | **Svalinn Service (Go)** | Interface de negócio que valida regras antes de pedir ao Vault para assinar. |
| **Storage** | **YugabyteDB Global Stretched** | Armazena metadados de auditoria e logs de emissão (o Vault usa seu próprio storage backend, geralmente Consul ou o próprio YB). |
| **Protocolo** | **ACME / SCEP** | Padrões de automação para renovação de certificados sem intervenção humana. |

## 3. Arquitetura de Confiança

O Svalinn opera em uma hierarquia de confiança para garantir que a validação funcione em qualquer Célula ou Stamp, mesmo offline.

### 3.1 Cadeia de Confiança (Hierarquia Híbrida)

Para evitar que a Chave Raiz fique exposta online, adotamos o modelo de **Offline Root CA**.

1. **Bifrost Root CA (Offline):** Gerada em um computador desconectado da internet (Air-gapped) usando OpenSSL. A chave privada fica em um cofre físico (USB Drive criptografado).
2. **Svalinn Intermediate CA (Vault):**
    * O Vault gera um CSR.
    * O Operador leva o CSR para o computador offline, assina com a Root CA e traz o certificado assinado de volta para o Vault.
    * **Resultado:** O Vault tem poder para emitir certificados de dispositivos, mas se for comprometido, basta revogar a Intermediária, sem perder a Raiz.
3. **Leaf Certificate (Dispositivo):** O certificado final emitido pelo Vault para o SDK.

### 3.2 Validação Descentralizada (O Pulo do Gato)

Como o Sidecar do Huginn possui a **Root CA Pública**, ele pode validar matematicamente se o certificado do SDK é válido **sem consultar o Svalinn**.

* **Cenário**: SDK (Stamp A) conecta no Stamp B.
* **Ação**: O Sidecar do Stamp B verifica: "Este certificado foi assinado pelo Svalinn? Sim. A assinatura é válida? Sim. Expirou? Não."
* **Resultado**: Conexão aceita. O MerchantID é extraído do campo Subject Alternative Name (SAN) do certificado.

## 4. Ciclos de Vida de Identidade

## 4.1 Onboarding (Ativação de Dispositivo)

Este é o único momento em que a autenticação humana (Login/Senha ou Activation Code) é necessária.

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

## 4.2 Renovação Automática (Rotation)

Para evitar outages por certificados expirados, o SDK inicia a renovação proativamente.

* **Trigger**: O SDK detecta que o certificado expira em < 30 dias.
* **Ação**: O SDK gera um novo par de chaves e envia um novo CSR para o Svalinn, autenticando-se com o certificado atual (mTLS).
* **Troca**: O Svalinn emite o novo certificado. O SDK substitui o antigo atomicamente.

## 5. Fluxo Transacional Seguro (Zero Trust)

Como a transação ocorre sem login, utilizando a identidade mTLS.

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

## 6. Governança e Revogação

>Nota: Logs de emissão de certificados são gravados com garantia de persistência multi-regional. É matematicamente impossível um atacante comprometer uma região e apagar os rastros da emissão de um certificado malicioso, pois o log já terá sido replicado para outra região.

O que acontece se um POS for roubado?

### 6.1 Revogação Rápida (CRL/OCSP)

* **Comando**: O Lojista clica em "Bloquear Maquininha" no Portal.
* **Publicação**: O Svalinn adiciona o Serial Number do certificado na CRL (Certificate Revocation List).
* **Distribuição**: A CRL é empurrada para todos os Sidecars/Ingresses via **Heimdall** ou atualizada no cache do Sidecar a cada 5 minutos.
* **Bloqueio**: Na próxima tentativa de conexão, o Sidecar consulta a CRL local, vê o serial bloqueado e rejeita o Handshake TLS.

## X. Especificação de Contratos (API de Gestão)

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

## Y. Dependências Explícitas

* **Keycloak**: Para validação inicial do código de ativação.
* **HashiCorp Vault**: Motor de PKI e armazenamento seguro de chaves privadas (Unseal manual ou Auto-Unseal).
* **YugabyteDB Global**: Para logs de auditoria do Svalinn.
