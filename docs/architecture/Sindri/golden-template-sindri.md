# 🪄 Bifrost — Golden Template Sindri (v1.0)

**Tipo:** Control-Plane-Spec (Golden Template)  
**Domínio:** Infrastructure Orchestration & Stamp Lifecycle  
**Responsável:** Platform Engineering — Infra & Core Systems  
**Status:** Draft (Baseado em Sindri 2.2 — Audit Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico do Sindri**, o orquestrador global de infraestrutura do Bifrost.

Ele serve como:

- Blueprint para **evoluções** do Sindri;
- Referência para **Crossplane, CAPI, Terraform e Observabilidade** do ciclo de vida físico dos Stamps;
- Base unificada para **IaC → K8s** na criação de novos ambientes;
- Padrão de governança para expansão, rotação e gestão de capacidade multi-região.

Em termos práticos:

- Quando você estiver **criando um Stamp novo**, é este template que define como o Sindri deve agir.
- Quando você estiver **evoluindo o Sindri**, esta é a estrutura documental a seguir.

---

## 1. Sumário Executivo

**Sindri** é o **Global Infrastructure Provisioner** do Bifrost — o componente responsável por **forjar, rotacionar e destruir Stamps completos** (Cluster K8s + Rede + Dados) em múltiplas regiões.

Ele garante:

- **Provisionamento determinístico** e padronizado dos Stamps;
- **Scaling físico regional** baseado em capacidade agregada dos Brokkrs;
- **Rotação segura (Blue/Green)** de clusters Kubernetes;
- **Governança global de custos, limites e política regional**;
- **Agregação de métricas (via Thanos)** para decisões de expansão;
- **Consistência forte no estado do provisionamento** (YugabyteDB Global + Lease).

### 1.1 Visão de alto nível

O Sindri, no MVP ampliado, é composto por:

- **sindri-controller** (Go): loop global de capacidade + pipelines de provisionamento;
- **Crossplane**: criação declarativa de VPC, Subnets, NAT, etc.;
- **Cluster API (CAPI)**: criação/atualização de clusters K8s;
- **YugabyteDB Global**: Leader election & metadata;
- **State Store** (S3-like): estado IaC + logs;
- **Brokkr** como bootstrap de cada Stamp.

Em versões futuras:

- Auto-balancer baseado em custo por UBC;
- Otimização multi-cloud com placement físico preditivo;
- Regras dinâmicas de expansão atreladas ao Vanir.

---

## 2. Glossário Ubíquo (Mini Versão)

| Termo                 | Definição                                                    |
| --------------------- | ------------------------------------------------------------ |
| **Stamp**             | Unidade física completa: 1 Cluster K8s + 1 Cluster YB + VPC. |
| **Stamp Rotation**    | Atualização Blue/Green de um Stamp.                          |
| **Regional Capacity** | Soma da capacidade dos Stamps da região.                     |
| **Bootstrap**         | Etapa em que o Brokkr e apps base são instalados.            |
| **Leader Election**   | Mecanismo distribuído para evitar split-brain.               |
| **Genesis Stamp**     | Primeiro Stamp criado manualmente para bootstrap do sistema. |

---

## 3. Papel do Sindri no Ecossistema Bifrost

### 3.1 Bounded Context

Sindri pertence ao domínio:  
**Infrastructure Orchestration Plane**

E sua responsabilidade é:

- Criar, atualizar e destruir Stamps;
- Gerenciar capacidade regional;
- Garantir isolamento físico e saúde da infraestrutura;
- Fornecer sinais de expansão para Vanir, Yggdrasil e Heimdall;
- Executar rotação de clusters com segurança.

### 3.2 Interações principais

- **Brokkr** recebe o cluster bootstrapado e cria UBCs.
- **Heimdall** é atualizado com novos Ingresses dos Stamps.
- **Vanir** lê capacidade para decisões de placement.
- **Yggdrasil** consome topologia física consolidada.
- **Thanos** fornece agregação de métricas regionais.

---

## 4. Drivers Arquiteturais

1. **Infraestrutura Declarativa & Determinística**
2. **Elasticidade Multi-Region** (Clusters físicos ilimitados)
3. **Isolamento de Blast Radius via Stamp**
4. **Blue/Green para Upgrades de Cluster K8s**
5. **Consistência Forte para decisões de Provisionamento**
6. **Observabilidade Global agregada (Thanos)**
7. **Governança de custos e limites regionais**

---

## 5. Arquitetura Lógica (Golden Template)

### 5.1 Componentes

| Componente         | Tipo          | Tecnologia    | Papel                                                 |
| ------------------ | ------------- | ------------- | ----------------------------------------------------- |
| sindri-controller  | Service       | Go 1.22       | Loop global, decide capacidade e aciona pipeline.     |
| sindri-api         | Service       | Go 1.22       | API administrativa para políticas e comandos manuais. |
| crossplane         | Operator      | K8s           | Cria rede, VPC, subnets, NAT etc.                     |
| cluster-api (CAPI) | Operator      | K8s           | Cria e atualiza clusters Kubernetes.                  |
| sindri-state-store | Storage       | S3-compatible | Estado IaC (Crossplane/Terraform) e logs.             |
| yugabyte-global    | Database      | YB 2.20       | Leader election + metadata de Stamp.                  |
| thanos-querier     | Observability | Thanos 0.35+  | Métricas agregadas regionais e globais.               |

### 5.2 Container Model

- `sindri-controller` → decisões e criação de clusters.
- `sindri-api` → política e operações manuais.
- `crossplane` + `cluster-api` → execução declarativa de cloud.
- `configmap` → políticas regionais (threshold, sizing, limites).
- `ExternalSecrets` → credenciais de cloud provider.
- Workloads **sem sidecars funcionais**, apenas sidecars de métricas/tracing quando necessário.

---

## 6. Topologia Multi-Stamp e Provisionamento

### 6.1 Regra Geral de Expansão

```text
1. A capacidade regional agregada é medida a partir das métricas dos Brokkrs e Stamps.
2. Quando o uso ultrapassa o scaleUpThreshold (ex.: 80%), Sindri sinaliza criação de um novo Stamp.
3. O tamanho do Stamp (S/M/L) é decidido via InfrastructurePolicy regional.
4. O pipeline de provisionamento cria Rede + Cluster + Banco + Base Apps.
5. Após o bootstrap, o novo Stamp é registrado no Heimdall e passa a receber UBCs.
```

### 6.2 Composição do Stamp

| Camada    | Descrição                                                                 |
| --------- | ------------------------------------------------------------------------- |
| Rede      | VPC dedicada, Subnets públicas/privadas, NAT, Security Groups/NSGs.       |
| Compute   | Cluster Kubernetes gerenciado (EKS/AKS/GKE) com Node Pools autoscaláveis. |
| Banco     | Cluster YugabyteDB dedicado, rodando dentro ou ao lado do K8s.            |
| Base Apps | Brokkr, Ingress Controller, SPIRE, Fluentd, Prometheus Stack local.       |

---

## 7. Fluxos Essenciais (Golden Template)

### 7.1 Criação de Stamp

1. Métricas globais indicam que **RegionalCapacityUsage > scaleUpThreshold**.
2. `sindri-controller` consulta `InfrastructurePolicy` da região.
3. Sindri aciona **Crossplane** para criação de VPC/Subnets/NAT.
4. Sindri aciona **Cluster API** para criar um novo cluster K8s.
5. Instala o **Yugabyte Operator** e aplica o `YBCluster` do Stamp.
6. Executa **Bootstrap**: instala Brokkr, Ingress, Prometheus, SPIRE, etc.
7. Registra o novo Stamp no Heimdall e atualiza o estado em `yugabyte-global`.
8. Expõe capacidade extra para o Vanir/Yggdrasil via topologia.

### 7.2 Rotação de Stamp (Blue/Green)

1. Uma nova versão de cluster K8s é requerida (upgrade de versão, patch crítico etc.).
2. Sindri cria um **Stamp Novo (Green)** com a nova versão de K8s.
3. O Stamp Antigo (Blue) é colocado em **Drain Mode** via comando do Sindri para o Brokkr.
4. UBCs são recriadas/migradas para o Stamp Novo.
5. Quando o Stamp Antigo fica vazio (0 UBCs), Sindri aciona destruição via Cloud Provider.
6. Topologia é atualizada e os consumidores são reconfigurados automaticamente.

### 7.3 Failover do Líder Global

1. `sindri-controller` da região líder perde o lease em `yugabyte-global`.
2. Uma instância em outra região detecta a expiração do lease (TTL).
3. Esta instância adquire o lease e se torna o novo líder global.
4. As decisões de provisionamento voltam a ser processadas, sem impacto nas transações já existentes.

---

## 8. Padrões de Deployment

### 8.1 Terraform / Crossplane

- **Módulos recomendados**:

  - `modules/crossplane-aws-network`
  - `modules/capi-eks`
  - `modules/yugabyte-operator`
  - `modules/observability-stack`
  - `modules/sindri-control-plane`

- **Tags mínimas de governança**:
  - `Project=Bifrost`
  - `BoundedContext=Infrastructure-Orchestration`
  - `Service=Sindri`
  - `StampType=ControlPlane|WorkloadPlane`

### 8.2 Kubernetes / Helm

- Deployments com **PSA restricted** e PodSecurityContexts bem definidos.
- Uso de `ConfigMap` para **InfrastructurePolicy defaults** e feature flags.
- `ExternalSecret` para credenciais de cloud provider, acesso a S3, etc.
- `ServiceMonitor` e `PrometheusRule` para expor as métricas de Sindri para o Thanos.

---

## 9. Observabilidade

### 9.1 Métricas obrigatórias

- `sindri_stamp_provisioning_seconds`
  - Histogram — tempo total de criação do Stamp (Infra + Dados + Bootstrap).
- `sindri_cloud_api_errors_total`
  - Counter — falhas em chamadas de API de cloud (por provedor/região).
- `sindri_global_capacity_usage_ratio`
  - Gauge — ocupação regional/ global (0–1).
- `sindri_stamp_health_status`
  - Gauge — status de saúde de cada Stamp (0=down, 1=up).
- `sindri_leader_is_active`
  - Gauge — identifica se a instância atual é líder (1) ou seguidor (0).

### 9.2 Logs

Campos mínimos em todos os eventos relevantes:

- `component=sindri-controller|sindri-api`
- `event=provisioning|rotation|capacity_evaluation|failover`
- `stamp_id` (quando aplicável)
- `region` (região do evento)
- `provider` (aws|azure|gcp)
- `trace_id` (para correlação distribuída)

### 9.3 Tracing

- OpenTelemetry habilitado nos componentes de controle.
- Span por fase de provisionamento (Infra, Dados, Bootstrap).
- Atributos padrão:
  - `sindri.phase=infra|data|bootstrap|rotation`
  - `sindri.stamp_id=<id>`
  - `cloud.region=<region>`
  - `cloud.provider=<provider>`

---

## 10. Contratos (Simplificados)

### 10.1 CRD: InfrastructurePolicy

Define as regras de capacidade e comportamento do Sindri em uma região.

Campos essenciais:

- `region` — identificador da região física (ex.: `aws-sa-east-1`).
- `stampTemplate` — tamanho padrão do Stamp (`stamp-size-s|m|l`).
- `scaling.minStamps` — mínimo de Stamps ativos na região.
- `scaling.maxStamps` — máximo de Stamps permitidos (governança de custo).
- `scaling.scaleUpThreshold` — percentual de uso para acionar expansão.
- `maintenance.window` — janela de manutenção para rotações planejadas.
- `maintenance.strategy` — estratégia de atualização (`BlueGreen` por padrão).

### 10.2 CRD: StampStatus (Read-Only)

Reflete a saúde e a capacidade atual da frota.

Campos essenciais:

- `status.totalStamps`
- `status.totalCapacity` (em UBCs)
- `status.usedCapacity` (em UBCs e %)
- `status.health[stamp-id]` com:
  - versão de K8s
  - status (`Healthy`, `Provisioning`, `Draining`, `Degraded`)
  - carimbo de data/hora da última atualização

### 10.3 API Administrativa (sindri-api)

- `POST /v1/stamps/rotate`
  - Solicita rotação de um Stamp ou de todos os Stamps de uma região.
- `POST /v1/stamps/scale`
  - Aciona explicitamente criação de Stamp adicional, respeitando políticas.
- `GET /v1/regions/{region}/capacity`
  - Retorna métricas agregadas de capacidade para consumo por Vanir/Yggdrasil.

---

## 11. Matriz de Dependências

| De     | Para            | Tipo          | Observação                                             |
| ------ | --------------- | ------------- | ------------------------------------------------------ |
| Sindri | Cloud Provider  | Runtime       | Necessário para criar/atualizar/destruir Stamps.       |
| Sindri | Brokkr          | Lógico        | Bootstrap de workload e gerenciamento de UBCs.         |
| Sindri | Thanos          | Observability | Métricas agregadas usadas para decisões de capacidade. |
| Sindri | Yugabyte Global | Consenso      | Leader election e persistência leve de metadados.      |
| Sindri | Heimdall        | Topologia     | Atualização de ingressos e endpoints dos Stamps.       |

Impactos de falha e mitigação (resumo):

- Falha de Cloud Provider → autoscale indisponível, clusters existentes continuam.
- Falha de Thanos → Sindri entra em modo **Fail-Static** (não expande nem destrói Stamps até voltar a ver métricas).
- Falha de Yugabyte Global → nova eleição de líder não ocorre; líder atual continua operando até falhar.
- Falha de Heimdall → Stamps existem, mas descoberta e roteamento podem degradar.

---

## 12. ADRs Relevantes (Sindri)

- **ADR-SINDRI-01**: Global Orchestrator
- **ADR-SINDRI-02**: Infrastructure Stamp como unidade atômica
- **ADR-SINDRI-03**: Stack Declarativa (Crossplane + CAPI + Thanos)
- **ADR-SINDRI-04**: Auto-Scaling Global baseado em capacidade agregada
- **ADR-SINDRI-05**: Provisioning Pipeline em 3 fases (Infra, Dados, Bootstrap)
- **ADR-SINDRI-06**: Stamp Rotation com estratégia Blue/Green
- **ADR-SINDRI-07**: Governança & Sizing (T-Shirt Sizing e Budget Cap)
- **ADR-SINDRI-08**: HA & Leader Election com Yugabyte Global
- **ADR-SINDRI-09**: CRDs de Contrato (InfrastructurePolicy & StampStatus)
- **ADR-BIFROST-24**: Estratégia de Provisionamento de Identidade (Global vs Local)

---

## 13. Uso do Template

Este Golden Template do Sindri é a referência para:

- Criar documentação de novas versões do Sindri;
- Desenhar e validar fluxos de provisão e rotação de Stamps;
- Construir e revisar módulos de IaC (Terraform / Crossplane) e Helm Charts;
- Elaborar prompts de IA que precisem compreender o papel do Sindri no ecossistema;
- Garantir consistência entre Sindri, Vanir, Yggdrasil, Heimdall e Brokkr em qualquer novo ambiente ou região.
