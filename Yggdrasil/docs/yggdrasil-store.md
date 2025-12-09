# Yggdrasil Store (Distributed Database)

**Nome Técnico:** `yggdrasil-store`
**Tipo:** Infrastructure (Stateful)
**Tech Stack:** YugabyteDB 2.20.x, YugabyteDB Operator, PostgreSQL Wire Protocol (YSQL)

## 1. Visão Geral

O **Yggdrasil Store** é a camada de persistência distribuída do Bifrost. Ele não é um serviço Go, mas sim a infraestrutura de banco de dados (YugabyteDB) que sustenta tanto a topologia global quanto os dados transacionais de cada Stamp.

Ele opera em um modelo **Híbrido Geo-Distribuído**:

1.  **Global Store (Meta):** Uma instância única no Stamp de Gestão para metadados.
2.  **Regional Store (Data):** Instâncias independentes em cada Stamp de Processamento para dados de negócio (Shard de Dados).

## 2. Responsabilidades

1.  **Durabilidade Extrema (RPO=0):** Garantir que nenhum dado confirmado seja perdido, usando replicação síncrona (RAFT) entre zonas de disponibilidade.
2.  **Geo-Partitioning:** Permitir que dados de merchants brasileiros fiquem no Brasil e europeus na Europa, conforme regras de compliance (GDPR/LGPD).
3.  **Horizontal Scalability:** Escalar linearmente adicionando novos nós (Tablets) sem downtime.

## 3. Arquitetura Interna

O Yggdrasil Store é um cluster YugabyteDB gerenciado via Kubernetes Operator.

### 3.1 Topologia de Deployment (Dual Role)

#### A. Global Store (Stamp-MGMT)

Responsável pela **Topologia**.

- **Escopo:** Global.
- **Replicação:** Multi-AZ (3 Zonas na mesma Região de Gestão).
- **Consistência:** Forte (Strong Consistency).
- **Conteúdo:** Catálogo de Stamps, Definição de Shards, Placement Rules.

#### B. Regional Store (Stamp-Process)

Responsável pelo **Negócio**.

- **Escopo:** Local (Stamp).
- **Replicação:** Multi-AZ (3 Zonas na Região do Stamp).
- **Consistência:** Forte para writes locais; Eventual para dados vindos do Global (xCluster).
- **Conteúdo:** Ledger, Autorizações, Dados Cadastrais de Merchants (Réplica).

### 3.2 Tunings Críticos (Configuração)

Parâmetros mandatórios para o Cluster YugabyteDB no Bifrost:

| Flag / Parâmetro                      | Valor             | Justificativa                                                   |
| :------------------------------------ | :---------------- | :-------------------------------------------------------------- |
| `--master_replication_factor`         | `3`               | Garante tolerância a falha de 1 AZ para o Master Leader.        |
| `--tserver_master_replication_factor` | `3`               | Garante tolerância a falha de 1 AZ para os dados (Tablets).     |
| `--default_transaction_isolation`     | `REPEATABLE READ` | Padrão PostgreSQL para consistência estrita.                    |
| `--ysql_enable_packed_row`            | `true`            | Otimiza storage para workloads de alta ingestão (Transacional). |
| `--yb_num_shards_per_tserver`         | `2` (auto)        | Evita over-sharding em clusters grandes.                        |

## 4. Fluxos e Processos

### 4.1 Fluxo de Replicação Mestra (Global -> Regional)

Dados cadastrais (ex: Merchant Config) nascem no Global e descem para os Regionais.

```mermaid
flowchart TD
    GlobalDB[(🌍 Global Store<br/>Master Data)]
    GlobalDB -->|xCluster Async| RegDB1[(🇧🇷 Regional Store<br/>Read Replica)]
    GlobalDB -->|xCluster Async| RegDB2[(🇪🇺 Regional Store<br/>Read Replica)]
```

Consumidores locais (Sidecar/Huginn) leem do Regional com latência local (< 2ms), mas a escrita de configuração é sempre no Global.

## 5. Especificação de Interfaces

O Yggdrasil Store expõe nativamente o protocolo **PostgreSQL (YSQL)** na porta `5433`.

- **Compatibilidade:** Suporta stored procedures, triggers, views e foreign keys padrão Postgres.
- **Drivers:** Qualquer driver JDBC/LibPQ compatível.
- **TLS:** Obrigatório. `sslmode=verify-full`.

## 6. Persistência e Modelo de Dados

O Schema é dividido logicamente entre o contexto Global e Regional.

### 6.1 Schema Global (Topologia)

_Local: Stamp-MGMT_

```sql
-- Onde vive o dado?
CREATE TABLE stamps (
    stamp_id VARCHAR(50) PRIMARY KEY,
    region VARCHAR(50),
    status VARCHAR(20)
);

-- Quem é o dono do dado?
CREATE TABLE tenants (
    tenant_id UUID PRIMARY KEY,
    home_stamp_id VARCHAR(50) REFERENCES stamps(stamp_id)
);
```

### 6.2 Schema Regional (Negócio)

_Local: Cada Stamp de Processamento_

```sql
-- Dados Cadastrais (Replicados do Global via xCluster/Vanir)
CREATE TABLE merchants (
    merchant_id UUID PRIMARY KEY,
    document_number VARCHAR(20),
    status VARCHAR(20)
);

CREATE TABLE terminals (
    terminal_id UUID PRIMARY KEY,
    merchant_id UUID REFERENCES merchants(merchant_id),
    model VARCHAR(50)
);

-- Dados Transacionais (Nascem e Morrem no Regional)
CREATE TABLE authorization_events (
    event_id UUID PRIMARY KEY,
    merchant_id UUID, -- Partition Key (Hash)
    terminal_id UUID,
    amount_cents BIGINT,
    created_at TIMESTAMPTZ,
    status VARCHAR(20)
) SPLIT INTO 24 TABLETS; -- Sharding manual se necessário

-- Agenda de Recebíveis (Payables - O que devemos ao Lojista)
CREATE TABLE settlement_entries (
    entry_id UUID PRIMARY KEY,
    transaction_id UUID REFERENCES authorization_events(event_id),
    merchant_id UUID,
    payable_date DATE,        -- Data prevista de liquidação (D+1, D+30)
    net_amount BIGINT,        -- Valor líquido a pagar (descontado MDR)
    status VARCHAR(20)        -- 'SCHEDULED', 'PAID', 'ON_HOLD'
);
```

## 7. Resiliência e Continuidade

- **Falha de Nó:** O cluster se cura automaticamente (Self-healing) em < 3 minutos.
- **Falha de AZ:** O cluster continua operando com 2 AZs (RPO=0, RTO < 3s para reeleição de RAFT).
- **Falha de Região:** Desastre Completo. Depende do Global xCluster Replication (RPO > 0).

## 8. Observabilidade

Exporta métricas via `/prometheus-metrics` na porta `7000`.

| Métrica                       | Descrição                 | Alerta                        |
| :---------------------------- | :------------------------ | :---------------------------- |
| `yb_tserver_heartbeat_lag_ms` | Latência entre nós.       | > 100ms                       |
| `rocksdb_number_db_seek`      | Seeks em disco.           | Spike repentino (Table Scan). |
| `transaction_conflicts`       | Concorrência de row-lock. | Taxa > 1%.                    |

## 9. Dependências Explícitas

- **Storage (Hardware):** Discos NVMe locais são mandatórios para performance de commit (WAL).
- **Network:** Rede interna de alta velocidade (10Gbps+) entre nós do cluster.

## 10. Governança e Operação

- **Updates:** Rolling Upgrade orchestrado pelo K8s Operator (um nó por vez).
- **Backup:** Snapshots distribuídos enviados para Object Storage (MinIO/S3).
- **Capacity Planning:** Adicionar nós quando CPU > 60% ou Disco > 50%.
