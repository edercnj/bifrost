# Arquitetura — US-BIF-02 Kubernetes Stamp

## 1. Objetivo e Escopo

- Provisionar um **Infrastructure Stamp** completo para cargas de trabalho Bifrost usando um cluster **EKS 1.29.x** alinhado ao `ADR-BIFROST-07 (Everything on Kubernetes)`.
- Acoplar o cluster a uma VPC pré-existente (US-BIF-01), permitindo expansão horizontal controlada por Stamp.
- Garantir **alta disponibilidade multi-AZ** (control plane + node groups) e mix de **Spot (stateless)** / **On-Demand (stateful)** nodes.
- Instalar automaticamente os addons obrigatórios (`aws-vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver`), assegurando rede, storage e DNS operacionais no Day-0.
- Expor um blueprint repetível (Terraform Module `k8s_stamp`) usado pelo Sindri para criar, rotacionar e drenar Stamps.

_Out-of-scope imediato:_ Provisionamento do cluster YugabyteDB e bootstrap de aplicativos base (tratado em US-BIF-04 e US-SIN-03).

## 2. Componentes e Contratos

| Componente | Tipo | Responsabilidade | Entradas | Saídas |
| --- | --- | --- | --- | --- |
| `infra/terraform/modules/network` | Terraform Module | VPC multi-AZ com subnets públicas/privadas e TGW | CIDRs, tags, ambiente | `vpc_id`, `public_subnet_ids`, `private_subnet_ids` |
| `infra/terraform/modules/k8s_stamp` | Terraform Module | Cluster EKS + node groups + addons + IAM | `vpc_id`, `cluster_subnet_ids`, `node_subnet_ids`, versão K8s, perfis de nodes | `cluster_name`, endpoint, CA, nomes dos node groups, status dos addons |
| `aws_eks_cluster` | AWS Managed Control Plane | Plano de controle HA (3 AZs) da AWS | Subnets, SGs, IAM Role | API Server + OIDC Provider para IRSA |
| `aws_eks_node_group.stateless` | Managed Node Group (Spot) | Capacidade para workloads stateless/edge (ex. Huginn gateways) | Subnets privadas, `capacity_type=SPOT`, labels `workload=stateless` | ASG com instâncias diversificadas (m6i.large/m7g.large, etc.) |
| `aws_eks_node_group.stateful` | Managed Node Group (On-Demand) | Capacidade para componentes críticos/stateful (Prometheus, yb-operator, brokers) | Subnets privadas, `capacity_type=ON_DEMAND`, labels `workload=stateful` | ASG com instâncias m6i.xlarge + volumes EBS de 200 GB |
| `aws_eks_addon.*` | AWS Addons | Instalação gerenciada de `vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver` | Nome do addon, versão mínima | Componentes atualizados e suportados pela AWS |
| `aws_iam_openid_connect_provider` | IAM OIDC | Habilita IRSA para addons (EBS CSI) | Issuer do cluster | IdP federado para service accounts |
| `aws_iam_role.ebs_csi` | IAM Role | Permitir que o EBS CSI driver gerencie volumes | OIDC Provider, política `AmazonEBSCSIDriverPolicy` | `service_account_role_arn` para addon |

## 3. Pipeline de Provisionamento do Stamp

1. **Sindri** identifica necessidade de novo Stamp (metrificado pelo Brokkr / ADR-SINDRI-04) e chama o blueprint Terraform.
2. O módulo `network` já disponibiliza VPC + subnets privadas distribuídas em pelo menos duas AZs.
3. O módulo `k8s_stamp`:
   1. Anexa o control plane exclusivamente às subnets privadas da VPC (sem IGW), mantendo o endpoint exposto apenas internamente.
   2. Cria Security Groups dedicados (cluster ↔ nodes) com tráfego restrito (mTLS gerenciado pelos serviços Bifrost).
   3. Cria IAM Roles (`AmazonEKSClusterPolicy`, `AmazonEKSVPCResourceController`) para o control plane e (`AmazonEKSWorkerNodePolicy`, `AmazonEC2ContainerRegistryReadOnly`, `AmazonEKS_CNI_Policy`) para os nodes.
   4. Provisiona o cluster EKS 1.29 com logs (`api`, `audit`, `authenticator`) publicados no CloudWatch Log Group padronizado.
   5. Instancia dois Managed Node Groups:
      - **Stateless (Spot):** m6i.large, mínimo 3 nós, espalhados em múltiplas AZs, rótulo `workload=stateless`, `capacity_type=SPOT`.
      - **Stateful (On-Demand):** m6i.xlarge, discos EBS de 200 GB, mínimo 2 nós, `workload=stateful`, `capacity_type=ON_DEMAND`.
   6. Publica o OIDC Provider e IAM Role para o addon `aws-ebs-csi-driver`, garantindo provisionamento dinâmico de volumes.
   7. Habilita addons (`aws-vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver`) com `resolve_conflicts=OVERWRITE`, garantindo baseline suportado.
4. Uma vez `ACTIVE`, o Sindri registra o novo Stamp no Heimdall/Vanir e dispara o bootstrap do Brokkr (US-SIN-03).

## 4. Segurança, Resiliência e Compliance

- **Isolamento:** Cluster e nodes usam SGs exclusivos; apenas tráfego interno (443/10250) é permitido. Saída egress completa auditável.
- **IAM Least Privilege:** Papéis separados por função (control plane, nodes, CSI). Todas as políticas usam ARNs gerenciados pela AWS para reduzir drift.
- **KMS Regional:** Cada Stamp cria uma KMS Key dedicada (por região) e criptografa Secrets/etc. do cluster, cumprindo requisitos de proteção de dados sensíveis.
- **IRSA:** Addon EBS CSI usa role federada + condição `system:serviceaccount:kube-system:ebs-csi-controller-sa`, prevenindo uso fora do namespace.
- **Multi-AZ:** Tanto o control plane quanto os node groups se espalham automaticamente pelas subnets privadas, garantindo tolerância a falha de AZ.
- **Logging:** Logs críticos (`api`, `audit`, `authenticator`) enviados ao CloudWatch para integração com o runbook de segurança (US-BIF-07 dependerá deste canal).
- **Policies K8s:** Baseia-se em admission controllers do Brokkr + OPA (futuro) para obrigar `workload=stateful` a usar nodos On-Demand.
- **Compliance:** Segue ADRs `ADR-BIFROST-07`, `ADR-SINDRI-02`, `ADR-SINDRI-05`. Deploys exigem approval multi-party e integração com Sindri Audit Trail.

## 5. Observabilidade e Operação

- **Métricas Base:** Cluster exporta métricas via AWS/CloudWatch; nodes expõem `node_exporter` (instalado pelo bootstrap Brokkr) para Prometheus local.
- **Capacity Signals:** Labels dos node groups alimentam o cálculo de `Stamp Cap` (Brokkr) e `Regional Capacity` (Sindri), mantendo visibilidade de slots livres.
- **Health Checks:** Addons monitorados via OTel Collector (instalado posteriormente), mas o módulo já habilita `eks:DescribeCluster` alarms.
- **Runbook LocalStack:** EKS não é suportado em LocalStack. O `enable_k8s_stamp` flag no ambiente `infra/terraform/envs/dev` evita criação não suportada, exigindo AWS real para apply/plan.

## 6. Riscos e Próximos Passos

- **LocalStack Limitation:** Não é possível validar EKS localmente; CI deve usar contas AWS de laboratório ou `terraform plan` com `-target` apenas para validação sintática.
- **Cost Burndown:** Node groups On-Demand impactam OPEX; integrar com `StampProfile` (US-SIN-05) para ajustar tamanhos automaticamente.
- **Addon Drift:** Habilitar monitoramento para versões de addon; upgrade automático pode divergir entre regiões. Futuro: pin versions via variables.
- **Data Plane Completo:** Próximas features (US-BIF-04, US-BIF-07) dependem do mesmo Stamp — manter compatibilidade (CIDRs, security groups) documentada.
