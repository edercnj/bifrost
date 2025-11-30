# História de Usuário: Validating Admission Webhook Infra

**ID:** US-BRO-11
**TYPE:** Feature
**Epic:** Advanced Reliability & Integration
**Componente:** `brokkr-operator`

---

## Descrição

Como **Operador de Plataforma**,
Eu quero **validar os CRDs `CellAutoscaler` antes de serem persistidos no etcd**,
Para que **eu impeça configurações inválidas (ex: threshold negativo) de quebrarem o operador**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Setup de Certificados

**Dado** que o Webhook precisa rodar em HTTPS
**Quando** o operador sobe
**Então** o Cert-Manager deve injetar um certificado válido no Pod
**E** o `ValidatingWebhookConfiguration` deve ser atualizado com o CA Bundle correto

### Cenário 2: Rejeição de Configuração

**Dado** um CRD com `minReplicas: -1`
**Quando** aplico via kubectl
**Então** o Webhook deve interceptar e retornar erro 400 "Invalid Configuration"

---

## Requisitos Técnicos

1.  **Componente:** Webhook Server (parte do binário do operador).
2.  **Infra:** Cert-Manager para gestão de certificados internos.

---

## Dependências

- Cert-Manager (US-BIF-08).

## Referências

- [Brokkr.md] Seção 8.1 - CellAutoscaler
