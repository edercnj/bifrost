# Análise: Crossplane vs Terraform no Bifrost

**Data:** 2026-02-18
**Autor:** Análise Arquitetural
**Status:** Proposta

---

## Contexto Atual

O Bifrost **já usa ambos**. O Sindri (ARCHITECTURE-OVERVIEW v3.0.0) lista explicitamente no tech stack:

- **Crossplane v1.15+** — para gerenciar cloud resources via manifestos K8s
- **Terraform 1.9.4** — com estrutura detalhada de módulos em `infra/terraform/`
- **Cluster API (CAPI) v1.7+** — para ciclo de vida de clusters K8s

O `bifrost-provisioning-plan.md` (v3.0.0) é 100% Terraform com esqueleto completo de diretórios e módulos.

A questão real não é "um ou outro", mas **qual camada cada um domina**.

---

## Modelo Proposto: Separação por Camada

### Camada 1 — Infraestrutura Bruta da Nuvem → **Terraform**

Tudo que é "fora do Kubernetes", primitivos de cloud provider:

| Recurso | Exemplos | Por que Terraform |
|---------|----------|-------------------|
| **Rede** | VPC/VNet, Subnets, NAT Gateway, Security Groups, NACLs | Módulos maduros (hashicorp/aws, azurerm, google). State remoto com locking. Terraform plan para review humano antes de apply. |
| **Cluster K8s gerenciado** | EKS, GKE, AKS (control plane + node groups) | Módulos oficiais (terraform-aws-eks). CAPI pode substituir, mas Terraform dá mais controle sobre versão, AMI, networking. |
| **Storage de state** | S3+DynamoDB, GCS, Azure Storage Account | Bootstrap problem — precisa existir antes de qualquer coisa. Terraform puro. |
| **DNS** | Route 53, Cloud DNS, Azure DNS | Zonas autoritativas são criadas 1x. Terraform gerencia lifecycle. |
| **IAM / KMS** | IRSA roles, Service Accounts GCP, Managed Identities, KMS keys | Política de menor privilégio. Terraform permite audit trail via `terraform plan` diff. |
| **Load Balancers de nuvem** | ALB, NLB, GCLB, Azure App GW | Recursos que vivem fora do K8s e precisam de integrações cloud-native (WAF, certificados ACM). |

**Razões concretas para manter Terraform aqui:**

1. **`terraform plan`** — Permite review humano de mudanças de infra antes do apply. Crossplane aplica imediatamente ao reconciliar.
2. **State locking** — DynamoDB/GCS lock previne race conditions em equipes grandes.
3. **Ecossistema maduro** — Módulos como `terraform-aws-eks` têm anos de battle-testing.
4. **Bootstrap** — Crossplane precisa de um cluster K8s para rodar. Quem cria esse primeiro cluster? Terraform.
5. **Compliance** — Equipes de segurança/auditoria já conhecem Terraform. `terraform plan` em CI/CD é padrão de mercado.
6. **Bifrost já tem isso pronto** — O `bifrost-provisioning-plan.md` tem toda a estrutura modular definida.

---

### Camada 2 — Recursos Gerenciados Dentro/Para o K8s → **Crossplane**

Tudo que é "para dentro do Kubernetes" ou que precisa de reconciliação contínua:

| Recurso | Exemplos | Por que Crossplane |
|---------|----------|---------------------|
| **Recursos on-demand por Stamp** | Buckets S3 por Stamp, IAM roles para workloads específicos, DNS records por Cell | Sindri cria via CRD Crossplane → reconciliação automática. Se alguém deleta o bucket, Crossplane recria. |
| **Provisioning dinâmico do Sindri** | VPC + Subnet + NAT para um novo Stamp | O sindri-controller já orquestra via manifestos K8s. Crossplane é o executor natural. |
| **Databases-as-a-Service (futuro)** | Se migrar de YugabyteDB self-managed para managed service (ex: CockroachDB Cloud, Aurora) | Crossplane Compositions abstraem o provider. Troca AWS → GCP sem mudar o Sindri. |
| **Object Storage por Cell** | Buckets MinIO → S3 migration path | XRDs permitem abstração: `StorageBucket` CRD → resolve para S3, GCS ou MinIO conforme o cloud. |
| **Certificates e DNS records dinâmicos** | cert-manager integrations, records de Ingress por Cell | Lifecycle atrelado ao lifecycle do Stamp/Cell no K8s. |

**Razões concretas para Crossplane aqui:**

1. **Kubernetes-native** — O Sindri já é um Operator Go. Aplicar um manifesto YAML é natural; chamar `terraform apply` de dentro de um controller não é.
2. **Reconciliação contínua** — Se alguém deleta um recurso manualmente, Crossplane recria. Terraform só detecta no próximo `plan/apply`.
3. **Composições (XRDs)** — Abstrai multi-cloud. Um `XStamp` CRD pode resolver para AWS, GCP ou Azure transparentemente.
4. **Self-healing de infraestrutura** — Alinhado com a filosofia do Brokkr (self-healing de Cells) e do Bifrost Controller (reconciliation loops).
5. **O Sindri já faz isso** — A doc diz: *"Crossplane atua como Control Plane, delegando configurações complexas ao Terraform via Provider quando necessário."*

---

### Camada 3 — Addons e Apps dentro do K8s → **Nem um nem outro (Helm/ArgoCD)**

| Recurso | Ferramenta | Justificativa |
|---------|-----------|---------------|
| YugabyteDB Operator | Helm via ArgoCD | Lifecycle gerenciado pelo GitOps |
| RabbitMQ | Helm via ArgoCD | Operação declarativa |
| Ingress Controller (NGINX) | Helm via ArgoCD | Config estável |
| cert-manager | Helm via ArgoCD | Integração com Svalinn |
| Prometheus Stack | Helm via ArgoCD | Observabilidade local |
| Brokkr, Huginn, etc. | Helm via ArgoCD | Apps Bifrost |

O `bifrost-provisioning-plan.md` já mostra esses addons via `helm_release` no Terraform, mas a recomendação é migrar para **ArgoCD/Flux** (o próprio doc menciona "Possível GitOps (ArgoCD/Flux)").

**Por quê?** Terraform não é bom para gerenciar lifecycle de Helm releases em clusters ativos — sem reconciliação contínua, sem drift detection nativo, sem rollback automático.

---

## Mapa Decisório por Módulo do Bifrost

| Módulo | O que precisa de IaC | Terraform | Crossplane | Helm/GitOps |
|--------|----------------------|:---------:|:----------:|:-----------:|
| **Bifrost (core)** | Cluster MGMT, VPC global, DNS raiz | ✅ | — | — |
| **Sindri** | Stamps novos (VPC+EKS+Storage) | ✅ base | ✅ dinâmico | — |
| **Brokkr** | Nada (opera dentro do K8s) | — | — | ✅ deploy |
| **Huginn** | Nada (app pura) | — | — | ✅ deploy |
| **Heimdall** | CDN config, DNS records por região | ✅ CDN | ✅ DNS dinâmico | ✅ deploy |
| **Vanir** | DB schema global (YugabyteDB) | — | — | ✅ deploy |
| **Forseti** | Nada (opera dentro do K8s) | — | — | ✅ deploy |
| **Mimir** | Nada (opera dentro do K8s) | — | — | ✅ deploy |
| **Svalinn** | KMS keys, Vault config | ✅ | — | ✅ deploy |
| **Yggdrasil** | Nada (sidecar) | — | — | ✅ deploy |
| **Muninn** | CDN edges, DNS | ✅ CDN | — | — |

---

## O Caso Específico do Sindri: Terraform + Crossplane Juntos

O Sindri é onde ambos coexistem. O fluxo "The Forge" (criação de Stamp) funciona assim:

```
sindri-controller (Go Operator)
    │
    ├── Fase 1: Infra Bruta
    │   ├── Opção A: Crossplane XRD "XStamp"
    │   │   └── Composition resolve para provider-aws/gcp/azure
    │   │       └── VPC + Subnets + NAT + Security Groups
    │   │
    │   └── Opção B: Terraform via Crossplane Provider
    │       └── provider-terraform executa módulos Terraform
    │           └── infra/terraform/stamp/aws/br-south-1/
    │
    ├── Fase 2: Cluster K8s
    │   └── Cluster API (CAPI)
    │       └── MachineDeployment + KubeadmControlPlane
    │
    ├── Fase 3: Bootstrap
    │   └── Helm releases via ArgoCD ApplicationSet
    │       └── Brokkr, Ingress, Prometheus, etc.
    │
    └── Fase 4: Registro
        └── gRPC → Heimdall (RegisterTopology)
```

**Recomendação para o Sindri:**

- **Stamps novos em região já provisionada** → Crossplane XRDs (rápido, declarativo, self-healing)
- **Nova região/cloud from scratch** → Terraform (precisa criar VPC base, IAM, DNS zone, state backend)
- **Terraform Provider para Crossplane** → Para casos complexos onde módulos Terraform existentes são mais maduros que os providers Crossplane nativos

---

## Onde NÃO colocar Crossplane

1. **State backend (S3+DynamoDB)** — Bootstrap problem. Terraform puro.
2. **IAM policies e KMS** — Review humano obrigatório. `terraform plan` em PR.
3. **Cluster MGMT (o primeiro cluster)** — Ovo e galinha. Terraform cria o cluster onde Crossplane vai rodar.
4. **Configurações que mudam raramente** — DNS zones raiz, VPC do Control Plane. Terraform é mais adequado para "cria e esquece".
5. **Compliance-sensitive resources** — Auditoria exige `terraform plan` diff visível em PR antes de qualquer mudança.

---

## Onde NÃO manter Terraform

1. **Helm releases em clusters ativos** — Migrar `helm_release` do `k8s-addons/` para ArgoCD.
2. **Recursos efêmeros por Cell** — Buckets, DNS records, secrets que nascem/morrem com Cells. Crossplane reconcilia.
3. **Recursos que o Sindri cria dinamicamente** — O sindri-controller não deveria executar `terraform apply` como subprocess; deveria criar CRDs Crossplane.
4. **Qualquer recurso que precisa de self-healing** — Terraform não detecta drift em tempo real.

---

## Plano de Ação Sugerido

| # | Ação | Prioridade | Esforço |
|---|------|:----------:|:-------:|
| 1 | Manter `infra/terraform/` para VPC, EKS, IAM, KMS, DNS zones, State backend | — | Já existe |
| 2 | Criar Crossplane Compositions (XRDs) para `XStamp`, `XNetwork`, `XStorage` | Alta | Médio |
| 3 | Migrar `k8s-addons/` (Helm releases) de Terraform para ArgoCD ApplicationSets | Média | Médio |
| 4 | Documentar boundary em ADR (ex: ADR-INFRA-010: Terraform vs Crossplane Boundary) | Alta | Baixo |
| 5 | Implementar `provider-terraform` no Crossplane para módulos Terraform legados | Baixa | Alto |
| 6 | Criar `XStamp` Composition que o sindri-controller usa para provisionar Stamps | Alta | Alto |

---

## Resumo Visual

```
┌─────────────────────────────────────────────────────────┐
│                    TERRAFORM DOMAIN                      │
│  "Infraestrutura Bruta + Bootstrap + Compliance"         │
│                                                          │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ VPC/VNet │ │EKS/GKE/  │ │ IAM/KMS  │ │ DNS Zone │   │
│  │ Subnets  │ │  AKS     │ │ Policies │ │ (raiz)   │   │
│  │ NAT/SG   │ │ Nodes    │ │ Roles    │ │          │   │
│  └──────────┘ └──────────┘ └──────────┘ └──────────┘   │
│  ┌──────────┐ ┌──────────┐                               │
│  │ S3/GCS   │ │ DynamoDB │  ← State backend              │
│  │ (state)  │ │ (locks)  │                               │
│  └──────────┘ └──────────┘                               │
├─────────────────────────────────────────────────────────┤
│                   CROSSPLANE DOMAIN                      │
│  "Recursos Dinâmicos + Self-Healing + Multi-Cloud"       │
│                                                          │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ XStamp   │ │ Buckets  │ │ DNS Recs │ │ IAM per  │   │
│  │ (Sindri  │ │ per Cell │ │ dinâmicos│ │ workload │   │
│  │  CRD)    │ │          │ │          │ │          │   │
│  └──────────┘ └──────────┘ └──────────┘ └──────────┘   │
├─────────────────────────────────────────────────────────┤
│                  HELM / ARGOCD DOMAIN                    │
│  "Apps e Addons dentro do K8s"                           │
│                                                          │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ Yugabyte │ │ RabbitMQ │ │ Brokkr   │ │ Huginn   │   │
│  │ Operator │ │          │ │ Operator │ │          │   │
│  └──────────┘ └──────────┘ └──────────┘ └──────────┘   │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ Ingress  │ │ cert-mgr │ │ Promethe │ │ Forseti  │   │
│  │ NGINX    │ │          │ │ us Stack │ │ Workers  │   │
│  └──────────┘ └──────────┘ └──────────┘ └──────────┘   │
└─────────────────────────────────────────────────────────┘
```
