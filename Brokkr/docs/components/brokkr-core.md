---
id: brokkr-core
title: Brokkr Core (Cell Engine)
type: Component-Architecture
version: 3.0.0
compatibility: ["brokkr-v3.0"]
tech_stack: ["Go 1.22", "Helm SDK", "Kustomize Lib"]
domain: Infrastructure-Core
owners: ["Bifrost Platform Team"]
status: Final
---

# Brokkr Core (Cell Engine)

**Brokkr Core** é o "Motor de Construção". É uma biblioteca (importada pelo Controller) responsável pela lógica pura de renderização, validação e diferenciação da infraestrutura da Célula. Ele não fala com o Kubernetes diretamente; ele gera Manifestos.

## 1. Arquitetura Interna

O Core opera como uma **Função Pura**: `Manifests = F(Spec, Templates)`.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Brokkr_Core ["Brokkr Core (Lib)"]
        Renderer[Template Renderer]
        Validator[Schema Validator]
        Calculator[Resource Calculator]

        Spec[Cell Spec] --> Validator
        Validator --> Calculator
        Calculator --> Renderer

        Templates[Helm Charts] --> Renderer
    end
```

### 1.2 Lógica de Cálculo de Recursos

Antes de renderizar, o Brokkr calcula o tamanho necessário da Célula.

**Algoritmo de Quotas:**

1. **Entrada**: Tier do Merchant (Gold/Silver), TPS esperado.
2. **Cálculo**:
   - `CPU = TPS * 0.002 Core`
   - `RAM = TPS * 5 MB`
3. **Restrição**: Aplica LimitRange do Namespace.
4. **Saída**: `Request/Limits` para os Pods Huginn.

---

## 2. Lógica de Construção (Factory)

### 2.1 O "Cell Stamp"

Uma célula padrão é composta por:

1. **Deployment**: Huginn (Backend).
2. **Sidecar Injection**: Yggdrasil (Data Proxy).
3. **Service**: ClusterIP interno.
4. **HPA**: Autoscaler horizontal (CPU/Memória).
5. **PDB**: Pod Disruption Budget (minAvailable: 1).
6. **VirtualService**: Roteamento Istio.

---

## 3. Configuração

| Variável             | Tipo   | Padrão    | Descrição             |
| :------------------- | :----- | :-------- | :-------------------- |
| `CHART_PATH`         | Path   | `/charts` | Local dos Helm Charts |
| `DEFAULT_HUGINN_IMG` | String | -         | Imagem Docker Base    |

---

## 4. Observabilidade

Como é uma lib, ele emite métricas para o processo hospedeiro (Controller).

| Nome da Métrica             | Tipo      | Descrição                       |
| :-------------------------- | :-------- | :------------------------------ |
| `brokkr_render_duration_ms` | Histogram | Tempo para gerar YAMLs          |
| `brokkr_quota_cpu_cores`    | Gauge     | Total de CPU alocado por Célula |
