---
id: SPEC-003
title: Fundação IaC Multi-Cloud (Terraform-First)
phase: 0
services: [transversal, sindri, brokkr]
depends_on: [SPEC-002]
status: ready
sources:
  - v1/Bifrost/docs/bifrost-provisioning-plan.md
  - v1/Bifrost/docs/FOUNDATIONAL-ARCHITECTURE.md
  - v1/crossplane-vs-terraform-analysis.md
v2_refs:
  - v2/02-padroes-globais.md
  - v2/services/sindri.md
  - v2/services/brokkr.md
---

# SPEC-003 — Fundação IaC Multi-Cloud (Terraform-First)

## 1. Objetivo

Estabelecer a fundação de Infraestrutura como Código do Bifrost para AWS, GCP e Azure, sob a máxima do legado — *"Everything in Kubernetes: a nuvem fornece infraestrutura bruta; o resto é pod"* — atualizada para a stack v2. Define as 7 camadas de fundação, a ordem de bootstrapping do Stamp-MGMT e dos Stamps regionais, a estrutura `infra/terraform/` com state remoto e locking, e consolida a decisão **Terraform-first vs Crossplane** como mini-ADR. A camada de dados legada (YugabyteDB/RabbitMQ/MinIO) é substituída por **CloudNativePG + Kafka KRaft**.

## 2. Valor de Negócio

- **Problema:** o Stamp dev hoje só existe como scripts locais; sem IaC padronizada não há como provisionar ambientes Dev/Staging/Prod reprodutíveis, nem base para o Sindri automatizar a criação de Stamps ("The Forge").
- **Beneficiários:** SRE/Platform (provisionamento auditável por PR), Sindri/Brokkr (consomem a fronteira IaC definida aqui), segurança/compliance (`terraform plan` como trilha de auditoria), times de serviço (módulo `bifrost-service` pronto).
- **Métrica de sucesso:** um Stamp dev completo (rede + cluster + dados + segurança + observabilidade) é provisionado fim-a-fim por pipeline, sem passos manuais além das aprovações.

## 3. Escopo

1. **7 camadas de fundação** (Level 0, herdadas de `FOUNDATIONAL-ARCHITECTURE.md`, dados atualizados):

   | # | Camada | Componentes v2 |
   | :-- | :-- | :-- |
   | 1 | IaC | Terraform 1.6+, Crossplane (recursos dinâmicos), CAPI (lifecycle de clusters regionais) |
   | 2 | Network & CNI | VPC/VNet/Subnets, Cilium/Calico, NetworkPolicies, mTLS |
   | 3 | Data | **PostgreSQL 16 via CloudNativePG, Kafka 3.7 KRaft, Dragonfly** (era YugabyteDB/RabbitMQ/MinIO) |
   | 4 | Security | Vault, Keycloak, SPIFFE/SPIRE, OPA/Gatekeeper, cert-manager |
   | 5 | Observability | Prometheus + Thanos, Loki, Tempo, OTel Collector, Grafana |
   | 6 | Delivery | ArgoCD (GitOps), Harbor (registry), repositório de charts |
   | 7 | DNS & Ingress | External-DNS, cert-manager, Ingress Controller |

2. **Estrutura Terraform** — fusão do esqueleto do `bifrost-provisioning-plan.md` com as convenções do golden template (SPEC-002):

   ```text
   infra/terraform/
     modules/                  # biblioteca oficial (source of truth)
       network/                # aws-vpc, gcp-vpc, azure-vnet
       k8s-cluster/            # aws-eks, gcp-gke, azure-aks
       postgres-cnpg/          # CloudNativePG Operator + CRDs Cluster (era yugabyte)
       kafka/                  # Kafka KRaft StatefulSet/Strimzi + tópicos declarativos (era rabbitmq)
       cache-dragonfly/
       auth-keycloak/
       pki-svalinn/            # Vault, cert-manager, issuers mTLS
       observability/
       dns/                    # route53, cloud-dns, azure-dns
       state-backend/          # s3+dynamodb, gcs, azure-storage
       bifrost-service/        # namespace, quotas, secrets, tópicos por serviço
     envs/
       dev/                    # global-backend, control-plane, stamp/<região>
       staging/
       prod/
   ```

   - Ambientes separados **por diretório e backend, nunca por workspace**; state remoto com criptografia e locking (S3+DynamoDB ou equivalente por cloud); uma conta/projeto por ambiente (`bifrost-dev|staging|prod`);
   - States independentes: `global-backend` ≠ `control-plane` ≠ `stamp/<região>` (evita "big bang applies");
   - Variáveis e tags obrigatórias do golden template Terraform (`environment`, `bounded_context`, `service_name`, `stamp`, `owner`, `cost_center`, `data_classification` + `common_tags`);
   - Outputs padronizados dos módulos: `cluster_name`, `cluster_endpoint`, `kubeconfig`, `region`, `dns_zone`.
   - O módulo `object-storage` (MinIO) do legado é **removido**; buckets de state/backup são recursos nativos de cloud no módulo `state-backend`/`postgres-cnpg` (backup contínuo do CloudNativePG).
   - **Catálogo de módulos — inputs/outputs principais e ordem de aplicação** (a "ordem" referencia as fases de bootstrapping do §6.2; todos os módulos recebem também as variáveis obrigatórias de tags):

   | Módulo | Ordem (fase) | Inputs principais | Outputs principais |
   | :-- | :-- | :-- | :-- |
   | `state-backend` | 0 | `environment`, `region`, `bucket_name`, `lock_table_name` | `state_bucket_arn`, `lock_table_name`, `kms_key_id` |
   | `network` | 1 | `environment`, `region`, `cidr_block`, `az_count` (≥ 3 em prod), `enable_nat` | `vpc_id`, `private_subnet_ids`, `public_subnet_ids`, `nat_gateway_ips` |
   | `k8s-cluster` | 1 | `cluster_name`, `vpc_id`, `subnet_ids`, `k8s_version` (1.29+), `node_pools` (map: tipo/min/max) | `cluster_name`, `cluster_endpoint`, `kubeconfig`, `oidc_issuer_url`, `region` |
   | `dns` | 1 | `zone_name`, `environment`, `delegation_set` | `dns_zone`, `zone_id`, `name_servers` |
   | `pki-svalinn` | 2 | `cluster_endpoint`, `vault_seal_type` (`awskms|gcpckms|azurekeyvault|shamir`), `kms_key_alias` | `vault_addr`, `cluster_issuer_name`, `spire_trust_domain` |
   | `auth-keycloak` | 2 | `cluster_endpoint`, `realm_name`, `hostname`, `db_secret_ref` | `keycloak_url`, `realm_id`, `admin_client_id` |
   | `observability` | 3 | `cluster_endpoint`, `retention_days` (métricas 15d local + Thanos, logs 30d), `alert_receivers` | `prometheus_url`, `grafana_url`, `otlp_endpoint` |
   | `postgres-cnpg` | 6 | `cluster_endpoint`, `instances` (3 em prod), `storage_size`, `backup_bucket`, `sync_replicas` (1 no MGMT) | `rw_service`, `ro_service`, `secret_ref`, `backup_status` |
   | `kafka` | 6 | `cluster_endpoint`, `broker_count` (3 em prod, 1 em dev), `topics` (map do catálogo canônico), `min_insync_replicas` (2 em prod) | `bootstrap_servers`, `topic_names`, `client_cert_secret_ref` |
   | `cache-dragonfly` | 6 | `cluster_endpoint`, `memory_limit`, `default_ttl` (3600s), `auth_secret_ref` | `endpoint`, `auth_secret_ref` |
   | `bifrost-service` | 7 | `service_name`, `bounded_context`, `namespace`, `quotas`, `topics_consumed/produced` (⊂ catálogo canônico), `db_ref`, `cache_ref` | `namespace`, `service_account`, `secret_refs`, `topic_acls` |

   Regra de dependência: um módulo só referencia outputs de módulos de fase igual ou anterior; `apply` fora de ordem falha no `terraform plan` por data source ausente (fail-fast, sem recursos órfãos).
3. **Mini-ADR: Terraform-first vs Crossplane** (decisão consolidada — ver §6).
4. **Ordem de bootstrapping** do Stamp-MGMT (Fases 0–7) e de Stamps regionais via Sindri (ver §6).
5. **Pipeline de CI/CD de IaC**: `fmt` → `validate` → `tflint` → `plan` publicado no PR → `apply` somente via pipeline com plano aprovado (nunca de máquina pessoal em staging/prod).
6. **Perfil dev**: os mesmos módulos aplicáveis com providers apontando para LocalStack/K3D (SPEC-001), validando `plan/validate` sem custo de nuvem.

## 4. Fora de Escopo

- Implementação dos Operators Sindri ("The Forge") e Brokkr ("Mitose") → Fase 3 (`v3/fase-3-control-plane/`); esta spec entrega apenas a fronteira IaC que eles consomem.
- Compositions Crossplane completas (`XStamp`, `XNetwork`, `XStorage`, `XDNSEntry`) → entregues junto ao Sindri na Fase 3; aqui apenas a instalação do Crossplane e a definição da fronteira.
- Hardening e threat model da fundação → **SPEC-004**.
- Templates de código e charts dos serviços → **SPEC-002**.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-002 | Golden template Terraform (convenções de módulos, tags, variáveis, CI) |
| Spec | SPEC-001 (não bloqueante) | Perfil dev/LocalStack para validação local dos módulos |
| Serviço/Infra v2 | Contas cloud por ambiente, GitHub Actions | Execução dos pipelines de `plan/apply` |

## 6. Arquitetura e Design

### 6.1 Mini-ADR — Terraform-first com Crossplane complementar

**Decisão:** Terraform é a ferramenta primária ("Terraform-first") para infraestrutura bruta de nuvem e bootstrap; Crossplane cobre exclusivamente recursos dinâmicos criados pelo Sindri/Brokkr; Helm/ArgoCD cobre apps e addons dentro do K8s. (Consolida `crossplane-vs-terraform-analysis.md`.)

| Camada | Ferramenta | Recursos | Justificativa |
| :-- | :-- | :-- | :-- |
| Infra bruta + bootstrap | **Terraform** | VPC/VNet, EKS/GKE/AKS, IAM/KMS, DNS zones raiz, state backend, LBs de nuvem | `terraform plan` = review humano obrigatório (compliance IAM/KMS); state locking previne race conditions; módulos maduros; resolve o bootstrap problem (Crossplane precisa de um cluster para existir) |
| Recursos dinâmicos | **Crossplane** | XStamp, DNS records por Cell, IAM per-workload, storage por Stamp/Cell | Kubernetes-native (Sindri cria CRDs, não executa `terraform apply` como subprocesso); reconciliação contínua/self-healing; XRDs abstraem multi-cloud |
| Apps e addons | **Helm/ArgoCD** | CloudNativePG Operator, Kafka, Dragonfly, ingress, cert-manager, Prometheus, serviços Bifrost | GitOps com drift detection e rollback; Terraform não gerencia bem lifecycle de Helm releases em clusters ativos |

**Trade-offs aceitos:** Crossplane aplica mudanças ao reconciliar (sem etapa de plan/review) — por isso é proibido para IAM/KMS/state backend; manter duas ferramentas de IaC tem custo cognitivo, mitigado pela fronteira decisória explícita:

```mermaid
flowchart TD
    Start(("Novo recurso de infra")) --> Q1{"Existe antes do K8s?"}
    Q1 -- "Sim (VPC, state backend)" --> TF["Terraform"]
    Q1 -- "Não" --> Q2{"Dinâmico / lifecycle de Cell ou Stamp?"}
    Q2 -- "Sim" --> CP["Crossplane"]
    Q2 -- "Não" --> Q3{"App/addon dentro do K8s?"}
    Q3 -- "Sim" --> GITOPS["Helm / ArgoCD"]
    Q3 -- "Não" --> Q4{"Exige review humano (IAM, KMS)?"}
    Q4 -- "Sim" --> TF
    Q4 -- "Não" --> CP
```

### 6.2 Ordem de bootstrapping

**Stamp-MGMT (primeiro cluster — 100% Terraform + Helm):**

```mermaid
sequenceDiagram
    autonumber
    participant SRE
    participant TF as Terraform (pipeline)
    participant K8s as Stamp-MGMT
    Note over SRE,K8s: Fase 0 — State backend
    SRE->>TF: apply envs/<env>/global-backend
    Note over SRE,K8s: Fase 1 — Infra física
    SRE->>TF: apply envs/<env>/control-plane (VPC + cluster + nodes)
    Note over SRE,K8s: Fase 2 — Segurança base
    SRE->>K8s: cert-manager, Vault (+unseal), Keycloak, SPIRE
    Note over SRE,K8s: Fase 3 — Observabilidade
    SRE->>K8s: prometheus-operator, Thanos, Loki, Tempo, OTel Collector
    Note over SRE,K8s: Fase 4 — Delivery
    SRE->>K8s: ArgoCD, Harbor
    Note over SRE,K8s: Fase 5 — IaC controllers
    SRE->>K8s: Crossplane + providers, Cluster API
    Note over SRE,K8s: Fase 6 — Data layer global
    SRE->>K8s: CloudNativePG Operator (PG Global + Reporting), Kafka Global (KRaft)
    Note over SRE,K8s: Fase 7 — Platform (via ArgoCD)
    SRE->>K8s: sync svalinn, vanir, sindri, heimdall
```

**Stamp regional:** criado pelo Sindri via Crossplane (infra) + CAPI (cluster) + ArgoCD ApplicationSet (addons: CNI, spire-agent, cert-manager, observabilidade, **CloudNativePG por Cell, Dragonfly por Stamp**, brokkr-operator); ao final, heartbeat ao Sindri e registro no Heimdall. Fluxo detalhado na Fase 3.

**Resumo — quem cria o quê:**

| O que | Quem | Ferramenta |
| :-- | :-- | :-- |
| State backend | SRE (pipeline) | Terraform |
| Stamp-MGMT (1º cluster) | SRE (pipeline) | Terraform |
| Addons do Stamp-MGMT | SRE → ArgoCD | Helm + ArgoCD |
| Stamp regional (infra) | Sindri | Crossplane + CAPI |
| Stamp regional (addons) | Sindri → ArgoCD | Helm + ArgoCD |
| Cells dentro do Stamp | Brokkr | K8s API direta |

## 7. Contratos

- **REST:** N/A — IaC não expõe API; o contrato desta spec é a **interface dos módulos Terraform** (variáveis/outputs do catálogo do §3.2) e os CRDs instalados. Assinatura de referência (módulo `bifrost-service`):

  ```hcl
  module "bifrost_service" {
    source              = "../../modules/bifrost-service"
    service_name        = "huginn"            # kebab-case, obrigatório
    bounded_context     = "payments"
    environment         = var.environment      # dev | staging | prod
    stamp               = "br-south-1"
    owner               = "payments-team"
    cost_center         = "cc-payments"
    data_classification = "restricted"
    topics_produced     = ["bifrost.payments.transactions"]   # ⊂ catálogo canônico
    topics_consumed     = ["bifrost.masterdata.changes"]
    db_ref              = module.postgres_cell.rw_service
    cache_ref           = module.dragonfly.endpoint
  }
  # outputs: namespace, service_account, secret_refs, topic_acls
  ```

  Mudança de interface de módulo é breaking change: exige versão SemVer nova do módulo e nota de migração no PR.

- **Eventos Kafka:** nenhum evento é produzido por esta spec; os **tópicos de plataforma são declarados** no módulo `kafka` (nunca criados em runtime — regra herdada da SPEC-002), exclusivamente os canônicos:

  | Tópico | Partições (prod) | Chave | `cleanup.policy` | Retenção (prod) | `min.insync.replicas` |
  | :-- | :-- | :-- | :-- | :-- | :-- |
  | `bifrost.masterdata.changes` | 12 | `merchant_id` | delete | 30 d | 2 |
  | `bifrost.security.certs` | 6 | `device_id` | delete | 30 d | 2 |
  | `bifrost.security.crl` | 1 | `ca_id` | compact | — (compactado) | 2 |
  | `bifrost.security.artifacts` | 3 | `artifact_type` | compact | — (compactado) | 2 |
  | `bifrost.infra.stamps` | 1 | `stamp_id` | delete | 30 d | 2 |
  | `bifrost.infra.cells` | 6 | `cell_id` | delete | 30 d | 2 |
  | `bifrost.payments.transactions` | 24 | `merchant_id` | delete | 7 d (já persistido no Reporting) | 2 |
  | `bifrost.reconciliation` | 12 | `merchant_id` | delete | 30 d | 2 |

  Tópicos adicionais por serviço só via módulo `bifrost-service` e somente se constarem no catálogo canônico da SPEC-002 (o CI rejeita nomes fora da lista — ex.: `bifrost.topology.*`).

- **ISO 8583:** N/A — nenhum componente desta spec fala ISO 8583 (Fase 1).

## 8. Modelo de Dados

N/A como schema de aplicação. A camada de dados provisionada compreende: CRDs `Cluster` do CloudNativePG (PG Global + Reporting no Stamp-MGMT; PG por Cell nos Stamps) com streaming replication (primary + standby síncrono, RPO ≈ 0 no MGMT) e continuous backup; Kafka Global KRaft (3 brokers em prod, `min.insync.replicas=2`); Dragonfly 1 instância por Stamp (v2 §2.2/§2.7).

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- Pipeline `plan` de qualquer stack: < 10 min; provisionamento fim-a-fim do Stamp dev (fases 0–7): < 90 min.
- Destruição limpa (`destroy`) do Stamp dev sem recursos órfãos, validada por job semanal em dev (ciclo completo apply→smoke→destroy→auditoria de recursos remanescentes = 0).
- Detecção de drift: job diário de `plan` em todos os stacks de staging/prod; divergência notificada em < 24 h.
- Qualidade estática: `terraform fmt -check`, `validate` e `tflint` com **0 erros** em 100% dos módulos; 100% dos recursos com as 7 tags obrigatórias.
- Módulos com paridade nas três clouds para as camadas 1–2 (mesmos inputs/outputs do catálogo §3.2); camadas 3–7 são cloud-agnostic (tudo em K8s).
- Disponibilidade do lock de state: perda do lock nunca corrompe o state (locking nativo S3+DynamoDB ou equivalente); timeout de lock configurado em 10 min.

## 10. Segurança

- Segredos jamais em `.tf`/`.tfvars` versionado; variáveis sensíveis com `sensitive = true`; injeção via Vault/External Secrets.
- Buckets de state com versionamento, criptografia e logs de acesso; roles IAM distintas para CI e humanos; toda mudança via PR revisado (auditoria por diff de `plan`).
- IAM/KMS/state backend fora do alcance do Crossplane (mini-ADR §6.1).
- Multi-party approval para applies em prod; ameaças de IaC (CRD injection, roubo de credenciais cloud do Sindri) tratadas na **SPEC-004** (R-06, R-08).

## 11. Observabilidade

- Módulo `observability` provisiona a stack completa (camada 5) e regras mínimas de alerta de infra: node sem CPU/memória, disco quase cheio, targets down, health do control plane.
- Tags Terraform ↔ labels K8s correlacionadas (`Environment`/`bifrost.io/stamp` etc.) para dashboards por serviço/stamp e FinOps.
- Pipelines de IaC emitem métricas de execução (duração de plan/apply, drift detectado) e notificam divergências de state.

## 12. Critérios de Aceite

```gherkin
Cenário: Bootstrap do state backend
  Dado uma conta cloud limpa do ambiente dev
  Quando o pipeline executa apply em envs/dev/global-backend
  Então o bucket de state com versionamento e criptografia e a tabela de locking são criados
  E os demais stacks conseguem inicializar seus backends remotos

Cenário: Stamp dev provisionável fim-a-fim por pipeline
  Dado o state backend provisionado
  Quando o pipeline executa as fases 1 a 7 do bootstrapping em dev
  Então o cluster fica Ready com Vault, Keycloak, observabilidade, ArgoCD, Crossplane e CAPI instalados
  E o CloudNativePG reporta os clusters PG Global e Reporting em Ready
  E o Kafka Global KRaft aceita produção e consumo em um tópico de smoke test
  E nenhum passo manual além das aprovações de plan foi necessário

Cenário: Plan obrigatório em PR
  Dado um PR que altera um módulo Terraform
  Quando o CI executa fmt, validate, tflint e plan
  Então o resultado do plan é publicado no PR para review humano
  E o apply só é liberado pelo pipeline após aprovação do plano

Cenário: Fronteira Terraform vs Crossplane respeitada
  Dado a fundação instalada
  Quando um recurso IAM, KMS ou de state backend é declarado via Crossplane
  Então a policy de admissão (OPA/Gatekeeper) rejeita o manifesto
  E o guia da fronteira decisória aponta o stack Terraform correto

Cenário: Camada de dados sem tecnologias removidas
  Dado os módulos da biblioteca infra/terraform/modules
  Quando o CI inspeciona os módulos e providers
  Então não existem módulos ou recursos de YugabyteDB, RabbitMQ ou MinIO como stack-alvo
  E a camada de dados usa exclusivamente postgres-cnpg, kafka e cache-dragonfly

Cenário: Lock de state impede applies concorrentes
  Dado um apply em andamento no stack envs/dev/control-plane
  Quando um segundo apply é disparado para o mesmo stack
  Então o segundo apply falha imediatamente com erro de lock indicando quem detém o lock
  E o state permanece íntegro após a conclusão do primeiro apply

Cenário: Drift detectado gera notificação
  Dado um recurso alterado manualmente no console da cloud em staging
  Quando o job diário de plan executa
  Então o drift é reportado com o diff do recurso divergente
  E a notificação chega ao canal de SRE em menos de 24 horas após a alteração

Cenário: Apply manual bloqueado em staging/prod
  Dado um operador com credenciais pessoais tentando terraform apply direto em staging
  Quando o backend valida a identidade do caller
  Então o apply é negado (role de escrita do state exclusiva do pipeline de CI)
  E a trilha de auditoria registra a tentativa

Cenário: Apply fora de ordem falha sem criar recursos órfãos
  Dado o stack da fase 6 (camada de dados) aplicado antes da fase 1 (cluster)
  Quando o terraform plan executa
  Então o plan falha por outputs/data sources ausentes do stack anterior
  E nenhum recurso parcial é criado na cloud
```

## 13. Plano de Entrega

| Fatia | Conteúdo | Tamanho | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1** | `state-backend` + `envs/dev` (Fase 0) + pipeline CI de IaC (fmt/validate/tflint/plan publicado no PR/apply via pipeline) | **M** | Conta cloud dev criada; repositório com branch protection | Cenários "Bootstrap do state backend" e "Plan obrigatório em PR" do §12 verdes |
| **S2** | Módulos `network` + `k8s-cluster` + `dns` (AWS primeiro) → Fase 1 | **G** | S1 mesclada; ranges CIDR por ambiente aprovados | Cluster dev `Ready` via pipeline; outputs do catálogo §3.2 publicados; tflint 0 erros |
| **S3** | Segurança e observabilidade (Fases 2–3): `pki-svalinn`, `auth-keycloak`, `observability` via Helm/ArgoCD | **G** | S2 mesclada; seal type do Vault por ambiente decidido (matriz da SPEC-004/GAP-07) | Vault unsealed com KMS em dev; Prometheus/Grafana/OTLP acessíveis; alertas mínimos de infra ativos |
| **S4** | Delivery + IaC controllers (Fases 4–5): ArgoCD, Harbor, Crossplane + providers, CAPI | **M** | S3 mesclada | ArgoCD sincroniza app de exemplo; Crossplane e CAPI instalados sem CRDs de negócio (fronteira Fase 3) |
| **S5** | Camada de dados v2 (Fase 6): `postgres-cnpg`, `kafka` (tópicos canônicos do §7), `cache-dragonfly` + smoke tests | **G** | S4 mesclada; catálogo de tópicos da SPEC-002 aprovado | Cenários "Stamp dev fim-a-fim" e "Camada de dados sem tecnologias removidas" do §12 verdes |
| **S6** | Módulo `bifrost-service` + policies OPA da fronteira + paridade GCP/Azure das camadas 1–2 + ADR formal em `v2/adrs/` | **G** | S5 mesclada | Cenários "Fronteira respeitada", "Lock de state", "Drift" e "Apply manual bloqueado" do §12 verdes; runbook de bootstrapping publicado |

- **DoR global:** SPEC-002 (golden template Terraform) aprovada; contas cloud por ambiente criadas; Terraform 1.6+ e providers pinados.
- **DoD global:** todos os cenários do §12 verdes; Stamp dev provisionado e destruído por pipeline em ciclo completo semanal; runbook publicado; ADR da fronteira registrado em `v2/adrs/`.

## 14. Referências

- Fontes legadas transformadas: [`v1/Bifrost/docs/bifrost-provisioning-plan.md`](../../v1/Bifrost/docs/bifrost-provisioning-plan.md), [`v1/Bifrost/docs/FOUNDATIONAL-ARCHITECTURE.md`](../../v1/Bifrost/docs/FOUNDATIONAL-ARCHITECTURE.md), [`v1/crossplane-vs-terraform-analysis.md`](../../v1/crossplane-vs-terraform-analysis.md)
- Documentos v2 relacionados: [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md), [`v2/services/sindri.md`](../../v2/services/sindri.md), [`v2/services/brokkr.md`](../../v2/services/brokkr.md), [`v2/adrs/decisoes-arquiteturais.md`](../../v2/adrs/decisoes-arquiteturais.md)
