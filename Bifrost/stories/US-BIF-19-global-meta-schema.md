# História de Usuário: Global Meta Schema Definition

**ID:** US-BIF-19
**TYPE:** Feature
**Epic:** Advanced Data & Security
**Componente:** `bifrost-global-meta`

---

## Descrição

Como **DBA**,
Eu quero **definir o schema do banco de dados global de metadados**,
Para que **eu possa armazenar informações críticas como Usuários, Tenants, Políticas e Topologia**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Tabelas Core

**Dado** que aplico o script DDL
**Então** as tabelas `tenants`, `users`, `roles`, `stamps`, `cells` devem ser criadas
**E** devem ter chaves primárias UUID e índices apropriados

### Cenário 2: Replicação Global

**Dado** que o banco é Global (YugabyteDB)
**Quando** defino o Tablespace
**Então** devo configurar `placement_policy` para replicar dados entre 3 regiões (ex: US, EU, BR) para alta disponibilidade

### Cenário: Observabilidade

**Dado** que ocorrem mudanças no schema
**Então** logs de migração devem ser persistidos
**E** métricas de tamanho das tabelas devem ser monitoradas pelo banco

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Engine:** YSQL (PostgreSQL compatible).
2.  **Migrations:** Ferramenta de migração (Flyway/Goose) integrada ao CI/CD.

---

## Dependências

- Cluster YugabyteDB Global (US-BIF-04).

## Referências

- [Bifrost_Service_Map.md] Seção 4 - Databases
