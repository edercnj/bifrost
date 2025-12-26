# História de Usuário: Rotação Blue/Green

**ID:** US-SIN-06
**TYPE:** Feature
**Epic:** Lifecycle & Resilience
**Componente:** `sindri-controller`

---

## Descrição

Como **SRE**,
Eu quero **atualizar a versão do Kubernetes dos Stamps sem downtime**,
Para que **eu possa manter a infraestrutura segura e suportada**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Início da Rotação

**Dado** que tenho um Stamp V1 ativo
**Quando** inicio a rotação para V2
**Então** o Sindri deve criar um novo Stamp V2 completo (Green)
**E** aguardar ele ficar `Ready` antes de mexer no V1

### Cenário 2: Switchover

**Dado** que o Stamp V2 está pronto
**Quando** o Sindri comanda a troca
**Então** o tráfego deve ser redirecionado gradualmente para o V2 (via DNS ou GSLB)
**E** o V1 deve entrar em modo de Drenagem (US-SIN-08)

### Cenário: Observabilidade

**Dado** que a rotação ocorre
**Então** métricas de progresso da rotação (Blue/Green) devem ser visíveis
**E** logs devem registrar cada etapa do switchover

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Estratégia:** Blue/Green Deployment aplicado a Clusters inteiros.
2.  **Coordenação:** O Sindri deve orquestrar os passos: Provision -> Bootstrap -> Switch -> Drain -> Destroy.
3.  **ADR Compliance:** Seguir `ADR-SINDRI-06` (Stamp Rotation).

---

## Dependências

- Capacidade de criar múltiplos Stamps simultâneos (Quota de Cloud).

## Referências

- [ADR-SINDRI-06] Stamp Rotation
