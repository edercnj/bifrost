---
id: mimir-controller
title: Mimir Controller (Ingester)
type: Component-Architecture
version: 3.0.0
compatibility: ["mimir-v3.0"]
tech_stack: ["Python 3.11", "Pandas", "Airflow"]
domain: Config-Controller
owners: ["Bifrost Mobile Team"]
status: Final
---

# Mimir Controller (Ingester)

**Mimir Controller** é responsável por ingerir e normalizar dados de configuração externos (Bandeiras).

## 1. Arquitetura Interna

Pipeline ETL (Extract, Transform, Load).

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Mimir_Ingester ["Mimir Ingester (Python)"]
        Fetcher[File Fetcher]
        Parser[Brand Parser]
        DiffEngine[Diff Engine]

        Fetcher -- "Download RAW" --> LocalFS
        LocalFS -- "Parse" --> Parser
        Parser -- "Normalize" --> DiffEngine

        DiffEngine -- "Update SQL" --> DB[(YugabyteDB)]
    end
```

---

## 2. Processos de Ingestão

### 2.1 Atualização de Tabelas de Marca (Brand)

Bandeiras (Visa/Master) publicam CSVs/XMLs periodicamente com novas faixas de BIN.

1.  **Visa**: Baixa do Visa Global Registry (VGR).
2.  **Mastercard**: Baixa do Mastercard Connect (MC).
3.  **Elo**: Arquivo via SFTP.

### 2.2 Validação de Regras

Antes de aplicar uma atualização de BIN:

- Checa sobreposição (BIN Collision).
- Checa formatação (ISO 7812).

---

## 3. Configuração

| Variável          | Tipo | Padrão  | Descrição       |
| :---------------- | :--- | :------ | :-------------- |
| `VISA_VGR_USER`   | Str  | -       | Credencial Visa |
| `INGEST_SCHEDULE` | Cron | `Daily` | Periodicidade   |

---

## 4. Observabilidade

| Nome da Métrica       | Tipo    | Descrição             |
| :-------------------- | :------ | :-------------------- |
| `mimir_ingested_rows` | Counter | Registros processados |
| `mimir_ingest_errors` | Counter | Falhas de parse       |
