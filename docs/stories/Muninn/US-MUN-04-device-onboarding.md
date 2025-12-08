# História de Usuário: Onboarding de Dispositivo

**ID:** US-MUN-04
**TYPE:** Feature
**Epic:** Identity & Security
**Componente:** `muninn-sdk`

---

## Descrição

Como **Lojista**,
Eu quero **ativar meu dispositivo usando um código seguro**,
Para que **eu possa começar a vender sem configurações técnicas complexas**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Geração de Chaves

**Dado** que o usuário inseriu um código de ativação válido
**Quando** o SDK inicia o processo
**Então** ele deve solicitar ao Secure Enclave a geração de um par de chaves ECC P-256
**E** garantir que a chave privada não seja exportável

### Cenário 2: Troca de CSR por Certificado

**Dado** que o par de chaves foi gerado
**Quando** o SDK envia o CSR e o Código para o Svalinn
**Então** deve receber de volta um certificado X.509 assinado
**E** armazená-lo no Keystore do sistema

### Cenário: Observabilidade

**Dado** que o onboarding ocorre
**Então** o tempo total de geração de chaves e assinatura deve ser medido
**E** logs devem registrar o sucesso do provisionamento

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Hardware:** Android Keystore / iOS Secure Enclave / Linux TPM.
2.  **Protocolo:** HTTP/1.1 ou HTTP/2 sobre TLS público (para o primeiro acesso).
3.  **ADR Compliance:** Seguir `ADR-MUNINN-10` (Zero Trust).

---

## Dependências

- Serviço Svalinn acessível publicamente (ou via Seed).
- Código de ativação válido (gerado pelo Vanir/Keycloak).

## Referências

- [ADR-MUNINN-10] Zero Trust (mTLS)
