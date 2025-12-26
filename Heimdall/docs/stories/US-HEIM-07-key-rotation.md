# História de Usuário: Rotação Chain of Trust

**ID:** US-HEIM-07
**TYPE:** Feature
**Epic:** Security & Governance
**Componente:** `heimdall-publisher`

---

## Descrição

Como **Arquiteto de Segurança**,
Eu quero **rotacionar as chaves de assinatura sem precisar atualizar o SDK nos clientes**,
Para que **eu possa responder a incidentes de segurança em horas, não semanas**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Assinatura da Nova Chave

**Dado** que criei uma nova chave `v2`
**Quando** a ativo
**Então** devo gerar uma assinatura da chave pública `v2` usando a chave privada `v1` (Chain of Trust)
**E** disponibilizar essa prova no Key Distribution Center (KDC)

### Cenário 2: Validação no SDK

**Dado** que o SDK conhece apenas `v1`
**Quando** ele recebe um mapa assinado por `v2`
**Então** ele deve baixar a chave pública `v2` do KDC
**E** validar que ela foi assinada por `v1` antes de aceitá-la

### Cenário: Observabilidade

**Dado** que a rotação de chaves ocorre
**Então** logs devem registrar a criação da prova de confiança (Chain of Trust)
**E** métricas devem indicar a propagação da nova chave

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **KDC:** Endpoint estático servindo chaves públicas e suas assinaturas cruzadas.
2.  **Formato:** JSON Web Key (JWK) ou PEM assinado.
3.  **ADR Compliance:** Seguir `ADR-HEIMDALL-10` (Rotação sem Update).

---

## Dependências

- Infraestrutura de KDC (pode ser o próprio Seed Server ou CDN).

## Referências

- [ADR-HEIMDALL-10] Rotação sem Update
