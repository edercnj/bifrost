# História de Usuário: Gestão de Perfis de Certificado

**ID:** US-SVA-10
**TYPE:** Feature
**Epic:** Advanced Security & Operations
**Componente:** `svalinn-api`

---

## Descrição

Como **Operador de PKI**,
Eu quero **definir perfis de certificado (Templates)**,
Para que **dispositivos POS tenham restrições diferentes de servidores backend**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Perfil POS

**Dado** uma solicitação de um terminal
**Quando** emito o certificado com perfil `POS_TERMINAL`
**Então** ele deve ter `KeyUsage: DigitalSignature` e `ExtendedKeyUsage: ClientAuth`
**E** validade de 7 dias

### Cenário 2: Perfil Backend

**Dado** uma solicitação de um serviço
**Quando** emito com perfil `BACKEND_SERVICE`
**Então** deve ter `ExtendedKeyUsage: ServerAuth, ClientAuth`
**E** validade de 90 dias

### Cenário: Observabilidade

**Dado** que um perfil é aplicado
**Então** logs devem registrar o perfil escolhido
**E** métricas de "certificates_by_profile" devem ser atualizadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Config:** Arquivos YAML ou tabela no banco definindo os perfis.
2.  **Validação:** A API deve rejeitar CSRs que não batem com o perfil solicitado.

---

## Dependências

- Nenhuma.

## Referências

- [Svalinn.md] Seção 4 - Perfis
