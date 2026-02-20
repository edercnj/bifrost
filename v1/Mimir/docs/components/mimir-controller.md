---
id: mimir-controller
title: Mimir Controller (Ingester)
type: Component-Architecture
version: 3.0.0
compatibility: ["mimir-v3.0"]
tech_stack: ["Python 3.12", "Pandas", "Airflow"]
domain: Config-Controller
owners: ["Bifrost Payments Team"]
status: Final
---

## Mimir Controller (Ingester)

> [!NOTE] > **Terminologia**: Algumas documentações referem-se a este componente
> como **Mimir Ingester (ETL)**. Ambos os nomes são válidos, denotando sua
> função de Pipeline de Engenharia de Dados.

**Mimir Controller** é responsável por ingerir e normalizar dados de
configuração externos (Bandeiras).

## 1. Arquitetura Interna

Pipeline ETL (Extract, Transform, Load).

### 1.1 Visão Modular

```mermaid
flowchart LR
    Source["External Source\n(Visa VGR / Mastercard)"]

    subgraph Mimir_ETL ["Mimir Ingester (Python/Airflow)"]
        Extract[("Extract (SFTP/API)")]
        Transform["Transform\n(Pandas/Normalization)"]
        Load[("Load (YugabyteDB)")]

        Secrets[("HashiCorp Vault")]

        Extract -.-> Secrets
    end

    Source --> Extract
    Extract --> Transform
    Transform --> Load

    Transform --> BadData["Dead Letter Queue\n(Validation Failed)"]
```

---

## 2. Processos de Ingestão

### 2.1 Atualização de Tabelas de Marca (Brand)

Bandeiras (Visa/Master) publicam CSVs/XMLs periodicamente com novas faixas de
BIN.

1. **Visa**: Baixa do Visa Global Registry (VGR).
2. **Mastercard**: Baixa do Mastercard Connect (MC).
3. **Elo**: Arquivo via SFTP.

### 2.3 Idempotência e Segurança

- **Idempotência de ETL**: O pipeline calcula o checksum (MD5) do arquivo de
  entrada antes do processamento. Arquivos já processados são ignorados para
  evitar duplicidade.
- **Gestão de Segredos**: Credenciais de acesso (SFTP User/Pass, Certificados de
  Cliente) são lidas exclusivamente do **HashiCorp Vault** em tempo de execução.
  Nenhuma credencial sensível é armazenada em variáveis de ambiente.

---

## 3. Configuração

| Variável          | Tipo | Padrão  | Descrição                   |
| :---------------- | :--- | :------ | :-------------------------- |
| `VAULT_ADDR`      | URL  | -       | Endpoint do Vault           |
| `INGEST_SCHEDULE` | Cron | `Daily` | Periodicidade (Airflow DAG) |

---

## 4. Observabilidade

| Nome da Métrica       | Tipo    | Descrição             |
| :-------------------- | :------ | :-------------------- |
| `mimir_ingested_rows` | Counter | Registros processados |
| `mimir_ingest_errors` | Counter | Falhas de parse       |
