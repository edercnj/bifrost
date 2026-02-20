---
id: yggdrasil-sidecar-injection
title: Yggdrasil Sidecar Injection Spec
type: Infrastructure-Spec
version: 1.1.0
owner: Bifrost Data Platform Team
status: Draft
---

## 💉 Yggdrasil Sidecar Automatic Injection

## 1. Visão Geral

O **Yggdrasil Sidecar** é o agente de dados universal que deve acompanhar
obrigatoriamente qualquer serviço que necessite de persistência no ecossistema
Bifrost. A injeção automatizada via **Mutating Admission Webhook** garante que
os desenvolvedores não precisem configurar drivers de banco ou chaves de
criptografia SiP manualmente.

## 2. Fluxo de Mutação

O **Brokkr (Operator Local)** intercepta a criação do Pod e aplica as
modificações necessárias para garantir o **Data Path** local.

```mermaid
sequenceDiagram
    participant K8s as K8s API Server
    participant Brokkr as ⚒️ Brokkr Webhook
    participant Pod as 🐦 Huginn Pod Spec
    participant Vault as 🔐 Vault (Svalinn)

    K8s->>Brokkr: AdmissionReview (Pod Request)
    Brokkr->>Vault: Recupera DEK para SiP (AES-256)
    Brokkr->>Pod: Injeta container 'yggdrasil-sidecar'
    Brokkr->>Pod: Monta PVC Criptografado (/var/lib/yggdrasil/sip)
    Brokkr->>Pod: Injeta Secret 'yggdrasil-sip-keys'
    Pod-->>K8s: Spec Modificado (Ready)
```

---

## 3. Especificação do Container Injetado

Abaixo, a definição técnica do container que será injetado em paralelo ao
Huginn.

```yaml
containers:
  - name: yggdrasil-sidecar
    image: bifrost.io/yggdrasil-sidecar:v2.2.0
    ports:
      - containerPort: 50052 # Porta distinta para evitar conflito com OPA
        name: ygg-grpc
    env:
      - name: YGG_SIP_ENABLED
        value: "true"
      - name: YGG_SIP_KEY
        valueFrom:
          secretKeyRef:
            name: yggdrasil-sip-keys
            key: encryption-key
    resources:
      limits:
        cpu: "1000m"
        memory: "1Gi" # Necessário para Cache L1 (Otter)
    volumeMounts:
      - name: sip-storage
        mountPath: /var/lib/yggdrasil/sip
      - name: svalinn-certs
        mountPath: /etc/svalinn/certs
        readOnly: true
```

---

## 4. Gerenciamento de Volumes (SiP Persistence)

Para o funcionamento do modo **SiP (Stand-in Processing)**, o webhook deve
garantir a presença de um volume persistente (PVC) de alta performance (Local
PV).

| Recurso       | Tipo            | Ponto de Montagem        | Finalidade                                                |
| :------------ | :-------------- | :----------------------- | :-------------------------------------------------------- |
| `sip-storage` | PVC (Local SSD) | `/var/lib/yggdrasil/sip` | Armazenamento de WALs criptografados durante falha do DB. |
| `sip-keys`    | Secret          | Env Var                  | Chave AES-256-GCM para criptografia em repouso.           |
| `otter-cache` | emptyDir (RAM)  | Cache Interno            | Memória para o cache L1 (Heap Otter).                     |

---

## 5. Estratégia de Readiness (Health Check)

O container principal (**Huginn**) só deve ser considerado `Ready` após o
**Yggdrasil Sidecar** confirmar que o mapa de topologia foi baixado e o cache L1
está aquecido.

- **Liveness Probe:** Verifica o socket gRPC em `localhost:50052`.
- **Readiness Probe:** Valida se `ygg_sidecar_topology_version` > 0.

---

## 6. Configurações de Resiliência Injetadas

O webhook configura limites agressivos para proteger o nó em caso de falha
massiva:

1. **Soft Limit (70% PVC):** O Sidecar começa a emitir alertas de "Disk
   Pressure".
2. **Hard Limit (90% PVC):** O Sidecar retorna `HTTP 507` e para de aceitar
   novos eventos no buffer SiP para evitar corrupção de dados.
3. **Poison Pill:** Se um registro no buffer falhar repetidamente, ele é movido
   para `/var/lib/yggdrasil/sip/dlq`.

---

**Referências:**

- [Yggdrasil Sidecar Deep Dive](./yggdrasil-sidecar.md)
- [Bifrost Platform Architecture](./Bifrost.md)
- [Yggdrasil Topology Store](./Yggdrasil.md)
