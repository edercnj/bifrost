# Regra 16 — Design de Banco de Dados

## Princípios
- **PostgreSQL 16+** como único banco de dados
- **Flyway** para migrações versionadas
- **Panache Repository Pattern** para acesso a dados
- **Schema separado:** todas tabelas no schema `simulator`

## Naming Conventions
| Elemento | Convenção | Exemplo |
|----------|-----------|---------|
| Tabela | snake_case, plural | `transactions`, `merchants` |
| Coluna | snake_case | `response_code`, `created_at` |
| Índice | `idx_{tabela}_{colunas}` | `idx_transactions_stan_date` |
| Constraint UNIQUE | `uq_{tabela}_{coluna}` | `uq_merchants_mid` |
| Foreign Key | `fk_{tabela}_{ref}` | `fk_terminals_merchant_id` |
| Check | `ck_{tabela}_{regra}` | `ck_transactions_amount_positive` |
| Sequência | `{tabela}_id_seq` | `transactions_id_seq` (auto com BIGSERIAL) |

## Tipos de Dados Padrão
| Dado | Tipo PostgreSQL | Justificativa |
|------|----------------|---------------|
| ID | `BIGSERIAL PRIMARY KEY` | Auto-incremento 64-bit |
| Valores monetários | `BIGINT` (centavos) | Evita problemas de ponto flutuante |
| Timestamps | `TIMESTAMP WITH TIME ZONE` | Sempre com timezone |
| PAN mascarado | `VARCHAR(19)` | Primeiros 6 + últimos 4 + asteriscos |
| MTI | `VARCHAR(4)` | Suporta 1987/1993 (4 dígitos) e 2021 (3 dígitos) |
| Response Code | `VARCHAR(2)` | Padrão ISO 8583 |
| STAN | `VARCHAR(6)` | Systems Trace Audit Number |
| Status/Enums | `VARCHAR(20)` | Legível, extensível |
| Dados brutos ISO | `BYTEA` | Mensagem ISO completa |
| Campos parseados | `JSONB` | Flexível para diferentes versões ISO |
| Documentos (CNPJ) | `VARCHAR(14)` | Sem formatação |
| Flags booleanas | `BOOLEAN NOT NULL DEFAULT FALSE` | Explícito |

## Colunas Obrigatórias em TODAS as Tabelas
```sql
id BIGSERIAL PRIMARY KEY,
-- ... colunas específicas ...
created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
```

## Regras de Índices
1. **SEMPRE** criar índice para colunas usadas em WHERE, JOIN, ORDER BY
2. **Índices compostos:** ordem importa — coluna mais seletiva primeiro
3. **Índices parciais** quando query filtra por status: `WHERE status = 'ACTIVE'`
4. **NUNCA** indexar colunas com baixa cardinalidade sozinhas (ex: boolean)
5. Validar com `EXPLAIN ANALYZE` em queries críticas

### Índices Obrigatórios
```sql
-- Transactions: lookup por STAN + data (reversal matching)
CREATE INDEX idx_transactions_stan_date ON simulator.transactions (stan, local_date_time, terminal_id);

-- Transactions: filtro por merchant
CREATE INDEX idx_transactions_merchant ON simulator.transactions (merchant_id, created_at DESC);

-- Transactions: filtro por response code (dashboard)
CREATE INDEX idx_transactions_rc ON simulator.transactions (response_code, created_at DESC);

-- Merchants: busca por MID (único)
CREATE UNIQUE INDEX uq_merchants_mid ON simulator.merchants (mid);

-- Terminals: busca por TID (único)
CREATE UNIQUE INDEX uq_terminals_tid ON simulator.terminals (tid);
```

## Flyway Migrations

### Regras
- Naming: `V{N}__{description}.sql` (dois underscores)
- Sempre dentro de `BEGIN; ... COMMIT;`
- Usar `IF NOT EXISTS` para idempotência
- NUNCA alterar migration já aplicada em produção
- Uma migration por mudança lógica
- Comentário no topo: Story, autor, descrição

### Template
```sql
-- V{N}__{description}.sql
-- Story: STORY-NNN
-- Descrição: [o que esta migration faz]

BEGIN;

CREATE TABLE IF NOT EXISTS simulator.table_name (
    id BIGSERIAL PRIMARY KEY,
    -- columns
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_table_column
    ON simulator.table_name (column);

COMMIT;
```

## Segurança de Dados
- PAN: armazenar APENAS mascarado (123456****1234)
- PIN Block: NUNCA persistir
- CVV/CVC: NUNCA persistir
- Track Data: NUNCA persistir
- Raw ISO message: armazenar em BYTEA (para debug/auditoria)
- Credenciais de banco: Kubernetes Secrets, NUNCA em código

## Anti-Padrões
- ❌ `FLOAT` ou `DECIMAL` para valores monetários → usar `BIGINT` (centavos)
- ❌ `TEXT` sem limite para campos conhecidos → usar `VARCHAR(N)`
- ❌ Chaves primárias compostas → usar BIGSERIAL + UNIQUE constraint
- ❌ Cascading deletes em produção → usar soft delete (status = 'DELETED')
- ❌ Queries com `SELECT *` → listar colunas explicitamente
- ❌ Armazenar PAN completo → SEMPRE mascarar antes de persistir
