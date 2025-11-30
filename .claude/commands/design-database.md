# Design Database - Projetar Schema de Banco de Dados

Projete um schema de banco de dados otimizado para sua feature com foco em performance, escalabilidade e manutenibilidade.

## Objetivo

Criar um design de banco de dados profissional com schema, índices, migrations e estratégia de escalabilidade.

## Quando Usar

- Antes de implementar uma feature com dados complexos
- Quando designer novo modelo de dados
- Para revisar e otimizar schema existente
- Quando migrar entre tecnologias de DB
- Para feature com requisitos de performance

## Processo de Design

### Phase 1: Entendimento (Sequential)

- **Database Specialist**:
  - Entender padrões de acesso
  - Identificar entidades principais
  - Mapear relacionamentos
  - Avaliar volume de dados
  - Considerar growth

### Phase 2: Design (Sequential)

- **Database Specialist**:
  - Desenhar modelo conceitual
  - Criar tabelas/collections
  - Definir tipos de dados
  - Planejar relacionamentos
  - Considerar normalização

### Phase 3: Otimização (Sequential)

- **Database Specialist**:
  - Estratégia de índices
  - Particionamento se necessário
  - Denormalização estratégica
  - Cache layer design
  - Query optimization

### Phase 4: Operacional (Sequential)

- **Database Specialist**:
  - Planejar migrations
  - Versionamento de schema
  - Backup strategy
  - Disaster recovery
  - Documentação

## Entrada Esperada

### Opção 1: Simples
```bash
/design-database "User authentication with OAuth2"
```

### Opção 2: Com Feature ID
```bash
/design-database PROJ-123 "User authentication"
```

### Opção 3: Completa
```bash
/design-database
---
Feature: User Authentication
Data Models: User, OAuthToken, Session
Expected Volume: 1M users
Query Patterns: Login (frequent), Profile read (frequent), Token refresh (very frequent)
Technology: PostgreSQL with Redis cache
Performance Requirements: Login < 200ms
---
```

## Saída Esperada

### 1. Schema Design

```
Users Table:
- id: UUID PRIMARY KEY
- email: VARCHAR(255) UNIQUE NOT NULL
- password_hash: VARCHAR(255) NOT NULL
- oauth_provider: VARCHAR(50)
- oauth_id: VARCHAR(255)
- created_at: TIMESTAMP NOT NULL
- updated_at: TIMESTAMP NOT NULL

Indexes:
- UNIQUE INDEX on email
- INDEX on oauth_provider, oauth_id (composite)
```

### 2. Modeling Decisions

```
Normalization: 3NF
Rationale: Balance between performance and data integrity

Relationships:
- One User has many Sessions
- One User has many OAuthTokens
- One Session has one User
```

### 3. Performance Strategy

```
Hot Path: User login
- Index email for fast lookup
- Cache OAuth tokens in Redis
- Pre-warm frequently accessed user data

Cold Path: Analytics
- Separate analytics database
- Denormalized for faster queries
- Updated via ETL
```

### 4. Escalabilidade

```
Current Volume: 1M users
Projected (2 years): 10M users

Scaling Strategy:
- Horizontal: Partition by user_id hash
- Vertical: Upgrade to larger instance
- Read Replicas: For analytics queries
- Caching: Redis for hot data
```

### 5. Migrations

```
v1: Initial schema
- Create users table
- Create oauth_tokens table
- Create sessions table

v2: Optimizations
- Add composite indexes
- Add audit columns
```

## Boas Práticas

✅ **FAÇA:**
- Design para os padrões de acesso reais
- Indexe colunas usadas em WHERE e JOIN
- Use tipos de dados apropriados
- Normalizar até 3NF geralmente
- Planejar escalabilidade desde início
- Documentar decisões (ADRs)
- Considerar backup strategy

❌ **NÃO FAÇA:**
- Over-normalize (prejudica performance)
- Indexar tudo (custa storage e writes)
- Ignorar data volume
- Esquecer migration strategy
- Sem plano de backup
- Decisões sem considerar queries

## Quality Gates

```
✓ Schema segue padrões consistentes
✓ Tipos de dados apropriados
✓ Índices alinhados com queries
✓ Performance considerada
✓ Escalabilidade planejada
✓ Migrations documentadas
✓ Backup strategy definida
```

## Tecnologias Suportadas

### SQL Databases
- PostgreSQL
- MySQL
- SQL Server
- Oracle

### NoSQL Databases
- MongoDB
- CouchDB
- DynamoDB

### Search Engines
- Elasticsearch
- Solr

### Cache
- Redis
- Memcached

## Instruções para Subagentes

```
Use this subagent sequentially:
- `use subagent database-specialist for all phases`

The database specialist will:
1. Understand access patterns
2. Design optimal schema
3. Plan indexing strategy
4. Design scaling approach
5. Plan migrations
```

## Dicas

1. **Entenda queries**: Design schema baseado em queries reais
2. **Index strategy**: Indexe WHERE, JOIN, ORDER BY columns
3. **Types**: Use tipos apropriados (INT not STRING para números)
4. **Relationships**: Use foreign keys para integridade
5. **Scaling**: Pense em escalabilidade desde o início
6. **Monitoring**: Adicione slow query logs
7. **Testing**: Teste com dados realistas

## Integração com /implement-feature

Use `/design-database` em Phase 1 do `/implement-feature`:
- Antes de implementar código que usa dados
- Valida design com especialista
- Garante performance desde início
- Evita redesigns posteriores

## Exemplo Completo

### Input
```bash
/design-database PROJ-123 "User profile management"
```

### Output
```
## Database Design: User Profiles

### Entities
- User: id, email, name, created_at
- UserProfile: id, user_id, bio, avatar_url, updated_at
- UserPreferences: id, user_id, theme, language, updated_at

### Relationships
- One User has one UserProfile
- One User has one UserPreferences
- Use user_id as foreign key

### Indexes
- PRIMARY KEY on id
- UNIQUE on email (users)
- INDEX on user_id (foreign keys)

### Performance
- Query profile: SELECT * FROM user_profiles WHERE user_id = ?
- Response time target: < 50ms
- Cache in Redis for 1 hour

### Migrations
v1: Initial tables and indexes
v2: Add audit columns
```

---

Database Design Request:

$ARGUMENTS

(Forneça descrição clara da feature e requisitos de dados)
