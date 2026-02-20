---
service: brokkr
version: v5.0
runtime: Go 1.22 (K8s Operator)
location: Stamp Regional
domain: Infrastructure
---

# Brokkr — Operador de Cells Local

## Objetivo

Operador Local (por Stamp) que gerencia o ciclo de vida lógico das Cells dentro de um Stamp. Materializa namespaces, aplica templates e escala horizontalmente.

## Responsabilidades

- Criação de Cells (namespace K8s `cell-<tenant>-<n>`) a partir de Cell Templates.
- Escala horizontal de Cells via HPA (baseado em métricas de CPU/TPS).
- Cell Splitting — isolar tenants ruidosos em novas Cells.
- Aplicação de ConfigMaps, Secrets e Services de entrada por Cell.
- Deployment de `huginn-core` dentro de cada Cell.

## Stack Tecnológico

| Componente  | Tecnologia               | Detalhes                                              |
| :---------- | :------------------------ | :---------------------------------------------------- |
| **Runtime** | Go 1.22 (K8s Operator)    | CRDs para Cells. Um Brokkr por Stamp.                |
| **K8s API** | Kubernetes API (client-go) | Cria namespaces, deployments, HPA, services.          |

## Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Operator Pattern:** Brokkr é um K8s Operator que reconcilia o estado desejado das Cells.
- **Cell Template:** template padrão que define a composição de uma Cell ([huginn-core](huginn.md), configmaps, secrets, services).
- **Cell Splitting:** quando um tenant gera carga excessiva, Brokkr cria uma Cell dedicada e migra o tenant.

## Interfaces

### Expõe (Provides)

CRDs do Kubernetes (Custom Resources: `Cell`, `CellTemplate`).

### Consome (Requires)

| Origem | Interface        | Propósito                     |
| :----- | :--------------- | :---------------------------- |
| [Vanir](vanir.md)  | Eventos Kafka    | `CellUp`/`CellDown` triggers |
| K8s    | Kubernetes API   | Gestão de recursos            |

## Dependências

### Hard (Obrigatórias)

- Kubernetes API

### Soft (Degradáveis)

- [Vanir](vanir.md) (eventos de placement via Kafka)

## Localização

Dentro de cada **Stamp Regional** (Nível 3). Um Brokkr por Stamp, no namespace `bifrost-system`.
