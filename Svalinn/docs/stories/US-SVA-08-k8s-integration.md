# História de Usuário: Integração K8s Cert-Manager

**ID:** US-SVA-08
**TYPE:** Feature
**Epic:** Revocation & Governance
**Componente:** `svalinn-cert-manager-webhook`

---

## Descrição

Como **Engenheiro de Plataforma**,
Eu quero **que os Pods do Kubernetes obtenham certificados mTLS automaticamente**,
Para que **a comunicação entre microserviços seja Zero Trust sem complexidade para o desenvolvedor**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Emissão para Workload

**Dado** que crio um Pod com a annotation `cert-manager.io/issuer: svalinn-issuer`
**Quando** o Pod inicia
**Então** o cert-manager deve solicitar um certificado ao Svalinn
**E** montar o segredo `tls-secret` no Pod contendo o par de chaves

### Cenário 2: SPIFFE ID

**Dado** que o Pod pertence ao ServiceAccount "huginn" no Namespace "payments"
**Então** o certificado emitido deve conter o SPIFFE ID `spiffe://bifrost.io/ns/payments/sa/huginn` no campo SAN URI

### Cenário: Observabilidade

**Dado** que o cert-manager solicita um certificado
**Então** logs devem registrar o SPIFFE ID emitido
**E** métricas de latência de emissão para K8s devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Integração:** Implementar um `External Issuer` para o cert-manager ou configurar o Vault Issuer apontando para o backend do Svalinn.
2.  **Autenticação:** Usar Kubernetes Service Account Token Volume Projection para autenticar o Pod junto ao Vault/Svalinn.

---

## Dependências

- Cert-Manager instalado no cluster.

## Referências

- [Svalinn.md] Seção 3.2 (Componentes)
