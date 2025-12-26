# História de Usuário: Templates de Stamp (T-Shirt Sizing)

**ID:** US-SIN-05
**TYPE:** Feature
**Epic:** Governance & Policies
**Componente:** `sindri-controller`

---

## Descrição

Como **FinOps**,
Eu quero **que os Stamps sigam tamanhos padronizados (S, M, L)**,
Para que **eu possa prever e controlar os custos de infraestrutura**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Uso de Template

**Dado** que a política da região define `stampTemplate: stamp-size-m`
**Quando** o Sindri cria um novo Stamp
**Então** ele deve provisionar exatamente 10 Workers `m5.2xlarge` e 5 Nós YB `i3.2xlarge` (conforme definição do tamanho M)

### Cenário 2: Mudança de Template

**Dado** que altero a política para `stamp-size-l`
**Quando** o próximo Stamp for criado (por escala ou rotação)
**Então** ele deve usar a nova configuração (50 Workers)

### Cenário: Observabilidade

**Dado** que um template é aplicado
**Então** logs devem registrar a configuração de recursos escolhida
**E** métricas de "stamp_size" devem ser expostas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **ConfigMap:** Armazenar as definições dos tamanhos (S, M, L) em um ConfigMap ou CRD `StampProfile`.
2.  **Imutabilidade:** Stamps existentes não mudam de tamanho. A mudança só se aplica a novos Stamps.

---

## Dependências

- Definição clara dos recursos de cada tamanho (CPU/RAM/Disk).

## Referências

- [ADR-SINDRI-07] Governança e Sizing
