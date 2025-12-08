# História de Usuário: Revogação Administrativa de Certificado

**ID:** US-SVA-06
**TYPE:** Feature
**Epic:** Revocation & Governance
**Componente:** `svalinn-api`

---

## Descrição

Como **Operador de Segurança**,
Eu quero **revogar imediatamente um certificado comprometido**,
Para que **o dispositivo ou serviço associado perca o acesso à rede Bifrost**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Revogação por Serial

**Dado** que o certificado com serial "AA:BB:CC" foi reportado como roubado
**Quando** eu chamo `RevokeCertificate("AA:BB:CC", reason="key_compromise")`
**Então** o Svalinn deve marcar o certificado como revogado no banco de dados
**E** disparar a atualização da CRL (US-SVA-07)

### Cenário 2: Idempotência

**Dado** que o certificado já está revogado
**Quando** tento revogar novamente
**Então** o sistema deve retornar sucesso (200 OK) sem efeitos colaterais

### Cenário: Observabilidade

**Dado** que uma revogação é solicitada
**Então** logs de auditoria devem registrar o operador e o motivo
**E** métricas de "certificates_revoked" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **API:** gRPC `RevokeCertificate`.
2.  **Persistência:** Tabela `revoked_certificates` no YugabyteDB.
3.  **Segurança:** Endpoint protegido por RBAC estrito (apenas Admins).

---

## Dependências

- Autenticação de Operador (OIDC/Keycloak).

## Referências

- [ADR-SVALINN-08] Governança e Revogação
