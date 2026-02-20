---
id: sindri-core
title: Sindri Core (Infra Engine)
type: Component-Architecture
version: 3.0.0
compatibility: ["sindri-v3.0"]
tech_stack: ["Go 1.22", "Terraform CDK", "Crossplane"]
domain: Infrastructure-Provisioning
owners: ["Bifrost DevOps Team"]
status: Final
---

# Sindri Core (Infra Engine)

**Sindri Core** é o motor responsável pela materialização física dos Stamps. Ele
abstrai a nuvem (AWS/Azure/OnPrem), traduzindo intenções abstratas ("Preciso de
um Stamp no Brasil") em recursos concretos (VPC, EKS, RDS).

## 1. Arquitetura Interna

### 1.1 Camadas de Abstração

1. **Intent Layer (Intenção)**: Definição agnóstica de nuvem (`Region: br-se1`,
   `Size: Large`).
2. **Translation Layer (Tradução)**: Seleciona o "Driver" correto (ex:
   `TF-AWS-EKS`).
3. **Execution Layer (Execução)**: Aplica o plano (Terraform Apply / Crossplane
   Reconcile).

### 1.2 Visão Modular

```mermaid
graph TD
    subgraph Sindri_Core ["Sindri Core (Engine)"]
        Planner[Resource Planner]
        StateMgr[State Manager]
        DriverFactory[Cloud Driver Factory]

        Planner -- "Bloqueia Estado" --> StateMgr
        Planner -- "Seleciona Driver" --> DriverFactory

        DriverFactory -- "AWS" --> TF_AWS[Terraform AWS Module]
        DriverFactory -- "Azure" --> TF_Azure[Terraform Azure Module]
    end
```

---

## 2. Padrão Lógico: "Stamp Factory"

Para garantir uniformidade, um Stamp nunca é criado manualmente.

- **VPC & Rede**: Sempre cria 3 Subnets Privadas, 3 Públicas, NAT Gateways
  redundantes.
- **Compute**: EKS/AKS gerenciado com Node Groups Auto-Scaling.
- **Storage**: Classes de Armazenamento para NVMe local (Yugabyte).

---

## 3. Gestão de Estado (Drift Detection)

Sindri monitora proativamente se a infraestrutura real divergiu da definição.

- **Drift Check**: Roda a cada 6h. Se detectar (ex: alguém deletou um SG
  manualmente), tenta corrigir ou alerta.

---

## 4. Configuração

| Variável            | Tipo   | Padrão | Descrição                       |
| :------------------ | :----- | :----- | :------------------------------ |
| `TF_STATE_BUCKET`   | S3URI  | -      | Armazenamento remoto do tfstate |
| `CLOUD_CREDENTIALS` | Secret | -      | Credenciais AWS/Azure/GCP       |

---

## 5. Observabilidade

| Nome da Métrica             | Tipo      | Descrição                 |
| :-------------------------- | :-------- | :------------------------ |
| `sindri_provision_duration` | Histogram | Tempo para criar um Stamp |
| `sindri_drift_events`       | Counter   | Drifts detectados         |
