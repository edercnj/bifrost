# História de Usuário: Infraestrutura e Escala de Conectores

**ID:** US-HUG-09
**TYPE:** Feature
**Epic:** Operations & Infrastructure
**Componente:** `connector-iso8583`

---

## Descrição

Como **SRE**,
Eu quero **deployar conectores isolados para cada adquirente com auto-scaling independente**,
Para que **um pico de tráfego na Cielo não afete a performance da Rede**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Isolamento de Pods

**Dado** que tenho conectores para Cielo e Rede
**Quando** faço o deploy
**Então** eles devem rodar em Deployments separados (`huginn-connector-cielo`, `huginn-connector-rede`)
**E** ter Resource Quotas independentes

### Cenário 2: HPA (Horizontal Pod Autoscaler)

**Dado** que o conector Cielo está com alta CPU
**Quando** ultrapassa 70%
**Então** o HPA deve criar novas réplicas automaticamente
**E** o gRPC Load Balancing deve distribuir as novas conexões

### Cenário: Observabilidade

**Dado** que conectores escalam
**Então** métricas de CPU/Memória por adquirente devem ser visíveis
**E** logs de restart de pods devem ser correlacionados com erros de transação

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Helm Chart:** Genérico para conectores, parametrizável por `acquirer_id`.
2.  **Network Policy:** Restringir acesso apenas ao Huginn.

---

## Dependências

- Cluster K8s.

## Referências

- [ADR-HUGINN-09] Bulkhead de Conectores
