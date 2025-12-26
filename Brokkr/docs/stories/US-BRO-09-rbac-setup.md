# História de Usuário: Configuração de RBAC (ClusterRole)

**ID:** US-BRO-09
**TYPE:** Feature
**Epic:** Advanced Reliability & Integration
**Componente:** `brokkr-operator`

---

## Descrição

Como **Engenheiro de Segurança**,
Eu quero **definir as permissões exatas que o Brokkr precisa para operar**,
Para que **eu possa aplicar o princípio do menor privilégio, mesmo sendo um operador de infraestrutura**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Permissões de Escrita

**Dado** que o Brokkr precisa criar Namespaces e Deployments
**Quando** aplico o `ClusterRole`
**Então** ele deve ter verbos `create`, `update`, `delete` para `apps/v1` e `core/v1`
**Mas** NÃO deve ter acesso a `secrets` de outros namespaces não gerenciados por ele (ex: `kube-system`)

### Cenário 2: Service Account Binding

**Dado** o Pod do Brokkr
**Quando** ele tenta listar Nodes (para afinidade)
**Então** a API do K8s deve permitir a operação baseada no `ClusterRoleBinding`

### Cenário: Observabilidade

**Dado** que o operador acessa a API do K8s
**Então** audit logs do Kubernetes devem registrar as ações do ServiceAccount
**E** erros de permissão (403) devem ser monitorados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Recursos:** `ClusterRole`, `ClusterRoleBinding`, `ServiceAccount`.
2.  **Escopo:** Cluster-wide (pois cria Namespaces).

---

## Dependências

- Nenhuma.

## Referências

- [Brokkr.md] Seção 6.1 - Permissões (RBAC)
