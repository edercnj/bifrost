---
service: sindri
version: v5.0
runtime: Go 1.22 (K8s Operator)
location: Stamp-MGMT
domain: Infrastructure
---

# Sindri — Operador de Infraestrutura Global

## Objetivo

Operador Global que provisiona Infrastructure Stamps (Clusters K8s + DB + VPC) quando a capacidade regional se esgota. Gerencia o ciclo de vida de Stamps a partir do Stamp-MGMT.

## Responsabilidades

- Provisionamento de novos Stamps (Cluster K8s + VPC) via Crossplane + CAPI.
- Monitoramento de capacidade agregada via Thanos/Prometheus.
- Rotação de Stamps (Blue/Green de clusters).
- Drenagem e destruição de Stamps subutilizados.
- Exposição de métricas de capacidade para [Vanir](vanir.md) (Placement).

## Stack Tecnológico

| Componente        | Tecnologia                   | Detalhes                                                        |
| :---------------- | :--------------------------- | :-------------------------------------------------------------- |
| **Runtime**       | Go 1.22 (K8s Operator)       | Custom Resource Definitions (CRDs) para Stamps.                |
| **IaC**           | Crossplane + CAPI             | Provisionamento multi-cloud de infraestrutura.                  |
| **State Store**   | PostgreSQL Global              | Backend de estado no Stamp-MGMT.                                |
| **Observabilidade** | Thanos/Prometheus           | Métricas agregadas de todos os Stamps para decisão de escala.   |

## Interfaces

### Expõe (REST/JSON)

| Endpoint                         | Método | Descrição                             |
| :------------------------------- | :----- | :------------------------------------ |
| `/api/v1/stamps`                 | GET    | Lista de Stamps e status              |
| `/api/v1/stamps/{id}/capacity`   | GET    | Capacidade do Stamp                   |
| `/api/v1/stamps/provision`       | POST   | Provisionamento de novo Stamp          |
| `/api/v1/stamps/{id}/drain`      | POST   | Drenagem de Stamp                     |

### Consome (Requires)

| Origem              | Interface         | Propósito                          |
| :------------------ | :---------------- | :--------------------------------- |
| Thanos/Prometheus   | PromQL queries    | Métricas de capacidade agregadas   |
| Crossplane/CAPI     | K8s CRDs          | Provisionamento de infraestrutura  |

## Regras de Escala

| Regra                | Threshold                          | Ação                                       |
| :------------------- | :--------------------------------- | :----------------------------------------- |
| Criar novo Stamp     | Stamp > 80% capacidade por 7 dias  | Sindri provisiona novo Stamp               |
| NÃO criar Stamp      | Capacidade resolvida via HPA       | [Brokkr](brokkr.md) escala Cells primeiro (mais barato) |
| Drenar Stamp         | Stamp < 20% utilização por 30 dias | Migrar tenants, drenar, destruir           |

## Dependências

### Hard (Obrigatórias)

- PostgreSQL Global (state store)
- Crossplane/CAPI (provisionamento)

### Soft (Degradáveis)

- Thanos/Prometheus (métricas para decisão)

## Localização

**Stamp-MGMT** (Nível 2 — Control Plane Global).
