# História de Usuário: Provisionamento de Infraestrutura (Namespace/DB)

**ID:** US-BRO-02
**TYPE:** Feature
**Epic:** Core Provisioning
**Componente:** `brokkr-operator`

---

## Descrição

Como **Brokkr Operator**,
Eu quero **criar todos os recursos necessários para uma Cell de forma atômica**,
Para que **a Cell nasça totalmente funcional e isolada**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Pipeline de Criação (brokkr-forge)

**Dado** que preciso criar a "cell-02"
**Quando** executo o pipeline de provisionamento
**Então** devo criar um Namespace dedicado `bifrost-cell-02`
**E** criar um usuário e schema no YugabyteDB (`cell_02_user`)
**E** deployar os workloads (Huginn, Sidecar, Services)

### Cenário 2: Falha e Rollback

**Dado** que a criação do banco de dados falhou
**Quando** detecto o erro
**Então** devo abortar o processo
**E** marcar o CRD com status `Failed` e motivo detalhado
**E** limpar quaisquer recursos parciais criados (Namespace)

### Cenário: Observabilidade

**Dado** que o provisionamento ocorre
**Então** o tempo total de criação dos recursos deve ser medido
**E** logs do Terraform/Crossplane devem ser capturados e correlacionados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Atomicidade:** Ou tudo é criado, ou nada é (evitar estado zumbi).
2.  **Database:** Uso de driver SQL ou Operator do Yugabyte para DDL.
3.  **ADR Compliance:** Seguir `ADR-BROKKR-05` (Provisionamento Atômico).

---

## Dependências

- YugabyteDB acessível.
- Permissões de ClusterAdmin para criar Namespaces.

## Referências

- [ADR-BROKKR-05] Provisionamento Atômico
