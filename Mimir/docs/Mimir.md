---
id: mimir-system
title: Mimir (Payment Protocols)
type: System-Architecture
version: 3.0.0
status: Final
owner: Bifrost Payments Team
---

## Mimir System

> **"The Well of Wisdom"**

O **Mimir** é o sistema responsável pela gestão centralizada de **Protocolos de Pagamento** e **Configurações Técnicas** do ecossistema Bifrost. Ele desacopla a complexidade de Schemes (EMV, Mandates, Criptografia) do domínio de negócio (Vanir).

---

## 1. Visão Geral

Enquanto o **Vanir** sabe "Quem" é o cliente, o **Mimir** sabe "Como" a transação deve ser processada tecnicamente.

### 1.1 Responsabilidades Principais

1. **Gestão de EMV Kernels:** Manutenção de AIDs, Tags, CAPKs e parâmetros de risco (TACs/Limits).
2. **Payment Schemes:** Base de dados de BINs (Bank Identification Numbers) e Bandeiras.
3. **Configuração de Terminais:** Fonte da verdade para carga de tabelas (Parameter Load) nos POS/TEF.

### 1.2 Fronteiras do Sistema

| Domínio     | Sistema   | Responsabilidade                      | Exemplo de Dado                                 |
| :---------- | :-------- | :------------------------------------ | :---------------------------------------------- |
| **Negócio** | **Vanir** | Contratos, Taxas, Endereços, Pessoas. | "Lojinha Ltda", "CNPJ 123", "Taxa 1.5%"         |
| **Técnico** | **Mimir** | Protocolos, Chaves, Regras de Chip.   | "AID A000000003", "CAPK Index 02", "BIN 411111" |

### 1.3 Interação com Terminais e Autorização

O Mimir serve como a fonte da verdade técnica para diferentes tipos de consumidores:

- **SmartPOS (Android):** Consomem a API (Protobuf) diretamente para baixar configurações granulares.
- **Legacy POS (C/C++):** Recebem configurações via **TMS** (Terminal Management System) legado, que atua como proxy do Mimir.
- **Huginn Authorizer:** Durante uma transação, o Huginn consulta o Mimir apenas se precisar validar regras de negócio atreladas a BINs (ex: "Bloquear BINs estrangeiros para este MCC"). Regras puramente de chip (criptografia, ARQC) são validadas pelo **Svalinn** (HSM) com chaves derivadas que o Mimir gerencia topologicamente.

---

## 2. Arquitetura de Contexto

```mermaid
C4Context
    title Diagrama de Contexto - Mimir Payment Config

    Person(payment_eng, "Payment Engineer", "Especialista em Bandeiras/EMV")

    System_Boundary(control_plane, "Bifrost Control Plane") {
        System(mimir, "Mimir", "Payment Protocol Center")
        System(svalinn, "Svalinn", "PKI & Crypto Service")
        System(vanir, "Vanir", "Master Data Hub")
    }

    System_Ext(schemes, "Card Schemes", "Visa/Mastercard Mandates")
    System_Ext(terminals, "POS/Terminals", "Dispositivos de Captura")

    Rel(payment_eng, mimir, "Gerencia Parâmetros", "Backoffice UI")
    Rel(schemes, mimir, "Publica Mandates/BINs", "Batch Files")

    Rel(mimir, svalinn, "Valida Assinaturas de CAPK", "gRPC")
    Rel(vanir, mimir, "Consulta MCCs/Bandeiras", "gRPC / FK")

    Rel(terminals, mimir, "Download de Tabelas (Param Load)", "Protobuf / JSON")
```

---

## 3. Componentes

O Mimir segue a arquitetura padrão do Bifrost:

| Componente     | Papel                                                                       | Detalhes                                                       |
| :------------- | :-------------------------------------------------------------------------- | :------------------------------------------------------------- |
| **Mimir API**  | **Gateway Híbrido** para gestão (Engenheiros) e consulta (Terminais).       | **👉 [mimir-api](./mimir-api.md)**                             |
| **Mimir Core** | **Motor de Processamento** para validação de regras de bandeira e ingestão. | **👉 [mimir-core](./mimir-core.md)**                           |
| **Storage**    | **Schema `mimir`** no Yggdrasil Global.                                     | **👉 [yggdrasil-store](../Yggdrasil/docs/yggdrasil-store.md)** |

---

## 4. Stack Tecnológico

- **Linguagem:** Go 1.22
- **Database:** YugabyteDB (via Yggdrasil Sidecar)
- **Messaging:** RabbitMQ (via Cortex Bus)
- **Protocolos:** gRPC (Interno), REST (Gestão), Protobuf over HTTP (Terminais)

---

## 5. Decisões Arquiteturais (ADRs)

- **Separação de Preocupações:** Mimir separado do Vanir para isolar a volatilidade técnica da volatilidade de negócio.
- **Global Deployment:** Dados de protocolo são globais (não existem "bandeiras regionais" na camada de abstração).
