# História de Usuário: Vault Setup

**ID:** US-BIF-07
**TYPE:** Feature
**Epic:** Security & Identity
**Componente:** `Infrastructure (Helm)`

---

## Descrição

Como **Security Officer**,
Eu quero **um cofre centralizado para gestão de segredos (Vault)**,
Para que **as aplicações não tenham credenciais hardcoded e eu possa rotacioná-las automaticamente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Injeção de Segredos

**Dado** um Pod anotado com `vault.hashicorp.com/agent-inject: "true"`
**Quando** o Pod inicia
**Então** o Vault Agent Sidecar deve injetar o segredo em `/vault/secrets/config`
**E** a aplicação deve conseguir ler o arquivo

### Cenário 2: Auto Unseal

**Dado** que o cluster Vault reinicia
**Quando** ele sobe
**Então** deve se desbloquear automaticamente (Auto Unseal) usando KMS da Cloud (AWS KMS / GCP KMS)

### Cenário: Observabilidade

**Dado** que o Vault está servindo requisições
**Então** métricas de latência de seal/unseal e login devem ser coletadas
**E** audit logs de acesso a segredos devem ser enviados para o SIEM/Loki

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Engine:** KV v2 e PKI.
2.  **Storage:** Consul ou Raft (Integrated Storage).
3.  **Integração:** Kubernetes Auth Method.

---

## Dependências

- Chave KMS na Cloud Provider para Auto Unseal.
- Dev/CI: LocalStack não cobre KMS de forma completa; usar método de unseal manual ou mock específico. Referência [ADR-BIFROST-23].

## Referências

- [Bifrost.md] Seção 6.1 - Gestão de Segredos Estáticos
