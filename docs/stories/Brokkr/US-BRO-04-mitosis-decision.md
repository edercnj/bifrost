# História de Usuário: Ingestão de Métricas e Decisão de Mitose

**ID:** US-BRO-04
**TYPE:** Feature
**Epic:** Intelligent Auto-Scaling
**Componente:** `brokkr-operator`

---

## Descrição

Como **Brokkr Operator**,
Eu quero **monitorar a carga das células existentes (TPS, CPU)**,
Para que **eu possa decidir quando criar novas células (Mitose) antes da saturação**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Detecção de Saturação

**Dado** que a política define threshold de 300 TPS
**Quando** consulto o Prometheus e vejo que a "ubc-01" está com 350 TPS
**Então** devo disparar o gatilho de Mitose para criar a "ubc-02"

### Cenário 2: Carga Normal

**Dado** que a carga está em 150 TPS
**Quando** avalio as métricas
**Então** não devo tomar nenhuma ação de escala

### Cenário: Observabilidade

**Dado** que a decisão de escala é avaliada
**Então** logs devem registrar os valores de métrica que motivaram a decisão
**E** métricas de "decisões de mitose" devem ser expostas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Fonte:** Prometheus Query API (PromQL).
2.  **Frequência:** Loop de avaliação a cada 15-30 segundos.
3.  **ADR Compliance:** Seguir `ADR-BROKKR-04` (Estratégia Baseada em Métricas).

---

## Dependências

- Prometheus Server com métricas das UBCs.

## Referências

- [ADR-BROKKR-04] Estratégia Baseada em Métricas
