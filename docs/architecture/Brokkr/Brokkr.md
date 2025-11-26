---
id: brokkr 
title: Brokkr
type: Service-Spec 
version: 1.0.0 
tech_stack: [ "Go 1.21", "Kubernetes Operator SDK", "Prometheus Client", "K8s Client-go" ] 
domain: Infrastructure-Core
owners: [ "Platform Engineering Team" ] 
status: Draft
---

# 🔨 Brokkr

**Escopo:** Local (Um deploy por Infrastructure Stamp)
**Hierarquia:** Subordinado ao Sindri (Global Provisioner).
**Responsabilidade:** Monitorar a saúde das Células (UBCs), executar a "Mitose" (Scale-Out) e garantir a integridade da infraestrutura (Self-Healing).

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo | Definição |
|---|---|
| **Mitose** | Processo automatizado de criação de uma nova Célula (UBC) a partir de um modelo base. |
| **Reconciliation Loop** | Ciclo infinito onde o Brokkr compara o "Estado Desejado" (Manifestos) com o "Estado Atual" (Cluster). |
| **UBC Template** | O "DNA" da célula. Um conjunto de manifestos K8s (Deployment, Service, ConfigMap) que define uma célula padrão. |
| **Drain Mode** | Estado onde uma Célula para de aceitar novos Merchants para aliviar carga, mas continua processando os existentes. |
| **CRD** | *Custom Resource Definition*. Extensão da API do Kubernetes que permite configurar o comportamento do Brokkr. |
| **Sindri** | Operador Global que instala ("Bootstraps") o Brokkr quando um novo Cluster é criado. |
| **Stamp** | O limite físico onde este Brokkr opera. O Brokkr não enxerga Células de outros Stamps. |

---

## 1. Visão Geral e Filosofia

O **Brokkr** é o "Ferreiro" da plataforma. Enquanto o Huginn processa e o Heimdall roteia, o Brokkr constrói e conserta.

Ele implementa o padrão **Operator Pattern**. Ao invés de termos um "Mestre Global" que dita o tamanho da infraestrutura (o que seria um gargalo e risco único de falha), cada região possui seu próprio Brokkr.

### 1.1 Responsabilidades Chave

1. **Mitose Gerenciada (Scale-Out):** A UBC não tem permissão para criar infraestrutura. O Brokkr escuta sinais de saturação e realiza o "parto" da nova célula de forma segura.
2. **Auto-Healing (Resiliência):** Se um componente de uma célula (ex: Service ou Ingress) for deletado acidentalmente, o Brokkr detecta a divergência no ciclo de reconciliação e recria o recurso imediatamente, garantindo a imutabilidade da infraestrutura.

---

## 2. Arquitetura de Decisão

O Brokkr não toma decisões baseadas em "feeling". Ele utiliza métricas rígidas coletadas via Prometheus e políticas definidas em CRDs.

### 2.1 O Ciclo de Vida da Mitose

>Nota: Ao registrar a nova célula (Passo 5), o Brokkr comunica-se com a API do Heimdall. Esta API é o gateway para o Global Stretched Cluster. O Brokkr deve implementar retries exponenciais, pois durante uma eleição de líder global (falha de região), a API de escrita pode ficar indisponível por 3-5 segundos.

1. **Monitoramento (Watch):** O Brokkr observa o TPS (Transactions Per Second) e uso de CPU/RAM de todas as UBCs ativas na região via métricas do Prometheus.
2. **Gatilho (Threshold):** Regra ex: `UBC-01 > 85% Capacidade` por `30s` (Janela de Estabilização).
3. **Ação (The Forge):** O Brokkr aplica os manifestos K8s para criar a `UBC-02` (Namespace, Pods, Services).
4. **Database Provisioning:** O Brokkr interage com o YugabyteDB para criar um usuário/schema dedicado para a nova célula.
5. **Registro (Discovery):** O Brokkr notifica o **Heimdall** que a `UBC-02` está pronta.
6. **Alívio (Balance):** O Brokkr atualiza o status da `UBC-01` para `Soft-Lock` (não aceita novos Merchants).

```mermaid
graph TD
    subgraph Local_Stamp ["Infrastructure Stamp (Cluster A)"]
        M[Metrics Server] -->|TPS > 300| B(Brokkr Operator)
        U1[UBC-01 - Stressed] -.->|Expose Metrics| M
        
        B -->|1. Check Local Quota| Q{Tem Espaço no Stamp?}
        Q -->|Yes| K[K8s API]
        K -->|2. Spawn Namespace| U2[UBC-02]
        
        %% CORREÇÃO: Aspas adicionadas no texto da seta
        Q -->|"No (Stamp Cheio)"| S_Alert[Alerta de Saturação]
    end
    
    subgraph Global_CP ["🌍 Global Control Plane"]
        S_Alert -->|3. Reporta Capacidade| Sindri["🔥 Sindri"]
        Sindri -->|4. Cria Novo Stamp| New_Stamp[Novo Cluster B]
    end
```

### 3.2 Processo de Provisionamento (The Forge)

Quando o Brokkr decide criar uma célula, ele orquestra um ambiente completo. Este processo deve ser atômico.

1. **Geração de Identidade:**
    - Calcula o próximo ID disponível (ex: UBC-05) consultando o estado do cluster.
    - Cria o Namespace bifrost-ubc-05.
2. **Provisionamento de Dados (Via Yugabyte):**
    - Gera credenciais aleatórias (User/Pass) para o DB.
    - Executa script de Bootstrap no YugabyteDB (criação de tabelas do payment_journal e si_buffer).
    - Armazena as credenciais em um Kubernetes Secret: ubc-05-db-creds.
3. **Deploy Computacional (Stateful):**
    - Aplica os manifestos **StatefulSet** para o Huginn e Sidecar. Isso é mandatório para garantir identidade de rede estável (`huginn-0`) e remontagem automática do PVC (Buffer SiP) em caso de restart.
    - Injeta o Secret do banco nas variáveis de ambiente do Sidecar.
4. **Configuração de Rede:**
    - Cria Services (ClusterIP) e Ingress Rules.
    - Aguarda o Readiness Probe (/livez) retornar 200 OK.
5. **Publicação:**
    - Chama a API do Heimdall para registrar a nova célula como "Available".

## 4. Estratégia de Dados e Rebalanceamento

Ao criar uma nova célula, como os dados são tratados?

### 4.1 Estratégia: Fresh Start (Padrão)

- A nova célula nasce vazia e serve para absorver crescimento orgânico.
- Novos on-boardings de Merchants são direcionados automaticamente para a célula mais vazia (via Heimdall).
- Vantagem: Zero impacto em clientes existentes. Complexidade mínima.

### 4.2 Estratégia: Cell Splitting (Avançado)

Em casos extremos (ex: um único Merchant gigante saturando a UBC-01), o Brokkr pode orquestrar um "Split".

- Brokkr identifica o "Tenant Ofensor" (o que mais consome recursos).
- Brokkr atualiza o metadado no Control Plane: Merchant_X_Home = UBC-02.
- Na próxima atualização de topologia do SDK, o tráfego muda.
- Nota: Como o YugabyteDB é distribuído, os dados não precisam ser migrados fisicamente, apenas o ponto de acesso (Compute) muda.

## 5. Segurança e Limites (Safety Rails)

Para evitar que o "Aprendiz de Feiticeiro" inunde a nuvem de máquinas:

1. **Stamp Cap (Teto do Cluster):** Limite físico de células por Stamp (ex: Max 50 UBCs neste cluster). Se atingido, o Brokkr para de escalar e sinaliza saturação ao Sindri (que criará um novo Stamp).
2. **Cool-down Period:** Após criar uma célula, o Brokkr entra em "resfriamento" por X minutos (ex: 10 min) para evitar criar outra se a métrica não baixar instantaneamente.
3. **Anti-Flapping:** Janela de estabilização de métricas (30s a 60s) para evitar disparos por picos momentâneos de CPU.

## 6. Diagrama de Sequência Detalhado

```mermaid
sequenceDiagram
    autonumber
    participant Prometheus
    participant Brokkr as Brokkr Operator
    participant K8s as K8s API
    participant YB as YugabyteDB
    participant Heimdall as Heimdall Service
    
    loop Monitoring Cycle (10s)
        Brokkr->>Prometheus: Query(sum(rate(http_requests[1m])) by (cell))
        Prometheus-->>Brokkr: UBC-01 = 315 TPS
    end
    
    Note over Brokkr: Threshold (300) Excedido!
    
    rect rgb(240, 248, 255)
        Note over Brokkr: Fase 1: Infraestrutura
        Brokkr->>K8s: Create Namespace(UBC-02)
        Brokkr->>YB: Create User & Schema (ubc_02_user)
        YB-->>Brokkr: Success
        Brokkr->>K8s: Create Secret (db-creds)
        Brokkr->>K8s: Apply Deployment (Huginn + Sidecar)
    end
    
    loop Health Check
        Brokkr->>K8s: Get Pod Status (UBC-02)
        K8s-->>Brokkr: Running / Ready
    end
    
    rect rgb(230, 255, 230)
        Note over Brokkr: Fase 2: Publicação
        Brokkr->>Heimdall: Register_Topology(UBC-02, Region=SA-East)
        Heimdall-->>Brokkr: Ack (Topology Updated)
    end
    
    Note over Brokkr: Sucesso. Aguardando Cooldown.
```

## 7. Dependências

- Prometheus Operator: Fonte de métricas para decisão de escala.
- YugabyteDB Operator: Para gestão de usuários e schemas de banco.
- Service Account (RBAC): O Brokkr precisa de permissão create/patch/delete em namespaces, deployments, services e secrets.

## X. Especificação de CRDs (Configuration Contract)

O comportamento do Brokkr é governado por Custom Resources (CRDs) aplicados no cluster.

### X.1 CellAutoscaler (Policy)

Define quando e como escalar.

```yaml
apiVersion: bifrost.io/v1alpha1
kind: CellAutoscaler
metadata:
  name: regional-policy-br
spec:
  targetRef:
    kind: UnifiedBusinessCell
  metrics:
    - type: TPS
      threshold: 300  # Requisições por segundo
    - type: Resource
      resource: cpu
      targetAverageUtilization: 80
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60
      policies:
      - type: Pods
          value: 1
          periodSeconds: 600 # Max 1 célula a cada 10 min
    maxCellsPerStamp: 50 # Limite físico deste cluster Kubernetes
```

### X.2 UnifiedBusinessCell (State)

Define o estado desejado de uma Célula (usado para Self-Healing).

```yaml
apiVersion: bifrost.io/v1alpha1
kind: UnifiedBusinessCell
metadata:
  name: ubc-01
spec:
  region: sa-east-1
  version: "v2.1.0"
  dbShard: "shard-br-01"
  state: Active # ou Draining, Maintenance
  resources:
    size: "Large" # Mapeia para CPU/RAM requests
```
