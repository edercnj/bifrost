# História de Usuário: Teleport Bastion Access

**ID:** US-BIF-12
**TYPE:** Feature
**Epic:** Advanced Data & Security
**Componente:** `Infrastructure (Helm)`

---

## Descrição

Como **Security Officer**,
Eu quero **um gateway de acesso seguro (Teleport)**,
Para que **engenheiros possam acessar servidores e clusters K8s sem chaves SSH permanentes**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Acesso SSH Auditado

**Dado** que preciso acessar um Node do cluster
**Quando** faço login via `tsh login` e acesso o servidor
**Então** minha sessão deve ser gravada (audit log)
**E** meu acesso deve expirar automaticamente após 1 hora

### Cenário 2: Acesso Kubernetes

**Dado** que preciso rodar `kubectl`
**Quando** me autentico no Teleport
**Então** ele deve gerar um `kubeconfig` temporário com minhas permissões RBAC mapeadas

### Cenário: Observabilidade

**Dado** que o Teleport está gerenciando sessões
**Então** audit logs de todas as sessões SSH/K8s devem ser persistidos
**E** métricas de conexões ativas devem ser visíveis

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Componentes:** Teleport Proxy, Auth Server.
2.  **Auth:** Integração com Keycloak (OIDC) ou GitHub.
3.  **Storage:** Object Storage (MinIO) (Session Recordings) e YugabyteDB (Audit Log).

---

## Dependências

- Keycloak (US-BIF-09) para SSO.

## Referências

- [Bifrost.md] Seção 6.1 - Matriz de Autenticação
