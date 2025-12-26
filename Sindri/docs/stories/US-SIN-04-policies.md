# História de Usuário: Gestão de Políticas de Infraestrutura (CRD)

**ID:** US-SIN-04
**TYPE:** Feature
**Epic:** Governance & Policies
**Componente:** `sindri-api`

---

## Descrição

Como **Engenheiro de Plataforma**,
Eu quero **definir regras de escala e manutenção via arquivos YAML (CRDs)**,
Para que **eu possa gerenciar a infraestrutura usando GitOps**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Aplicação de Política

**Dado** um manifesto `InfrastructurePolicy` definindo `minStamps: 2` para a região "BR"
**Quando** aplico este arquivo no cluster de gestão (`kubectl apply`)
**Então** o Sindri deve reconciliar o estado, garantindo que existam pelo menos 2 Stamps na região

### Cenário 2: Validação de Schema

**Dado** um manifesto com `scaleUpThreshold: 150` (inválido)
**Quando** tento aplicar
**Então** o Admission Webhook deve rejeitar a operação com erro de validação

### Cenário: Observabilidade

**Dado** que uma política é reconciliada
**Então** logs de auditoria devem registrar a mudança de estado desejado
**E** métricas de conformidade (Policy Compliance) devem ser atualizadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **CRD:** Definir `InfrastructurePolicy` com OpenAPI Schema Validation.
2.  **Controller:** Implementar Reconcile Loop usando Kubebuilder/Controller-Runtime.
3.  **ADR Compliance:** Seguir `ADR-SINDRI-09` (CRDs de Contrato).

---

## Dependências

- Acesso ao Cluster de Gestão.

## Referências

- [ADR-SINDRI-09] CRDs de Contrato
