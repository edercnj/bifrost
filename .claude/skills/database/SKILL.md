---
name: database
description: "PostgreSQL and Flyway database management guide for the authorizer-simulator. Covers migrations, schema design, Panache repositories, and backup strategies. Use for: 'create migration', 'database schema', 'flyway', 'persistence'."
allowed-tools: Bash, Read, Write
argument-hint: "[optional: migration name or action]"
context: fork
agent: general-purpose
---

# Database Management (PostgreSQL + Flyway)

## Descrição

Guia para trabalhar com PostgreSQL e Flyway no simulador de autorizador ISO 8583.

## Flyway Migrations

### Naming Convention

```
V{version}__{description}.sql
```

Exemplos:
- `V1__create_schema.sql`
- `V2__create_transaction_table.sql`
- `V3__create_merchant_terminal_tables.sql`
- `V4__create_iso_log_table.sql`
- `V5__add_reversal_status_column.sql`

### Localização

`src/main/resources/db/migration/`

### Template de Migration

```sql
-- V{N}__{description}.sql
-- Descrição: [o que esta migration faz]
-- Story: STORY-NNN

BEGIN;

CREATE TABLE IF NOT EXISTS simulator.table_name (
    id BIGSERIAL PRIMARY KEY,
    -- columns
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_table_column ON simulator.table_name (column);

COMMIT;
```

### Regras Importantes

- **NUNCA** alterar uma migration já aplicada em produção — criar nova migration
- **SEMPRE** usar transações explícitas (`BEGIN; ... COMMIT;`)
- **SEMPRE** usar `IF NOT EXISTS` para idempotência
- **SEMPRE** incluir `created_at` e `updated_at` em tabelas
- **SEMPRE** comentar qual story criou a migration

## Schema Esperado

### Schema Padrão

Todas as tabelas no schema `simulator`:

```sql
CREATE SCHEMA IF NOT EXISTS simulator;
```

### Tabelas Esperadas

#### transactions

```sql
CREATE TABLE simulator.transactions (
    id BIGSERIAL PRIMARY KEY,
    mti VARCHAR(4) NOT NULL,
    processing_code VARCHAR(6),
    amount BIGINT,                    -- em centavos
    stan VARCHAR(6) NOT NULL,
    local_date_time VARCHAR(12),
    pan_masked VARCHAR(19),           -- primeiros 6 + últimos 4
    response_code VARCHAR(2),
    authorization_code VARCHAR(6),
    rrn VARCHAR(12),
    merchant_id VARCHAR(15),
    terminal_id VARCHAR(8),
    mcc VARCHAR(4),
    account_type VARCHAR(2),
    original_mti VARCHAR(4),          -- para estornos
    original_stan VARCHAR(6),         -- para estornos
    status VARCHAR(20) NOT NULL DEFAULT 'PROCESSED',
    raw_request BYTEA,
    raw_response BYTEA,
    processing_time_ms INTEGER,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_transactions_stan ON simulator.transactions(stan);
CREATE INDEX idx_transactions_merchant_id ON simulator.transactions(merchant_id);
CREATE INDEX idx_transactions_terminal_id ON simulator.transactions(terminal_id);
CREATE INDEX idx_transactions_response_code ON simulator.transactions(response_code);
CREATE INDEX idx_transactions_status ON simulator.transactions(status);
CREATE INDEX idx_transactions_created_at ON simulator.transactions(created_at);
```

#### merchants

```sql
CREATE TABLE simulator.merchants (
    id BIGSERIAL PRIMARY KEY,
    mid VARCHAR(15) NOT NULL UNIQUE,
    name VARCHAR(100) NOT NULL,
    document VARCHAR(14) NOT NULL,    -- CNPJ ou CPF
    mcc VARCHAR(4) NOT NULL,
    timeout_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_merchants_mid ON simulator.merchants(mid);
CREATE INDEX idx_merchants_status ON simulator.merchants(status);
```

#### terminals

```sql
CREATE TABLE simulator.terminals (
    id BIGSERIAL PRIMARY KEY,
    tid VARCHAR(8) NOT NULL UNIQUE,
    merchant_id BIGINT NOT NULL REFERENCES simulator.merchants(id) ON DELETE CASCADE,
    model VARCHAR(50),
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_terminals_tid ON simulator.terminals(tid);
CREATE INDEX idx_terminals_merchant_id ON simulator.terminals(merchant_id);
CREATE INDEX idx_terminals_status ON simulator.terminals(status);
```

#### iso_logs

```sql
CREATE TABLE simulator.iso_logs (
    id BIGSERIAL PRIMARY KEY,
    direction VARCHAR(10) NOT NULL,   -- REQUEST, RESPONSE
    mti VARCHAR(4) NOT NULL,
    raw_hex TEXT NOT NULL,
    parsed_fields JSONB,
    source_ip VARCHAR(45),
    transaction_id BIGINT REFERENCES simulator.transactions(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_iso_logs_direction ON simulator.iso_logs(direction);
CREATE INDEX idx_iso_logs_mti ON simulator.iso_logs(mti);
CREATE INDEX idx_iso_logs_transaction_id ON simulator.iso_logs(transaction_id);
CREATE INDEX idx_iso_logs_created_at ON simulator.iso_logs(created_at);
```

## Panache Repository Pattern

### Exemplo: TransactionRepository

```java
package com.bifrost.simulator.adapter.outbound.persistence.repository;

import io.quarkus.hibernate.orm.panache.PanacheRepository;
import jakarta.enterprise.context.ApplicationScoped;
import com.bifrost.simulator.adapter.outbound.persistence.entity.TransactionEntity;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;

@ApplicationScoped
public class TransactionRepository implements PanacheRepository<TransactionEntity> {

    public Optional<TransactionEntity> findByStanAndDate(String stan, String dateTime) {
        return find("stan = ?1 and localDateTime = ?2", stan, dateTime)
                .firstResultOptional();
    }

    public List<TransactionEntity> findByMerchantId(String mid) {
        return find("merchantId", mid).list();
    }

    public long countByResponseCode(String rc) {
        return count("responseCode", rc);
    }

    public List<TransactionEntity> findByStatus(String status) {
        return find("status", status).list();
    }

    public void deleteOlderThan(OffsetDateTime cutoff) {
        delete("createdAt < ?1", cutoff);
    }
}
```

### Operações Comuns

```java
// Create
transactionRepository.persist(entity);

// Read
Optional<TransactionEntity> entity = transactionRepository.findByIdOptional(id);

// Update
entity.setStatus("REVERSED");
transactionRepository.update(entity);

// Delete
transactionRepository.deleteById(id);

// Query
List<TransactionEntity> entities = transactionRepository.find("merchantId = ?1", mid).list();

// Count
long count = transactionRepository.count("responseCode = ?1", "00");

// Pagination
List<TransactionEntity> page = transactionRepository.find("status", "PROCESSED")
    .page(0, 10)
    .list();

// Sorting
List<TransactionEntity> sorted = transactionRepository.find("status", "PROCESSED")
    .sort("createdAt", Sort.Direction.Descending)
    .list();
```

## JPA Entity Pattern

### Exemplo: TransactionEntity

```java
package com.bifrost.simulator.adapter.outbound.persistence.entity;

import io.quarkus.hibernate.orm.panache.PanacheEntity;
import jakarta.persistence.*;
import java.time.OffsetDateTime;

@Entity
@Table(name = "transactions", schema = "simulator")
public class TransactionEntity extends PanacheEntity {

    @Column(name = "mti", nullable = false, length = 4)
    public String mti;

    @Column(name = "processing_code", length = 6)
    public String processingCode;

    @Column(name = "amount")
    public Long amount;  // em centavos

    @Column(name = "stan", nullable = false, length = 6)
    public String stan;

    @Column(name = "local_date_time", length = 12)
    public String localDateTime;

    @Column(name = "pan_masked", length = 19)
    public String panMasked;

    @Column(name = "response_code", length = 2)
    public String responseCode;

    @Column(name = "authorization_code", length = 6)
    public String authorizationCode;

    @Column(name = "rrn", length = 12)
    public String rrn;

    @Column(name = "merchant_id", length = 15)
    public String merchantId;

    @Column(name = "terminal_id", length = 8)
    public String terminalId;

    @Column(name = "mcc", length = 4)
    public String mcc;

    @Column(name = "status", nullable = false, length = 20)
    public String status = "PROCESSED";

    @Column(name = "raw_request")
    public byte[] rawRequest;

    @Column(name = "raw_response")
    public byte[] rawResponse;

    @Column(name = "processing_time_ms")
    public Integer processingTimeMs;

    @Column(name = "created_at", nullable = false, updatable = false)
    public OffsetDateTime createdAt;

    @Column(name = "updated_at", nullable = false)
    public OffsetDateTime updatedAt;

    @PrePersist
    void prePersist() {
        createdAt = OffsetDateTime.now();
        updatedAt = OffsetDateTime.now();
    }

    @PreUpdate
    void preUpdate() {
        updatedAt = OffsetDateTime.now();
    }
}
```

## Connection Pool

Configurado em `application.properties`:

```properties
quarkus.datasource.jdbc.min-size=5
quarkus.datasource.jdbc.max-size=20
quarkus.datasource.jdbc.acquisition-timeout=5S
```

### Explicação

- **min-size:** Mantém 5 conexões abertas sempre (warm)
- **max-size:** Máximo de 20 conexões simultâneas
- **acquisition-timeout:** Aguarda 5 segundos por uma conexão disponível

## Backup Strategy

### Backup Manual

```bash
# Full backup
pg_dump -h localhost -U simulator -d simulator > backup-$(date +%Y%m%d-%H%M%S).sql

# Restore
psql -h localhost -U simulator -d simulator < backup-20260216-143000.sql
```

### Backup em Produção (K8S)

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: postgres-backup
spec:
  schedule: "0 2 * * *"  # 2 AM diariamente
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: backup
            image: postgres:16
            command:
            - /bin/bash
            - -c
            - |
              pg_dump -h postgresql -U simulator simulator | gzip > /backups/backup-$(date +%Y%m%d-%H%M%S).sql.gz
              find /backups -name "backup-*.sql.gz" -mtime +7 -delete
            volumeMounts:
            - name: backup-storage
              mountPath: /backups
          volumes:
          - name: backup-storage
            persistentVolumeClaim:
              claimName: backup-pvc
          restartPolicy: OnFailure
```

## Troubleshooting

### Flyway Migration Falha

```bash
# Ver histórico de migrations
psql -h localhost -U simulator -d simulator -c "SELECT * FROM flyway_schema_history ORDER BY success, installed_rank DESC;"

# Reparar (apenas dev/test)
mvn flyway:repair

# Limpar e recriar (apenas dev/test, PERIGOSO!)
mvn flyway:clean
mvn flyway:migrate
```

### Índices Ineficientes

```bash
# Analisar índices não usados
psql -h localhost -U simulator -d simulator -c "
SELECT schemaname, tablename, indexname
FROM pg_indexes
WHERE schemaname = 'simulator'
ORDER BY tablename, indexname;
"

# Ver table bloat
psql -h localhost -U simulator -d simulator -c "
SELECT schemaname, tablename,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS size
FROM pg_tables
WHERE schemaname = 'simulator'
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;
"
```

### Deadlocks

Configurar timeout de transação:

```properties
quarkus.hibernate-orm.jdbc.statement-timeout=30
```

### Conexão Recusada

```bash
# Verificar se PostgreSQL está rodando
docker ps | grep postgres

# Se não, iniciar
docker run --name postgres -e POSTGRES_PASSWORD=simulator -e POSTGRES_DB=simulator -p 5432:5432 postgres:16
```
