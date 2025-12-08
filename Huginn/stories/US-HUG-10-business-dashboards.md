# História de Usuário: Dashboards de Negócio (Golden Signals)

**ID:** US-HUG-10
**TYPE:** Feature
**Epic:** Operations & Infrastructure
**Componente:** `huginn-core`

---

## Descrição

Como **Gerente de Produto**,
Eu quero **visualizar métricas de negócio em tempo real (Aprovação, Volume, Latência)**,
Para que **eu possa detectar anomalias que não são erros técnicos (ex: queda brusca de aprovação)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Taxa de Aprovação

**Dado** o fluxo de transações
**Quando** o Grafana consulta o Prometheus
**Então** devo ver um gráfico de `% Approval Rate` quebrado por Adquirente e Bandeira

### Cenário 2: Alerta de Negócio

**Dado** que a aprovação da Cielo cai de 80% para 20% em 5 minutos
**Quando** o Alertmanager detecta
**Então** deve disparar um P1 para o time de Operações

### Cenário: Observabilidade

**Dado** que o dashboard é acessado
**Então** logs de auditoria de acesso devem ser gerados
**E** métricas de performance das queries do Grafana devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Métricas:** `payment_authorized_total{status="approved|declined", acquirer="..."}`.
2.  **Ferramenta:** Grafana + Prometheus.

---

## Dependências

- Stack de Observabilidade (US-BIF-10).

## Referências

- [Huginn.md] Seção 7 - Observabilidade
