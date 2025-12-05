# História de Usuário: Webhook de Injeção Automática

**ID:** US-YGG-09
**TYPE:** Feature
**Epic:** Operations & DevExp
**Componente:** `yggdrasil-injector`

---

## Descrição

Como **Desenvolvedor**,
Eu quero **que o sidecar seja injetado automaticamente nos meus Pods**,
Para que **eu não precise editar manualmente o YAML de Deployment**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Injeção por Anotação

**Dado** um Deployment com a anotação `sidecar.istio.io/inject: "true"` (ou similar `yggdrasil.io/inject`)
**Quando** aplico no cluster
**Então** o Mutating Webhook deve adicionar o container `yggdrasil-sidecar` e o `init-container` de rede

### Cenário 2: Ignorar Namespaces

**Dado** o namespace `kube-system`
**Quando** crio pods lá
**Então** o webhook deve ignorar, mesmo se anotado (Safety Rail)

### Cenário: Observabilidade

**Dado** que a injeção ocorre
**Então** logs do webhook devem registrar o pod e namespace
**E** métricas de "sidecars_injected" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Componente:** MutatingAdmissionWebhook.
2.  **Config:** ConfigMap com a spec do sidecar (imagem, resources).

---

## Dependências

- Cert-Manager para o Webhook.

## Referências

- [Yggdrasil.md] Seção 3 - Arquitetura
