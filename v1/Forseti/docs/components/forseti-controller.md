---
id: forseti-controller
title: Forseti Controller (Batch Scheduler)
type: Component-Architecture
version: 3.0.0
compatibility: ["forseti-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "Quartz", "JBeret (Batch)"]
domain: Finance-Controller
owners: ["Bifrost Finance Team"]
status: Final
---

## 1. Visão Geral

**Forseti Controller** gerencia Jobs agendados críticos para a operação
financeira, como geraão de arquivos de remessa bancária e conciliação.

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Forseti_Scheduler ["Forseti Scheduler"]
        Quartz[Quartz Trigger]
        JobLauncher[JBeret Batch Launcher]

        subgraph Jobs
            PayoutJob[Payout Job]
            ReconJob[Reconciliation Job]
        end

        Quartz -- "Cron: 04:00" --> JobLauncher
        JobLauncher --> PayoutJob

        PayoutJob -- "Select Due" --> DB[(YugabyteDB)]
        PayoutJob -- "Gen CNAB" --> BankSync
    end
```

### 1.2 Estratégia de Concorrência e Resiliência

- **Locking Distribuído**: Para evitar "Double Payment" em ambiente
  clusterizado, utilizamos tabelas de controle do JBeret (`JOB_INSTANCE`,
  `JOB_EXECUTION`) combinadas com Locking Otimista no Banco de Dados. Apenas uma
  instância do Scheduler consegue iniciar o Job do dia.
- **Checkpointing**: Jobs longos realizam _commit_ parcial a cada N chunks (ex:
  100 pagamentos). Em caso de crash, o Job reinicia do último checkpoint válido,
  sem reprocessar itens pagos.

```mermaid
sequenceDiagram
    participant Scheduler
    participant Job as JobInstance (Nodes)
    participant DB as YugabyteDB
    participant Ops as Operator

    Scheduler->>DB: TryCreateJobInstance(Date)

    alt Lock Acquired
        DB-->>Job: OK (Start Execution)
        Job->>Job: Process Chunk 1..N
        Job->>Job: Crash! 💥

        Note right of Ops: Alert: Job Failed
        Ops->>Scheduler: Trigger Restart (Resume)

        Scheduler->>DB: LoadLastCheckpoint()
        DB-->>Job: Resume from Chunk N+1
        Job->>Job: Complete Processing
    else Lock Failed
        DB-->>Scheduler: Already Running/Completed
    end
```

## 2. Jobs Críticos

### 2.1 Payout Job (Pagamento)

1. **Selection**: Busca todos `Prevision` com `Date <= Today` e `Status = OPEN`.
2. **Grouping**: Agrupa por conta bancária.
3. **File Gen**: Gera arquivo CNAB 240.
4. **Transfer**: Envia para SFTP do Banco (Itaú/Bradesco).
5. **Update**: Marca como `PROCESSING`.

### 2.2 Reconciliation Job (Retorno)

1. **Watch**: Monitora diretório SFTP por arquivos de retorno.
2. **Parse**: Lê CNAB de Retorno.
3. **Match**: Cruza com lançamentos `PROCESSING`.
4. **Finalize**: Marca como `PAID` ou `REJECTED` (gera estorno).

---

## 3. Configuração

| Variável         | Tipo | Padrão  | Descrição           |
| :--------------- | :--- | :------ | :------------------ |
| `BANK_SFTP_HOST` | Host | -       | Servidor do Banco   |
| `PAYOUT_CRON`    | Cron | `0 4 *` | Horário de execução |

---

## 4. Observabilidade

| Nome da Métrica        | Tipo    | Descrição               |
| :--------------------- | :------ | :---------------------- |
| `forseti_payout_total` | Gauge   | Valor total pago no dia |
| `forseti_job_failure`  | Counter | Falhas de Batch         |
