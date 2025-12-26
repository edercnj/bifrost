# História de Usuário: Integração com Vault PKI

**ID:** US-SVA-02
**TYPE:** Feature
**Epic:** Core PKI & Onboarding
**Componente:** `svalinn-api`

---

## Descrição

Como **Svalinn Service**,
Eu quero **delegar a assinatura criptográfica para o HashiCorp Vault**,
Para que **as chaves privadas da CA Intermediária permaneçam protegidas e auditadas pelo Vault**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Assinatura Delegada

**Dado** que o Svalinn validou as regras de negócio de um CSR
**Quando** ele encaminha o CSR para o endpoint `/pki/sign` do Vault
**Então** o Vault deve retornar o certificado assinado
**E** o Svalinn deve repassar esse certificado ao cliente

### Cenário 2: Falha no Vault

**Dado** que o Vault está selado ou indisponível
**Quando** o Svalinn tenta assinar
**Então** deve retornar erro `UNAVAILABLE` para o cliente
**E** logar um alerta crítico de infraestrutura

### Cenário: Observabilidade

**Dado** que o Svalinn comunica com o Vault
**Então** métricas de latência e erro do Vault devem ser monitoradas
**E** logs de auditoria devem registrar a delegação de assinatura

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Auth:** O Svalinn deve se autenticar no Vault via Kubernetes Auth Method (Service Account).
2.  **Policy:** O token do Svalinn deve ter permissão estrita apenas para `sign` na role `bifrost-devices`.
3.  **ADR Compliance:** Seguir `ADR-SVALINN-02` (Vault + Shamir).

---

## Dependências

- Instância do Vault configurada com PKI Engine montada.

## Referências

- [ADR-SVALINN-02] Vault + Shamir
