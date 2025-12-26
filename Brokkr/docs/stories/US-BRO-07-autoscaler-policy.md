# História de Usuário: Gestão de Políticas via CRD CellAutoscaler

**ID:** US-BRO-07
**TYPE:** Feature
**Epic:** Governance & Observability
**Componente:** `brokkr-operator`

---

## Descrição

Como **SRE**,
Eu quero **definir as regras de auto-scaling via arquivos YAML (GitOps)**,
Para que **eu possa versionar, auditar e replicar configurações entre ambientes**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Aplicação de Política

**Dado** um arquivo `policy-prod.yaml` com `threshold: 400`
**Quando** aplico via `kubectl apply`
**Então** o Brokkr deve ler a nova configuração imediatamente
**E** passar a usar 400 TPS como gatilho

### Cenário 2: Validação de Schema

**Dado** um manifesto com `threshold: -10` (inválido)
**Quando** tento aplicar
**Então** o Webhook de validação deve rejeitar o request
**E** retornar erro explicativo

### Cenário: Observabilidade

**Dado** que uma nova política é aplicada
**Então** logs de auditoria devem registrar quem aplicou e o diff
**E** métricas de reload de configuração devem ser geradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **CRD:** Definição OpenAPI v3 com validações (Min/Max).
2.  **Webhook:** ValidatingAdmissionWebhook para regras complexas.
3.  **ADR Compliance:** Seguir `ADR-BROKKR-09` (Contrato via CRDs).

---

## Dependências

- Cert-manager para certificados do Webhook (opcional, mas recomendado).

## Referências

- [ADR-BROKKR-09] Contrato via CRDs
