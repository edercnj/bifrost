---
id: huginn-api
title: Huginn API (Gateway)
type: Component-Architecture
version: 3.0.0
compatibility: ["huginn-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "gRPC", "mTLS"]
domain: Payments-Gateway
owners: ["Bifrost Platform Team"]
status: Draft
---

# Huginn API (Gateway)

## 1. Papel e Responsabilidade

O **Huginn Gateway** é o ponto de entrada para transações de pagamento.

### 1.1 Responsabilidades

| Responsabilidade         | Descrição                        |
| :----------------------- | :------------------------------- |
| **mTLS Termination**     | Termina mTLS dos SDKs Muninn     |
| **Protocol Translation** | Traduz HTTP/2 para gRPC interno  |
| **Request Validation**   | Valida e sanitiza requisições    |
| **CRL Checking**         | Verifica certificados contra CRL |

---

## 2. Interfaces

### 2.1 Endpoints Externos

| Endpoint     | Protocolo         | Descrição                |
| :----------- | :---------------- | :----------------------- |
| `/authorize` | HTTP/2 + Protobuf | Autorização de pagamento |
| `/capture`   | HTTP/2 + Protobuf | Captura de transação     |
| `/cancel`    | HTTP/2 + Protobuf | Cancelamento             |
| `/refund`    | HTTP/2 + Protobuf | Estorno                  |

---

## 3. Segurança

- mTLS obrigatório (Svalinn CA)
- Certificate validation
- CRL checking via Yggdrasil Sidecar
- Rate limiting per merchant

---

## 4. Referências

- [Huginn.md](../Huginn.md)
- [huginn-core.md](./huginn-core.md)
