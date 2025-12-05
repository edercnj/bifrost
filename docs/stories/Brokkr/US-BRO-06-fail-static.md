# História de Usuário: Modo Fail-Static (Resiliência)

**ID:** US-BRO-06
**TYPE:** Feature
**Epic:** Intelligent Auto-Scaling
**Componente:** `brokkr-operator`

---

## Descrição

Como **Brokkr Operator**,
Eu quero **congelar minhas ações de escala se eu perder acesso às métricas**,
Para que **eu não tome decisões destrutivas baseadas em dados vazios**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Perda de Visibilidade

**Dado** que o Prometheus está fora do ar (Timeout/5xx)
**Quando** tento consultar a carga atual
**Então** devo entrar em modo "Fail-Static"
**E** logar erro "Metrics Server Unreachable"

### Cenário 2: Comportamento no Fail-Static

**Dado** que estou em modo Fail-Static
**Quando** executo o loop de decisão
**Então** devo manter o número atual de células inalterado (não criar, não destruir)

### Cenário: Observabilidade

**Dado** que o modo Fail-Static é ativado
**Então** o status do operador deve refletir "Degraded"
**E** métricas de "fail_static_events" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Tratamento de Erro:** Diferenciar "Zero Carga" de "Erro de Consulta".
2.  **Alerta:** Disparar evento Kubernetes de Warning.
3.  **ADR Compliance:** Seguir `ADR-BROKKR-10` (Fail-Static).

---

## Dependências

- Nenhuma.

## Referências

- [ADR-BROKKR-10] Estratégia Fail-Static
