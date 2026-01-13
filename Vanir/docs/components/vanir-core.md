---
id: vanir-core
title: Vanir Core (Command Processor)
type: Component-Architecture
version: 3.0.0
compatibility: ["vanir-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "RabbitMQ"]
domain: MasterData-Core
owners: ["Bifrost Core Team"]
status: Final
---

# Vanir Core (Command Processor)

**Vanir Core** é o "Cérebro" dos Dados Mestres. Ele é um worker que consome Comandos (intenções) da API, executa regras de negócio complexas e persiste o estado canônico.

## 1. Arquitetura Interna

O Core segue a arquitetura **Hexagonal (Ports & Adapters)**.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Vanir_Core ["Vanir Core (Worker)"]
        CmdConsumer[RabbitMQ Consumer]

        subgraph Domain
            Onboarding[Onboarding Service]
            Placement[Placement Service]
            Lifecycle[Lifecycle Service]
        end

        Repo[Merchant Repository]

        CmdConsumer -- "CreateMerchant" --> Onboarding
        Onboarding -- "Calcula Stamp" --> Placement
        Onboarding -- "Persiste" --> Repo
    end

    Repo --> DB[(YugabyteDB Global)]
```

---

## 2. Lógica de Negócio

### 2.1 Onboarding & Placement

Quando um novo lojista entra:

1.  **Validação KYB**: Checa CNPJ na Receita Federal (Mock).
2.  **Placement (Geo-Sharding)**:
    - Se `Address` é "São Paulo" -> Define `HomeStamp` como `br-se1`.
    - Se `Address` é "Frankfurt" -> Define `HomeStamp` como `eu-central1`.
3.  **Persistência**: Grava no Global Store.
4.  **Emissão de Evento**: O CDC (Controller) pegará a mudança e replicará para o Stamp destino.

### 2.2 Suspensão e Bloqueio

Mudanças de status (`ACTIVE` -> `SUSPENDED`) disparam revogação automática de certificados via integração assíncrona com Svalinn.

---

## 3. Configuração

| Variável         | Tipo   | Padrão   | Descrição             |
| :--------------- | :----- | :------- | :-------------------- |
| `DEFAULT_REGION` | String | `br-se1` | Fallback de Placement |
| `KYB_ENABLED`    | Bool   | `true`   | Validação externa     |

---

## 4. Observabilidade

| Nome da Métrica             | Tipo    | Descrição                   |
| :-------------------------- | :------ | :-------------------------- |
| `vanir_commands_processed`  | Counter | Total de comands (ack/nack) |
| `vanir_placement_decisions` | Counter | Distribuição de regiões     |
