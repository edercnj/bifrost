# História de Usuário: Emissão de Identidade Inicial (Onboarding)

**ID:** US-SVA-01
**TYPE:** Feature
**Epic:** Core PKI & Onboarding
**Componente:** `svalinn-api`

---

## Descrição

Como **Dispositivo Muninn (SDK)**,
Eu quero **obter meu primeiro certificado X.509 apresentando um Código de Ativação**,
Para que **eu possa me autenticar na rede Bifrost sem usar senhas estáticas**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Onboarding com Sucesso

**Dado** que o SDK gerou um par de chaves e um CSR
**E** possui um Activation Code válido "123456"
**Quando** chama `SignIdentity(CSR, "123456")`
**Então** o Svalinn deve retornar um certificado assinado válido por 90 dias
**E** a cadeia de confiança completa (Intermediate + Root)

### Cenário 2: Código Inválido

**Dado** que o SDK envia um Activation Code expirado ou inexistente
**Quando** chama `SignIdentity`
**Então** o Svalinn deve rejeitar a requisição com erro `PERMISSION_DENIED`
**E** não deve assinar o CSR

### Cenário 3: CSR Malformado

**Dado** que o SDK envia um CSR com algoritmo fraco (RSA 1024)
**Quando** chama `SignIdentity`
**Então** o Svalinn deve rejeitar com erro `INVALID_ARGUMENT` (Policy Violation)

### Cenário: Observabilidade

**Dado** que uma emissão é solicitada
**Então** logs devem registrar o sucesso da operação e o Serial Number
**E** métricas de "certificates_issued" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Protocolo:** gRPC (`SignIdentity`).
2.  **Criptografia:** Aceitar apenas chaves ECDSA P-256 (Devices) ou P-384.
3.  **ADR Compliance:** Seguir `ADR-SVALINN-05` (Onboarding via CSR).

---

## Dependências

- US-SVA-03 (Validação Keycloak).
- US-SVA-02 (Integração Vault).

## Referências

- [ADR-SVALINN-05] Onboarding via CSR
