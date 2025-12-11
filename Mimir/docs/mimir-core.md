---
id: mimir-core
title: Mimir Core (Processor)
type: Component-Architecture
version: 1.0.0
owner: Bifrost Payments Team
status: Approved
---

**Tipo:** Componente (Async Worker)
**Responsabilidade:** Validar consistência de protocolos, processar arquivos de bandeira e propagar configurações.

---

## 1. Visão Geral

O **Mimir Core** garante que nenhuma configuração inválida entre no sistema. Uma configuração de pagamento errada pode causar milhares de declines (transações negadas) em segundos. Portanto, o rigor de validação é extremo.

### 1.1 Funcionalidades Chave

1.  **Validação TLV (Tag-Length-Value):** Verifica se os parâmetros EMV seguem a sintaxe ISO 7816.
2.  **Sanity Check de Risco:** Impede configurações perigosas (ex: `TAC_Online` zerado, permitindo aprovação offline irrestrita).
3.  **Processamento de Arquivos:** Parser de arquivos proprietários da Visa/Master para atualização de BINs.

---

## 2. Business Flows

### 2.1 Atualização de Perfil EMV

Garante que mudanças nos parâmetros do chip sejam seguras.

```mermaid
sequenceDiagram
    participant Eng as "Payment Engineer"
    participant API as "Mimir API"
    participant Bus as "RabbitMQ"
    participant Core as "Mimir Core"
    participant DB as "Yggdrasil (Mimir)"
    participant Event as "Events (System)"

    Eng->>API: POST /emv/aids (Visa Credit Update)
    API->>Bus: Publish(CmdUpdateAid)
    Bus->>Core: Consume()

    Note over Core: Validação Rigorosa
    Core->>Core: ValidateTLV(Format)
    Core->>Core: CheckRiskLimits(FloorLimit < MaxAllowed)

    alt Invalido
        Core-->>Eng: NotifyError(Webhook/Email)
    else Valido
        Core->>DB: Upsert(AID)
        Core->>Event: Publish(EmvProfileUpdated)
    end
```

### 2.2 Validação de chaves CAPK

Chaves públicas expiradas causam falha na validação offline.

1.  **Job Diário:** O Core varre a tabela `mimir.emv_capks`.
2.  **Alerta:** Se `expiry_date < (Hoje + 30 dias)`, emite alerta crítico para renovação.
3.  **Auto-Prune:** Remove chaves expiradas há mais de 7 dias para limpar payload dos terminais.

---

## 3. Command Specifications

O Mimir reage aos seguintes comandos na fila `mimir.input`:

| Comando                 | Payload              | Ação                                   |
| :---------------------- | :------------------- | :------------------------------------- |
| `cmd.emv.update_aid`    | JSON completo do AID | Valida e persiste.                     |
| `cmd.emv.upload_capk`   | Modulus + Exponent   | Verifica checksum e dupliciddade.      |
| `cmd.bins.ingest_batch` | URL S3 do arquivo    | Baixa, parseia e atualiza `card_bins`. |

---

## 4. Dependências

- **YugabyteDB:** Acesso via Sidecar para persistência.
- **Svalinn:** Para verificação criptográfica de integridade de chaves (se necessário).
