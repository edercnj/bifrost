# História de Usuário: Telemetria Operacional (Prometheus Exporter)

**ID:** US-BRO-08
**TYPE:** Feature
**Epic:** Governance & Observability
**Componente:** `brokkr-metrics-server`

---

## Descrição

Como **Engenheiro de Observabilidade**,
Eu quero **que o Brokkr exponha métricas sobre seu próprio funcionamento**,
Para que **eu possa criar dashboards de saúde do autoscaling e alertar sobre falhas de provisionamento**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Exposição de Métricas

**Dado** que o Brokkr está rodando
**Quando** faço um GET em `/metrics`
**Então** devo receber métricas no formato Prometheus
**Incluindo** `brokkr_active_ubcs` e `brokkr_provisioning_errors_total`

### Cenário 2: Monitoramento de Erros

**Dado** que uma tentativa de criação falhou
**Quando** o erro ocorre
**Então** o contador `brokkr_provisioning_errors_total` deve ser incrementado com label `reason` apropriada

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando


---

## Requisitos Técnicos

1.  **Lib:** Prometheus Go Client.
2.  **Porta:** 8080 (padrão para métricas).
3.  **ADR Compliance:** Seguir `Brokkr.md` (Seção 7.1).

---

## Dependências

- ServiceMonitor configurado para scraping.

## Referências

- [Brokkr.md] Seção 7.1 - Métricas do Operador
