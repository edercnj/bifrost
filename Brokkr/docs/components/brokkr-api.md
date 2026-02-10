---
id: brokkr-api
title: Brokkr API (Webhooks)
type: Component-Architecture
version: 3.0.0
compatibility: ["brokkr-v3.0"]
tech_stack: ["Go 1.22", "Webhook Server"]
domain: Infrastructure-API
owners: ["Bifrost Platform Team"]
status: Final
---

# Brokkr API (Webhooks)

Ao contrário de serviços REST tradicionais, a "API" do Brokkr é primariamente
composta de **Admission Webhooks** do Kubernetes.

## 1. Arquitetura Interna

O servidor de Webhook intercepta requisições ao K8s API Server antes da
persistência (etcd).

### 1.1 Visão Modular

```mermaid
graph TD
    APIServer[K8s API Server] -- "AdmissionReview" --> Webhook[Brokkr Webhook]
    Webhook -- "Validate" --> Validator
    Webhook -- "Mutate" --> Mutator

    Validator -- "Allowed/Denied" --> Webhook
    Mutator -- "Patch (JSON)" --> Webhook
```

---

## 2. Especificações da API

### 2.1 Mutating Webhook (`/mutate-v1-cell`)

Injeta padrões automaticamente.

- **Sidecar Injection**: Ouve por Pods com anotação `bifrost.io/inject-sidecar:
  true` e injeta o container `yggdrasil-sidecar`.
- **Defaults**: Se `resources` não for especificado na Célula, aplica valores
  padrão do `StampConfig`.

### 2.2 Validating Webhook (`/validate-v1-cell`)

Impede configurações inválidas ou perigosas.

- **Imutabilidade**: Impede mudança do `tenant` de uma Célula existente (requer
  recriação).
- **Verificação de Tier**: Garante que o `tier` solicitado existe no catalogo.
- **Quota Check**: Impede criação se o Stamp estiver sem capacidade (embora o
  Sindri deva verificar isso antes).

---

## 3. Configuração

| Variável        | Tipo | Padrão           | Descrição                     |
| :-------------- | :--- | :--------------- | :---------------------------- |
| `TLS_CERT_PATH` | Path | `/etc/certs/tls` | Obrigatório para Webhooks K8s |

---

## 4. Observabilidade

| Nome da Métrica                             | Tipo    | Descrição                    |
| :------------------------------------------ | :------ | :--------------------------- |
| `controller_runtime_webhook_requests_total` | Counter | Requisições interceptadas    |
| `brokkr_injection_errors`                   | Counter | Falhas na injeção de sidecar |
