---
id: svalinn-injection-spec
title: Svalinn OPA Sidecar Injection
type: Infrastructure-Spec
version: 1.0.0
owner: Bifrost Platform Team
status: Draft
---

## 💉 Svalinn OPA Automatic Injection

## 1. Visão Geral

A injeção do sidecar Svalinn OPA é realizada via **Kubernetes Mutating Admission
Webhook**. Esse componente intercepta solicitações de criação de Pods e modifica
a especificação do Pod em tempo real para incluir o container de segurança,
garantindo que a política de **Identity as Perimeter** seja onipresente na
plataforma.

---

## 2. Fluxo de Injeção

O processo ocorre no nível do **Stamp Regional** e é orquestrado pelo **Brokkr**
ou por um controller de segurança dedicado no namespace `bifrost-system`.

```mermaid
sequenceDiagram
    participant K8s as K8s API Server
    participant Webhook as 🛡️ Svalinn Mutation Webhook
    participant Pod as 🐦 Huginn Pod Spec
    participant MinIO as 🪣 MinIO Global

    K8s->>Webhook: AdmissionReview (Pod Creation)
    Note over Webhook: Verifica Labels:<br/>app=huginn
    Webhook->>Pod: Injeta container 'svalinn-opa'
    Webhook->>Pod: Injeta volumes (Shared Cache)
    Webhook->>Pod: Configura ENV (MinIO_URL)
    Pod-->>K8s: Pod Spec Mutado
    K8s->>Pod: Scheduling & Start
    Pod->>MinIO: Polling Initial Bundle
```

---

## 3. Especificação da Mutação (YAML)

O webhook aplica o seguinte "patch" JSON à especificação do Pod original do
Huginn:

### 3.1 Container Sidecar

```yaml
containers:
  - name: svalinn-opa
    image: bifrost.io/svalinn-opa:v1.1.0
    args:
      - "run"
      - "--server"
      - "--config-file=/etc/opa/config.yaml"
      - "--addr=localhost:50051" # gRPC Interface
    ports:
      - containerPort: 50051
        name: opa-grpc
    resources:
      limits:
        cpu: "500m"
        memory: "512Mi"
    volumeMounts:
      - name: opa-bundle-cache
        mountPath: /var/lib/opa/bundles
```

### 3.2 Volumes e Config Maps

Para otimizar a performance e resiliência, o OPA utiliza um volume local para
persistir o último bundle baixado, auxiliando na **Sobrevivência Autônoma**.

```yaml
volumes:
  - name: opa-bundle-cache
    emptyDir: {}
  - name: opa-config
    configMap:
      name: svalinn-opa-global-config
```

---

## 4. Gatilhos de Injeção (Selectors)

O Webhook só atuará em namespaces e pods que possuam as seguintes marcações,
evitando impacto em componentes de infraestrutura pura:

- **Namespace Label:** `bifrost.io/cell-type: payment`
- **Pod Label:** `bifrost.io/inject-svalinn-opa: "true"`
- **Annotation:** `bifrost.io/policy-domain: "transaction"`

---

## 5. Reconciliação e Survival Mode

Caso o **Svalinn OPA** falhe ao iniciar ou não consiga baixar o bundle inicial
do **MinIO Global**:

1. O container de injeção entra em loop de retry.
2. O **Huginn** é impedido de iniciar (Readiness Probe falha) até que o PDP
   local esteja pronto.
3. Se o bundle já existir no volume `opa-bundle-cache`, o OPA inicia em **modo
   offline** (Survival Unit), garantindo a continuidade do negócio.

---

## 6. Governança

| Regra             | Descrição                                                                                     |
| :---------------- | :-------------------------------------------------------------------------------------------- |
| **Imutabilidade** | O sidecar não pode ser removido manualmente sem privilégios de Cluster Admin.                 |
| **Isolamento**    | O OPA escuta apenas em `localhost` (Internal Loopback), prevenindo acesso externo indesejado. |
| **Versão**        | A versão do OPA injetada é controlada globalmente via **Sindri** no Stamp-MGMT.               |

---

**Documentos Relacionados:**

- [Bifrost.md](./Bifrost.md)
- [svalinn-opa.md](./svalinn-opa.md)
- [Svalinn.md](./Svalinn.md)
