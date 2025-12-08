# História de Usuário: Integração Cloud HSM

**ID:** US-SVA-09
**TYPE:** Feature
**Epic:** Advanced Security & Operations
**Componente:** `svalinn-ca`

---

## Descrição

Como **CISO**,
Eu quero **que as chaves da Root CA sejam armazenadas em um HSM (Hardware Security Module)**,
Para que **seja fisicamente impossível roubar a chave mestra, mesmo com acesso root aos servidores**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Assinatura via HSM

**Dado** que o Svalinn precisa assinar um certificado intermediário
**Quando** ele solicita a operação
**Então** o Vault deve delegar a assinatura para o Cloud HSM (AWS/GCP) via plugin PKCS#11
**E** a chave privada nunca deve ser exposta na memória do Vault

### Cenário 2: FIPS 140-2 Level 3

**Dado** uma auditoria de compliance
**Então** o HSM utilizado deve ser certificado FIPS 140-2 Level 3

### Cenário: Observabilidade

**Dado** que o HSM é acessado
**Então** logs de auditoria do HSM (CloudTrail) devem ser gerados
**E** métricas de latência de assinatura criptográfica devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Infra:** AWS CloudHSM ou Azure Key Vault Managed HSM.
2.  **Integração:** Vault Enterprise ou Plugin Community.

---

## Dependências

- Cluster HSM provisionado.

## Referências

- [Svalinn.md] Seção 2 - Stack Tecnológico
