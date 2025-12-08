# História de Usuário: Console BFF

**ID:** US-BIF-17
**TYPE:** Feature
**Epic:** Global Services & Backoffice
**Componente:** `bifrost-console-bff`

---

## Descrição

Como **Desenvolvedor Frontend**,
Eu quero **um Backend-for-Frontend (BFF)**,
Para que **o Portal Web tenha uma API agregada e amigável (REST/GraphQL) em vez de chamar gRPCs complexos diretamente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Agregação de Dados

**Dado** que o usuário acessa o Dashboard
**Quando** o frontend chama `GET /dashboard/summary`
**Então** o BFF deve buscar dados no Heimdall (Topologia), Sindri (Infra) e Prometheus (Métricas)
**E** retornar um JSON consolidado

### Cenário 2: Tradução de Protocolo

**Dado** que o frontend envia JSON
**Quando** o BFF recebe o request
**Então** ele deve converter para Protobuf e chamar os serviços backend via gRPC

### Cenário: Observabilidade

**Dado** que o BFF processa requisições
**Então** spans de tracing devem conectar o frontend aos backends
**E** métricas de latência agregada devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Framework:** Go (Gin/Fiber) ou Node.js (NestJS).
2.  **API:** GraphQL (recomendado para flexibilidade) ou REST.
3.  **Auth:** Validação de JWT do Keycloak.

---

## Dependências

- Serviços Backend gRPC.

## Referências

- [Bifrost_Service_Map.md] Seção 2 - Serviços e Sidecars
