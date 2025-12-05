# História de Usuário: Admin Portal (Frontend)

**ID:** US-BIF-18
**TYPE:** Feature
**Epic:** Global Services & Backoffice
**Componente:** `bifrost-portal`

---

## Descrição

Como **Gerente de Operações**,
Eu quero **um portal web administrativo**,
Para que **eu possa visualizar a saúde da plataforma, gerenciar tenants e auditar ações**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Visualização de Topologia

**Dado** que acesso a página "Network Map"
**Quando** o mapa carrega
**Então** devo ver os Stamps distribuídos no mapa mundi com indicadores de cor (Verde/Amarelo/Vermelho) baseados em métricas

### Cenário 2: Gestão de Merchant

**Dado** que busco por um Merchant ID
**Quando** clico nos detalhes
**Então** devo ver em qual Célula ele está alocado e seu histórico de transações recentes

### Cenário: Observabilidade

**Dado** que o usuário navega no portal
**Então** erros de JavaScript devem ser capturados (Sentry/Log)
**E** métricas de performance (Core Web Vitals) devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Framework:** React / Next.js.
2.  **UI Lib:** Material UI ou Tailwind (se permitido).
3.  **Auth:** OIDC Client (Keycloak).

---

## Dependências

- Console BFF (US-BIF-17).

## Referências

- [Bifrost_Service_Map.md] Seção 2 - Serviços e Sidecars
