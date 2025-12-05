# História de Usuário: Bootstrap de Stamp (Base Apps)

**ID:** US-SIN-03
**TYPE:** Feature
**Epic:** Core Orchestration & Provisioning
**Componente:** `sindri-controller`

---

## Descrição

Como **Sindri Controller**,
Eu quero **instalar as aplicações base (Brokkr, Ingress, Prometheus) no novo cluster**,
Para que **ele se torne um Stamp funcional pronto para receber Células**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Instalação de Base Apps

**Dado** que o cluster K8s está `Ready` e tenho o Kubeconfig
**Quando** o Sindri executa o pipeline de Bootstrap
**Então** ele deve instalar os Helm Charts do Brokkr, Ingress Controller e Yugabyte Operator
**E** verificar se os Pods estão `Running`

### Cenário 2: Registro no Heimdall

**Dado** que o Bootstrap finalizou com sucesso
**Quando** o Ingress Controller obtém um IP público (LoadBalancer)
**Então** o Sindri deve registrar este novo endpoint no Heimdall Global

### Cenário: Observabilidade

**Dado** que o bootstrap executa
**Então** logs devem detalhar a instalação de cada Helm Chart
**E** métricas de sucesso/falha do bootstrap devem ser enviadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Ferramenta:** Usar biblioteca Helm Go Client ou aplicar manifestos via K8s API.
2.  **Ordem:** 1. CRDs -> 2. Operators -> 3. Apps.
3.  **Validação:** Implementar Health Check que chama o endpoint `/healthz` do Brokkr recém-instalado.

---

## Dependências

- Helm Charts das aplicações base publicados em repositório acessível.

## Referências

- [Sindri.md] Seção 3.2 (Composição do Stamp)
