# História de Usuário: Loop de Controle de Capacidade

**ID:** US-SIN-01
**TYPE:** Feature
**Epic:** Core Orchestration & Provisioning
**Componente:** `sindri-controller`

---

## Descrição

Como **SRE**,
Eu quero **que o Sindri monitore continuamente a capacidade regional**,
Para que **ele possa detectar quando precisamos de novos Stamps antes que a região sature**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Detecção de Saturação

**Dado** que a região "BR-South" tem capacidade total de 100 Cells
**E** o uso atual é de 85 Cells (85%)
**E** o `scaleUpThreshold` está configurado em 80%
**Quando** o loop de controle roda
**Então** o Sindri deve disparar o pipeline de criação de um novo Stamp

### Cenário 2: Capacidade Saudável

**Dado** que o uso atual é de 50%
**Quando** o loop de controle roda
**Então** nenhuma ação de provisionamento deve ser tomada

### Cenário: Observabilidade

**Dado** que o loop de controle roda
**Então** métricas de decisão (Scale Up/Down/NoOp) devem ser emitidas
**E** logs devem registrar os valores de capacidade analisados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Fonte de Dados:** Consultar métricas agregadas no Thanos (`sum(brokkr_capacity_usage)`).
2.  **Frequência:** O loop deve rodar a cada 1 minuto.
3.  **Histerese:** Implementar mecanismo para evitar flapping (criar/destruir em loop).

---

## Dependências

- Thanos Global configurado e recebendo métricas dos Brokkrs.

## Referências

- [ADR-SINDRI-04] Auto-Scaling Global
