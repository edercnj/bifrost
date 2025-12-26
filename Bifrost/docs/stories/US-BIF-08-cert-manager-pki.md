# História de Usuário: Cert-Manager PKI

**ID:** US-BIF-08
**TYPE:** Feature
**Epic:** Security & Identity
**Componente:** `Infrastructure (Helm)`

---

## Descrição

Como **Plataforma**,
Eu quero **automatizar a emissão e renovação de certificados TLS**,
Para que **eu possa garantir mTLS em toda a malha sem intervenção manual**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Emissão de Certificado

**Dado** um recurso `Certificate` do Kubernetes
**Quando** aplico o manifesto
**Então** o Cert-Manager deve solicitar a assinatura para o Issuer (Vault ou Self-Signed)
**E** gravar o certificado resultante em um Secret K8s

### Cenário 2: Renovação Automática

**Dado** um certificado próximo da expiração
**Quando** faltar 30 dias (configurável)
**Então** o Cert-Manager deve renová-lo automaticamente
**E** atualizar o Secret correspondente

### Cenário: Observabilidade

**Dado** que o Cert-Manager está rodando
**Então** métricas de expiração de certificados devem gerar alertas
**E** logs de emissão e renovação devem ser registrados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Issuers:** ClusterIssuer para Let's Encrypt (Ingress) e Vault (Interno).
2.  **CRDs:** Certificate, Issuer, ClusterIssuer.

---

## Dependências

- Vault configurado (US-BIF-07) ou AC externa.

## Referências

- [Bifrost.md] Seção 6.1 - Matriz de Autenticação
