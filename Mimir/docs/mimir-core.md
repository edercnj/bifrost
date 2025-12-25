---
id: mimir-core
title: Mimir Core (Protocol Engine)
type: Component-Architecture
version: 1.1.0
owner: Bifrost Payments Team
status: Approved
---

**Tipo:** Componente (Async Worker)
**Responsabilidade:** Motor de validação de protocolos, gestão de risco técnico e ingestão de tabelas externas. Garante que nenhuma configuração inválida chegue aos terminais.

---

## 1. Visão Geral

O **Mimir Core** é o guardião da integridade técnica. Ele processa comandos de mudança de forma assíncrona, aplicando regras de negócio complexas que seriam inviáveis no tempo de resposta da API.

> **Filosofia:** "Zero Trust Validation."
> O Core assume que todo input (seja da API ou de Arquivos) é potencialmente perigoso e deve ser sanitizado antes da persistência.

### 1.1 Responsabilidades

1. **Validação Profunda:**

   - Verifica integridade criptográfica de CAPKs.
   - Valida consistência lógica entre limites (Floor Limit vs CVM Limit).

2. **Ingestão em Lote (Batch/ETL):**

   - Processamento de arquivos gigantes de BINs (Visa/Master).
   - Conversão de formatos proprietários para modelo canônico.

3. **Gerenciamento de Ciclo de Vida:**
   - Controle de versões de configuração (Draft -> Staged -> Live).
   - Rollback automático em caso de detecção de anomalias.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Mimir Core (Async Worker)

    ContainerQueue(msg_bus, "Command Bus", "RabbitMQ", "mimir.cmd.*")
    ContainerQueue(event_bus, "Event Bus", "RabbitMQ", "mimir.events.*")

    Container_Boundary(core_layer, "Mimir Core Worker") {
        Container(cmd_consumer, "Command Consumer", "Go", "Processa intenções")
        Container(validator, "Protocol Validator", "Go Logic", "Regras EMV/Contactless")
        Container(parser, "File Parser", "Stream Processor", "Parse de CSV/XML de Bandeiras")
        Container(repo, "Repository", "GORM/SQL", "Abstração de Dados")
    }

    System_Ext(s3, "AWS S3", "Bucket de Arquivos (BINs)")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Persistência Global")

    Rel(msg_bus, cmd_consumer, "Consume", "AMQP")

    Rel(cmd_consumer, s3, "Download", "HTTPS")
    Rel(cmd_consumer, parser, "Stream", "IO Pipe")
    Rel(cmd_consumer, validator, "Validate", "Struct")

    Rel(repo, sidecar, "Upsert (ACID)", "gRPC")
    Rel(cmd_consumer, event_bus, "Publish Changed", "AMQP")
```

---

## 3. Business Logic & Consumers

O Core reage a mensagens na fila `mimir.cmd.*`.

### 3.1 Update EMV Profile

Processa atualizações de AIDs.

- **Fila:** `mimir.cmd.emv.update`
- **Validações:**
  - `TAC_Online` != `TAC_Default` (Regra de segurança básica).
  - `Version` deve ser incremental para forçar atualização nos terminais.
- **Efeito Colateral:** Gera novo `VersionToken` global para o perfil.

### 3.2 Ingestão de BINs (Pipeline)

Processo de ingestão massiva e assíncrona.

```mermaid
sequenceDiagram
    participant Ext as "External/Job"
    participant S3 as "AWS S3"
    participant Bus as "RabbitMQ"
    participant Core as "Mimir Core"
    participant Parser as "File Parser"
    participant DB as "YugabyteDB"

    Ext->>S3: Upload (VISA_FULL_GLOBAL.csv)
    Ext->>Bus: Publish(CmdIngestBatch, S3_Key)
    Bus->>Core: Consume()
    Core->>S3: GetObject()

    loop Stream Processing
        Core-->>Parser: ParseChunk()
        Parser-->>Core: []BinRecord
        Core->>Core: ValidateFormat()
        Core->>DB: BulkInsert(BatchSize=1000)
    end

    Core->>Bus: Publish(EventBinsUpdated)
```

---

## 4. Ciclo de Vida da Configuração

Estados garantem segurança operacional.

| Estado       | Descrição                                      | Transição Permitida |
| :----------- | :--------------------------------------------- | :------------------ |
| **DRAFT**    | Edição em andamento. Invisível para terminais. | -> STAGED           |
| **STAGED**   | Aprovado/Assinado. Pronto para deploy.         | -> LIVE, -> DRAFT   |
| **LIVE**     | Ativo em produção. Servido via Device API.     | -> ARCHIVED         |
| **ARCHIVED** | Histórico imutável.                            | (Terminal state)    |

> [!IMPORTANT] > **Rollback:** O sistema mantém sempre o ponteiro para o último `LIVE` conhecido. Em caso de emergência, o comando `rollback` apenas reverte esse ponteiro, instantaneamente revertendo a visão de todos os terminais.

---

## 5. Integração com Dados

### Persistência Exclusiva

O Mimir Core é o **único componente com permissão de escrita** nas tabelas críticas de protocolo (`emv_aids`, `card_bins`).

- **Isolamento:** Garante consistência ACID.
- **Auditoria:** Toda escrita é decorrente de um Comando rastreável.

---

## 6. Observabilidade

| Métrica                   | Descrição                             | Alerta (Threshold)       |
| :------------------------ | :------------------------------------ | :----------------------- |
| `processing_lag_ms`       | Tempo entre publicação e consumo.     | > 1000ms                 |
| `validation_failure_rate` | % de comandos rejeitados por regra.   | > 5% (Erro no upstream?) |
| `batch_ingest_duration`   | Tempo de ingestão de arquivo de BINs. | > 10min                  |
