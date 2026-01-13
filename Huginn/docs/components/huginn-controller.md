---
id: huginn-controller
title: Huginn Controller (Settlement Worker)
type: Component-Architecture
version: 3.0.0
compatibility: ["huginn-v3.0"]
tech_stack: ["Java 21", "Spring Batch"]
domain: Transaction-Controller
owners: ["Bifrost Payment Team"]
status: Final
---

# Huginn Controller (Settlement Worker)

**Huginn Controller** lida com o pós-processamento assíncrono. Enquanto a autorização deve ser rápida, a liquidação, cálculo de taxas e reconciliação ocorrem aqui.

## 1. Arquitetura Interna

Processamento em Batch (Lotes) ou Streaming contínuo.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Huginn_Worker ["Huginn Worker"]
        FeeCalc[Fee Calculator]
        BatchMgr[Batch Manager]
        Reconciler[Reconciler]

        DB[(Yggdrasil Stream)] -- "Tx Aprovada" --> FeeCalc
        FeeCalc -- "Calcula MDR" --> DB

        BatchMgr -- "Fecha Lote" --> FileGen[File Generator]
        FileGen -- "Upload" --> SFTP[Banco Domicílio]
    end
```

### 1.2 Regras de Liquidação

1.  **Captura**: Transações "Pre-Auth" devem ser capturadas.
2.  **MDR (Merchant Discount Rate)**: Aplica tabela de taxas (ex: 2.39% Crédito).
3.  **Agenda**: Calcula data de pagamento (D+1, D+30) baseado no plano.

---

## 2. Processos Críticos

### 2.1 Fechamento de Lote (Batch Close)

Diariamente às 23:59 UTC:

1.  Seleciona todas transações `APPROVED` do dia.
2.  Gera arquivo CNAB/ISO.
3.  Envia para bandeiras/adquirentes.

---

## 3. Configuração

| Variável            | Tipo | Padrão  | Descrição            |
| :------------------ | :--- | :------ | :------------------- |
| `BATCH_CUTOFF_TIME` | Time | `23:59` | Hora de corte diário |
| `MDR_CACHE_TTL`     | Dur  | `1h`    | Cache de taxas       |

---

## 4. Observabilidade

| Nome da Métrica             | Tipo      | Descrição                     |
| :-------------------------- | :-------- | :---------------------------- |
| `huginn_settlement_volume`  | Counter   | Volume financeiro processado  |
| `huginn_batch_processing_s` | Histogram | Duração do fechamento de lote |
