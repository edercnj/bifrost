---
id: brokkr-cluster-operator 
title: Brokkr Cluster Operator (Auto-Scaling & Provisioning) 
type: Service-Spec 
version: 1.0.0 
tech_stack: [ "Go", "Kubernetes Operator SDK", "Prometheus", "Terraform" ] 
domain: Infrastructure-Core owners: [ "Platform Engineering Team" ] 
status: Draft
---

# 🔨 Brokkr Cluster Operator

**Tipo**: Kubernetes Operator / Infrastructure Manager

**Escopo:** Regional (Um deploy por Cluster/Região)

**Responsabilidade:** Monitorar a saúde das Células (UBCs) e executar a "Mitose" (Criação de novas Células) quando os limites operacionais são atingidos.

## 1. Visão Geral e Filosofia

O Brokkr é o "Ferreiro" da plataforma. Enquanto o Huginn processa e o Heimdall roteia, o Brokkr constrói.

Ele implementa o padrão Operator Pattern. Ao invés de termos um "Mestre Global" que dita o tamanho da infraestrutura (o que seria um gargalo e risco único de falha), cada região possui seu próprio Brokkr. Ele opera em Loop de Reconciliação, garantindo que a capacidade instalada seja sempre suficiente para a demanda atual.

### 1.1 Princípio da Mitose Gerenciada

A UBC não tem permissão para criar infraestrutura (Security Hazard). Ela apenas sinaliza estresse. O Brokkr, que possui permissões elevadas no Cluster (RBAC), escuta esses sinais e realiza o "parto" da nova célula de forma segura e padronizada.

## 2. Arquitetura de Decisão

O Brokkr não toma decisões baseadas em "feeling". Ele utiliza métricas rígidas coletadas via Prometheus/Metrics Server.

### 2.1 O Ciclo de Vida da Mitose

1. **Monitoramento (Watch)**: O Brokkr observa o TPS (Transactions Per Second) e uso de CPU/RAM de todas as UBCs ativas na região.
2. **Gatilho (Threshold)**: Se UBC-01 > 85% de capacidade por 30s (Janela de Estabilização).
3. **Ação (Provisioning)**: O Brokkr aplica os manifestos K8s para criar a UBC-02.
4. **Registro (Discovery)**: O Brokkr notifica o Heimdall que a UBC-02 está pronta para receber tráfego.
5. **Alívio (Drain/Balance)**: O Brokkr configura a UBC-01 para parar de aceitar novos Merchants (Soft-Lock), forçando o crescimento natural para a nova célula.

```mermaid
graph TD
    subgraph Regional_Cluster
        M[Metrics Server] -->|TPS > 300| B(Brokkr Operator)
        U1[UBC-01 - Stressed] -.->|Expose Metrics| M
        
        B -->|1. Check Quota| Q{Quota OK?}
        Q -->|Yes| K[K8s API]
        K -->|2. Spawn| U2[UBC-02 - New]
        
        B -->|3. Register| H(Heimdall Publisher)
    end
    
    subgraph Global_Control_Plane
        H -->|Update| CDN[CDN Topology]
    end
```

## 3. Especificação Funcional

### 3.1 Regras de Gatilho (Auto-Scaling Policy)

O arquivo de configuração do Brokkr define os limites:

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
          periodSeconds: 300 # Apenas 1 nova célula a cada 5 min (Anti-Flapping)
    maxCellsPerRegion: 50
```

### 3.2 Processo de Provisionamento (The Forge)

Quando o Brokkr decide criar uma célula, ele não apenas "sobe um pod". Ele orquestra um ambiente completo:

1. Geração de Identidade: Cria UBC-{NextID} (Ex: UBC-05).
2. Alocação de Recursos: Define Requests/Limits de CPU e Memória.
3. Configuração de Rede: Cria Services (ClusterIP) e Ingress Rules dedicados.
4. Conexão de Dados: Injeta as credenciais do YugabyteDB (Shard Regional) via Secrets.
5. Warm-up: Aguarda o Health Check /livez retornar 200 OK antes de registrar no Heimdall.

## 4. Estratégia de Dados e Rebalanceamento

Ao criar uma nova célula, como os dados são tratados?

**Estratégia: Fresh Start (Padrão):**

- A nova célula nasce vazia e serve para absorver crescimento orgânico.
- Novos on-boardings de Merchants são direcionados automaticamente para a célula mais vazia (via Heimdall).
- **Vantagem:** Zero impacto em clientes existentes.

**Estratégia: Cell Splitting (Avançado - Opcional):**

Em casos extremos (ex: um único Merchant gigante saturando a UBC-01), o Brokkr pode orquestrar um "Split".

1. Brokkr identifica o "Tenant Ofensor" (o que mais consome).
2. Brokkr atualiza o metadado no Control Plane: Merchant_X_Home = UBC-02.
3. Na próxima atualização de topologia do SDK, o tráfego muda.
4. Nota: Como o YugabyteDB é distribuído, os dados não precisam ser migrados fisicamente, apenas o ponto de acesso (Compute) muda.

## 5. Segurança e Limites (Safety Rails)

Para evitar que o "Aprendiz de Feiticeiro" inunde a nuvem de máquinas e cause prejuízo financeiro:

1. **Region Cap (Teto Regional):** Limite hardcoded de células por região (ex: Max 50). Se atingir, dispara alerta P0 para intervenção humana (SRE).
2. **Cool-down Period:** Após criar uma célula, o Brokkr entra em "resfriamento" por X minutos para evitar criar outra se a métrica não baixar instantaneamente.
3. **Budget Awareness:** (Futuro) Integração com API de Billing da Cloud (AWS/Azure) para parar o scale-up se o budget mensal estiver estourado.

## 6. Diagrama de Sequência Detalhado

```mermaid
  sequenceDiagram
    autonumber
    participant Prometheus
    participant Brokkr as Brokkr Operator
    participant K8s as K8s API
    participant Heimdall as Heimdall Service
    
    loop Monitoring Cycle (10s)
        Brokkr->>Prometheus: Query(sum(rate(http_requests[1m])) by (cell))
        Prometheus-->>Brokkr: UBC-01 = 315 TPS
    end
    
    Note over Brokkr: Threshold (300) Excedido!
    Note over Brokkr: Inicia Protocolo de Mitose
    
    Brokkr->>K8s: Create Namespace/Deploy(UBC-02)
    K8s-->>Brokkr: Created
    
    loop Health Check
        Brokkr->>K8s: Get Pod Status (UBC-02)
        K8s-->>Brokkr: Running / Ready
    end
    
    Note over Brokkr: Célula Ativa. Publicando...
    
    Brokkr->>Heimdall: Register_Topology(UBC-02, Region=SA-East)
    Heimdall-->>Brokkr: Ack (Topology Updated)
    
    Note over Brokkr: Sucesso. Aguardando Cooldown.
```

## 7. Dependências

- **Prometheus Operator:** Para fornecer as métricas de decisão.
- **Service Account (RBAC):** O Brokkr precisa de permissão create/patch em deployments e services no cluster.
- **Heimdall API:** Para registrar a nova célula.
