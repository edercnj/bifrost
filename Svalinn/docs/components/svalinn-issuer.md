---
id: svalinn-issuer
title: Svalinn Issuer (Workload Identity Service)
type: Component-Architecture
version: 1.0.0
compatibility: ["svalinn-v2.3", "cert-manager-v1.12"]
tech_stack: ["Java 21", "Quarkus 3.x", "Cert-Manager", "K8s Webhook"]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Draft
---

**Tipo:** Componente (Service / K8s Controller)
**Responsabilidade:** Serviço que implementa a interface de `ExternalIssuer` do
cert-manager. Ele valida solicitações de certificado de Pods (convertendo tokens
K8s Service Account em provas de identidade) e as encaminha para o Svalinn Core.

---

## 1. Visão Geral

O **Svalinn Issuer** (anteriormente referido como integração K8s ou Webhook) é
um serviço dedicado que roda dentro do cluster Kubernetes. Ele atua como uma
ponte segura entre a orquestração de containers e a autoridade certificadora
central.

### 1.1 Objetivos (US-SVA-08)

1. **Workload Identity:** Cada Pod possui uma identidade única e atestável
   (`SPIFFE ID`).
2. **Automação:** Rotação automática antes da expiração, sem restart do Pod (via
   montagem de volume dinâmico).
3. **Segurança:** Uso de _K8s Token Volume Projection_ para provar a identidade
   do Pod sem compartilhar segredos de longa duração.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Svalinn Issuer (K8s)

    Container_Boundary(k8s_cluster, "Kubernetes Cluster") {
        Container(pod, "Workload Pod", "Container", "Service Account: 'backend'")
        Container(cert_manager, "Cert-Manager", "Controller", "Gerencia ciclo de vida")
        Container(svalinn_issuer, "Svalinn Issuer", "Go", "Traduz CSRs do K8s e valida ServiceAccount Tokens")
    }

    System_Ext(svalinn_core, "Svalinn Core", "Authority")

    Rel(cert_manager, svalinn_issuer, "1. Create CertificateRequest", "K8s API")
    Rel(svalinn_issuer, svalinn_core, "2. SignIdentity(CSR + SAToken)", "gRPC")
    Rel(svalinn_core, svalinn_issuer, "3. Returns Cert", "gRPC")
    Rel(svalinn_issuer, cert_manager, "4. Status Update", "K8s API")
    Rel(cert_manager, pod, "5. Mount Secret", "File System")
```

---

## 3. Fluxo de Emissão

O fluxo segue o padrão ACME/External Issuer do cert-manager, adaptado para usar
Service Account Tokens como prova de identidade.

### 3.1 Construção do SPIFFE ID

O Svalinn impõe uma estrutura rígida para o _Subject Alternative Name (SAN)_ do
tipo URI (SPIFFE), garantindo consistência:

`spiffe://bifrost.io/ns/{namespace}/sa/{service_account}`

- **Trust Domain:** `bifrost.io` (Fixo)
- **Namespace:** K8s Namespace do Pod (ex: `payments`)
- **Service Account:** Nome da Service Account (ex: `checkout-api`)

> **Nota:** Identificadores adicionais, como `pod-name` ou `node-name`, podem
> ser incluídos nos metadados de auditoria, mas não compõem a identidade base de
> autorização para evitar explosão de cardinalidade em políticas de ACL.

### 3.2 Diagrama de Sequência

```mermaid
sequenceDiagram
    autonumber
    participant Pod
    participant CM as Cert-Manager
    participant Issuer as Svalinn Issuer
    participant Core as Svalinn Core
    participant K8sAPI as K8s API Server

    Note over Pod: Pod Inicia
    Pod->>CM: Solicita Certificado (via Annotation/Resource)

    Note over CM: Preparação
    CM->>CM: Gera Chave Privada + CSR
    CM->>Issuer: Cria recurso 'CertificateRequest'

    Note over Issuer: Validação
    Issuer->>K8sAPI: TokenReview(SA Token do Request)
    K8sAPI-->>Issuer: Authenticated (User: system:serviceaccount:payments:checkout-api)

    Issuer->>Issuer: Cross-check (CSR Subject vs Token Identity)

    Note over Issuer, Core: Assinatura
    Issuer->>Core: SignIdentity(CSR, Proof=SAToken, Type=K8s)
    Core->>Core: Validate Policy (Namespace Permitido?)
    Core-->>Issuer: Certificado Assinado

    Issuer->>CM: Atualiza CertificateRequest (Status: Ready)

    CM->>Pod: Grava Secret / Atualiza Volume Montado
```

---

## 4. Configuração

### 4.1 Custom Resource Definition (Issuer)

O `SvalinnIssuer` é um recurso customizado que configura a conexão com o control
plane.

```yaml
apiVersion: cert-manager.bifrost.io/v1
kind: SvalinnIssuer
metadata:
  name: svalinn-global-issuer
  namespace: security-system
spec:
  endpoint: "svalinn.security.svc.cluster.local:8443"
  caBundle: "base64-root-ca-bundle..."
  auth:
    serviceAccountRef:
      name: svalinn-connector-sa
```

### 4.2 Exemplo de Uso (Pod)

O desenvolvedor apenas anota o Pod ou define um objeto `Certificate`:

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: checkout-api-mtls
  namespace: payments
spec:
  secretName: mtls-secret
  duration: 24h
  renewBefore: 4h
  issuerRef:
    name: svalinn-global-issuer
    kind: SvalinnIssuer
    group: cert-manager.bifrost.io
  commonName: checkout-api # Opcional, ignorado em favor do SPIFFE
```

---

## 5. Referências

- **[US-SVA-08]:** História de usuário original.
- **[svalinn-core](./svalinn-core.md):** Serviço emissor.
