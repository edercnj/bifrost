# História de Usuário: Validação de Activation Code (Keycloak)

**ID:** US-SVA-03
**TYPE:** Feature
**Epic:** Core PKI & Onboarding
**Componente:** `svalinn-api`

---

## Descrição

Como **Svalinn Service**,
Eu quero **validar se o Código de Ativação apresentado pertence a um Merchant válido**,
Para que **eu possa vincular a identidade criptográfica (Certificado) à identidade de negócio (MerchantID)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Código Válido

**Dado** que o código "123456" está ativo no Keycloak para o Merchant "M-100"
**Quando** o Svalinn consulta o Keycloak
**Então** o Keycloak retorna `valid=true` e `merchant_id="M-100"`
**E** o Svalinn inclui "M-100" no campo Organization Unit (OU) ou SAN do certificado

### Cenário 2: Código de Uso Único

**Dado** que o código "123456" já foi usado
**Quando** o Svalinn tenta validar novamente
**Então** o Keycloak deve retornar `valid=false` (Already Used)

### Cenário: Observabilidade

**Dado** que um código é validado
**Então** logs devem registrar o MerchantID associado (sucesso) ou motivo de rejeição
**E** métricas de "activation_code_validation" devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Integração:** API REST do Keycloak (ou SPI customizada).
2.  **Segurança:** O código deve ter entropia suficiente e TTL curto (ex: 15 min).
3.  **Metadados:** O MerchantID retornado deve ser gravado no certificado para permitir roteamento e autorização.

---

## Dependências

- Keycloak configurado com Realm Bifrost.

## Referências

- [Svalinn.md] Seção 4.1 (Onboarding)
