# História de Usuário: Keycloak IdP

**ID:** US-BIF-09
**TYPE:** Feature
**Epic:** Security & Identity
**Componente:** `Infrastructure (Helm/Operator)`

---

## Descrição

Como **Administrador**,
Eu quero **um provedor de identidade (IdP) centralizado**,
Para que **eu possa gerenciar usuários, roles e autenticação OIDC para o portal e CLI**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Login OIDC

**Dado** que acesso o `bifrost-portal`
**Quando** clico em Login
**Então** devo ser redirecionado para o Keycloak
**E** após autenticar, receber um JWT válido com minhas roles

### Cenário 2: Persistência

**Dado** que o Keycloak reinicia
**Quando** volta
**Então** os usuários e realms criados devem persistir (banco de dados externo Postgres ou Yugabyte)

### Cenário: Observabilidade

**Dado** que o Keycloak está autenticando usuários
**Então** métricas de login (sucesso/falha) devem ser contabilizadas
**E** eventos de segurança (Login Error, Brute Force) devem gerar logs estruturados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Database:** Conectar ao YugabyteDB ou Postgres dedicado.
2.  **Realm:** Configuração inicial do Realm `bifrost`.
3.  **HA:** Mínimo 2 réplicas.

---

## Dependências

- Banco de dados (YugabyteDB ou Postgres).

## Referências

- [Bifrost.md] Seção 6.1 - Matriz de Autenticação
