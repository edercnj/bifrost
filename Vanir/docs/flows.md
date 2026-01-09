---
id: vanir-flows
title: Fluxos de Negócio Detalhados
type: Documentation
version: 3.0.0
---

## Sobre os Fluxos

Este documento detalha os diagramas de sequência das principais operações de negócio suportadas pelo Vanir API Gateway.

## 1. Onboarding de Merchants

O processo de entrada de novos clientes.

### 1.1 Pessoa Jurídica (Corporate)

Validação de CNPJ e Sócios.

```mermaid
sequenceDiagram
    autonumber
    participant P as Partner (ERP)
    participant API as Vanir API
    participant Q as RabbitMQ
    participant CORE as Vanir Core
    participant EXT as Receita Federal (Broker)

    P->>API: POST /v1/merchants/onboarding/pj (Payload)
    activate API

    Note right of API: Validação Síncrona
    API->>API: Valida JSON Schema
    API->>API: Valida formato CNPJ (Luhn)

    alt Inválido
        API-->>P: 400 Bad Request (Problem Details)
    else Válido
        API->>Q: Publish (vanir.cmd.merchant.onboard.pj)
        API-->>P: 202 Accepted (Command ID)
    end
    deactivate API

    Note right of Q: Processamento Assíncrono
    Q->>CORE: Consume Message
    activate CORE
    CORE->>CORE: Deduplicação (Idempotency)
    CORE->>EXT: Consulta CNPJ
    EXT-->>CORE: Dados Cadastrais

    alt CNPJ Inapto ou Fraude
        CORE->>CORE: Marca Merchant como REJEITADO
        CORE->>P: Webhook / Callback (Opcional)
    else Sucesso
        CORE->>CORE: Cria Merchant + Contas
        CORE->>CORE: Define Limites Iniciais
    end
    deactivate CORE
```

### 1.2 Pessoa Física (Individual)

Validação de CPF e Idade.

```mermaid
sequenceDiagram
    autonumber
    participant P as Partner App
    participant API as Vanir API
    participant Q as RabbitMQ
    participant CORE as Vanir Core

    P->>API: POST /v1/merchants/onboarding/pf
    activate API
    API->>API: Valida CPF & Idade > 18

    alt Menor de Idade
        API-->>P: 400 Bad Request (Regra de Negócio)
    else Válido
        API->>Q: Publish (vanir.cmd.merchant.onboard.pf)
        API-->>P: 202 Accepted
    end
    deactivate API
```

---

## 2. Provisionamento de Terminais

Processo polimórfico para ativar dispositivos.

```mermaid
sequenceDiagram
    autonumber
    participant D as Device (POS/App)
    participant API as Vanir API
    participant Q as RabbitMQ
    participant CORE as Vanir Core
    participant HSM as Security Module

    D->>API: POST /v1/terminals/provision (Hardware ID)
    activate API

    Note right of API: Discriminator: TYPE
    alt Type = SMARTPOS
        API->>API: Valida Serial Number
    else Type = SMARTPHONE
        API->>API: Valida SafetyNet / Root
    end

    API->>Q: Publish (vanir.cmd.terminal.provision)
    API-->>D: 202 Accepted
    deactivate API

    Q->>CORE: Consume
    activate CORE
    CORE->>HSM: Gerar Chaves de Criptografia (TMK/DUKPT)
    HSM-->>CORE: Chaves
    CORE->>CORE: Associa Terminal ao Merchant
    deactivate CORE
```

---

## 3. Ciclo de Vida (Lifecycle)

### 3.1 Mudança de Endereço (Relocation & Re-homing)

Se o merchant muda de região, ele pode precisar ser migrado para outro "Shard" ou "Stamp" (Unidade de processamento regional).

```mermaid
sequenceDiagram
    autonumber
    participant P as Partner
    participant API as Vanir API
    participant Q as RabbitMQ
    participant CORE as Vanir Core
    participant YGG as Yggdrasil (Router)

    P->>API: POST /v1/merchants/{id}/relocation
    activate API
    API->>Q: Publish (vanir.cmd.merchant.relocate)
    API-->>P: 202 Accepted
    deactivate API

    Q->>CORE: Consume
    activate CORE
    CORE->>CORE: Verifica Região do Novo Endereço

    alt Mesma Região
        CORE->>CORE: Atualiza Endereço (Simples)
    else Nova Região (Cross-Stamp)
        CORE->>YGG: Solicita Re-homing
        YGG->>CORE: Inicia Migração de Shard
        Note right of CORE: Processo complexo de lock e move
    end
    deactivate CORE
```

### 3.2 Transferência de Titularidade

```mermaid
sequenceDiagram
    autonumber
    participant P as Partner
    participant API as Vanir API
    participant Q as RabbitMQ
    participant CORE as Vanir Core
    participant RISK as Risk Engine

    P->>API: POST /v1/merchants/{id}/ownership-transfer
    activate API
    API->>Q: Publish
    API-->>P: 202 Accepted
    deactivate API

    Q->>CORE: Consume
    activate CORE
    CORE->>CORE: Freeze Merchant (Block Payouts)
    CORE->>RISK: Analisa Novo Titular (KYC)

    alt Aprovado
        RISK-->>CORE: OK
        CORE->>CORE: Atualiza Titular
        CORE->>CORE: Unfreeze
    else Reprovado
        RISK-->>CORE: High Risk
        CORE->>CORE: Mantém Bloqueio / Requer Manual
    end
    deactivate CORE
```
