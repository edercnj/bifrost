# Arquitetura da Feature: YugabyteDB Global Cluster (US-BIF-04)

**Autor:** Agent Architect Bifrost
**Data:** 2025-12-01
**Status:** Draft

---

## 1. Visão Arquitetural

A feature consiste na integração do **YugabyteDB Operator** ao pipeline de provisionamento do **Sindri**. O objetivo é garantir que cada *Infrastructure Stamp* criado pelo Sindri já nasça com um cluster YugabyteDB totalmente operacional, configurado para alta disponibilidade (Multi-AZ) e pronto para receber cargas de trabalho do **Yggdrasil Sidecar**.

O YugabyteDB atuará como a camada de persistência primária (Hot Data) para o Stamp, suportando o modelo de *Event Sourcing* do Bifrost.

### Diagrama de Contexto (Stamp)

```mermaid
graph TB
    subgraph Stamp ["📦 Infrastructure Stamp"]
        style Stamp fill:#f5f5f5,stroke:#333

        Sindri["🔥 Sindri Controller (Global)"] -- "Apply CRD" --> K8sAPI["☸️ K8s API Server"]

        subgraph Compute ["Compute Layer"]
            YB_Operator["⚙️ Yugabyte Operator"]
        end

        subgraph Data ["Data Layer"]
            YB_Master["🧠 YB-Master (3 replicas)"]
            YB_TServer["🐘 YB-TServer (3 replicas)"]
        end

        K8sAPI -- "Reconcile" --> YB_Operator
        YB_Operator -- "Manage" --> YB_Master
        YB_Operator -- "Manage" --> YB_TServer
    end
```

---

## 2. Componentes Envolvidos

| Componente | Responsabilidade | Alteração Necessária |
| :--- | :--- | :--- |
| **Sindri Controller** | Orquestrador do provisionamento. | Adicionar passo no pipeline `The Forge` para instalar o Helm Chart do Yugabyte e aplicar o CRD `YBCluster`. |
| **Yugabyte Operator** | Gerenciamento do ciclo de vida do DB no K8s. | Deploy via Helm Chart no namespace `bifrost-data`. |
| **StorageClass** | Provisão de discos rápidos. | Garantir existência de StorageClass `fast-nvme` (ou equivalente cloud-specific) com IOPS garantidos. |
| **Crossplane** | Infraestrutura Cloud. | (Pré-requisito) Garantir que as Subnets do Stamp estejam em 3 AZs distintas. |

---

## 3. Topologia e Configuração

O cluster será configurado com **Replication Factor (RF) = 3**, distribuído em 3 Zonas de Disponibilidade (AZs) dentro da região do Stamp.

### Configuração do CRD `YBCluster` (Draft)

```yaml
apiVersion: yugabyte.com/v1alpha1
kind: YBCluster
metadata:
  name: bifrost-db
  namespace: bifrost-data
spec:
  replicationFactor: 3
  master:
    replicas: 3
    storage:
      count: 1
      size: 10Gi
      storageClassName: standard-rwo # Alterar para gp3/io2 em prod
  tserver:
    replicas: 3
    storage:
      count: 2 # Data + WAL
      size: 100Gi
      storageClassName: fast-nvme # Crítico para performance
    resources:
      requests:
        cpu: 2
        memory: 4Gi
      limits:
        cpu: 4
        memory: 8Gi
  tls:
    enabled: true
```

---

## 4. Contratos e Interfaces

### 4.1 Interfaces de Conexão (Internas)
O cluster expõe serviços Kubernetes para consumo pelos *Yggdrasil Sidecars*:

*   **YSQL Service:** `yb-tserver-service.bifrost-data.svc.cluster.local:5433` (PostgreSQL-compatible)
*   **YCQL Service:** `yb-tserver-service.bifrost-data.svc.cluster.local:9042` (Cassandra-compatible - *Não utilizado inicialmente*)
*   **Master UI:** `yb-master-ui.bifrost-data.svc.cluster.local:7000`

### 4.2 Gestão de Segredos
As credenciais de superusuário (`yugabyte`) serão geradas automaticamente e armazenadas em um Kubernetes Secret, sincronizado posteriormente com o Vault pelo `ExternalSecrets` (se aplicável) ou gerenciado diretamente pelo Operator.

*   **Secret Name:** `yugabyte-tls-cert` (Certificados mTLS)
*   **Secret Name:** `yugabyte-auth` (Credenciais YSQL)

---

## 5. Riscos e Trade-offs

| Risco | Impacto | Mitigação |
| :--- | :--- | :--- |
| **Performance de I/O** | Latência alta no disco causa *Leader Leases* instáveis e *flapping* de liderança Raft. | Uso mandatório de SSDs NVMe locais (Instance Store) ou EBS io2/gp3 de alta performance. Monitoramento de latência de disco. |
| **Custo de Infraestrutura** | 3 nós dedicados de banco por Stamp aumentam o custo base. | Aceitável para garantir isolamento e performance. Para dev, usar RF=1. |
| **Complexidade Operacional** | Gerenciar estado (StatefulSet) no K8s é complexo (upgrades, backups). | Uso do Yugabyte Operator certificado e estratégia de *Stamp Rotation* (Blue/Green) para grandes upgrades, evitando upgrades in-place arriscados. |

---

## 6. Plano de Execução (Steps)

1.  **Infrastructure as Code (Helm):** Criar chart `yb-bifrost` encapsulando o `yugabyte-operator` e as configurações padrão (CRDs).
2.  **Sindri Integration:** Atualizar o código do Sindri (`pkg/provisioner`) para incluir a instalação deste chart após o cluster K8s estar `Ready`.
3.  **Validation:** Testes de *Chaos Engineering* (matar um pod TServer) para validar failover automático.
