---
id: huginn-controller
title: Huginn Controller (Settlement Worker)
type: Component-Architecture
version: 3.0.0
compatibility: ["huginn-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "JBeret (Batch)"]
domain: Transaction-Controller
owners: ["Bifrost Payment Team"]
status: Final
---

## 1. Visão Geral

**Huginn Controller** lida com o pós-processamento assíncrono técnico. Enquanto
a autorização deve ser rápida, a geração de arquivos de lote (CNAB/ISO) para
envio às adquirentes ocorre aqui.

> **Nota:** Este componente NÃO realiza a liquidação financeira (pagamento aos
> lojistas), que é responsabilidade do **Forseti**. Ele apenas fecha o lote
> técnico com a Adquirente.

## 1. Arquitetura Interna

Processamento em Batch (Lotes) ou Streaming contínuo.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Huginn_Worker ["Huginn Worker (Quarkus)"]
        BatchMgr[Batch Manager]
        FileGen[File Generator]

        DB[(Yggdrasil Stream)] -- "Tx Aprovada (Dia)" --> BatchMgr
        BatchMgr -- "Fecha Lote" --> FileGen
        FileGen -- "Upload" --> SFTP[Banco Domicílio / Adquirente]
    end
```

### 1.2 Regras de Liquidação

1. **Captura**: Transações "Pre-Auth" devem ser confirmadas no arquivo de
   remessa.
2. **Frotas**: Agrupamento técnico de transações por TID/EC.
3. **Protocolo**: Gera arquivos nos formatos CNAB 400, CNAB 240 ou ISO Batch,
   conforme exigido pela Adquirente.

---

## 2. Processos Críticos

### 2.1 Fechamento de Lote (Batch Close)

Diariamente às 23:59 UTC:

1. Seleciona todas transações `APPROVED` do dia.
2. Gera arquivo CNAB/ISO.
3. Envia para bandeiras/adquirentes.

---

## 3. Configuração

| Variável            | Tipo | Padrão  | Descrição            |
| :------------------ | :--- | :------ | :------------------- |
| `BATCH_CUTOFF_TIME` | Time | `23:59` | Hora de corte diário |
| `SFTP_TIMEOUT`      | Dur  | `30s`   | Timeout de upload    |

---

## 4. Observabilidade

| Nome da Métrica             | Tipo      | Descrição                     |
| :-------------------------- | :-------- | :---------------------------- |
| `huginn_settlement_volume`  | Counter   | Volume financeiro processado  |
| `huginn_batch_processing_s` | Histogram | Duração do fechamento de lote |
