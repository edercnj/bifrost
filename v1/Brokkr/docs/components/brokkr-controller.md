---
id: brokkr-controller
title: Brokkr Controller (Manager)
type: Component-Architecture
version: 3.0.0
compatibility: ["brokkr-v3.0"]
tech_stack: ["Go 1.22", "controller-runtime", "Kubebuilder"]
domain: Infrastructure-Operator
owners: ["Bifrost Platform Team"]
status: Final
---

# Brokkr Controller (Manager)

**Brokkr Controller** é o binário de execução que se conecta ao Kubernetes API
Server, observa Recursos Customizados (CRs) e invoca o motor `Brokkr Core` para
dirigir o estado do cluster.

## 1. Arquitetura Interna

### 1.1 Lógica do Controller Manager

O gerenciador executa múltiplos controladores em paralelo:

1. **CellController**: Gerencia recursos `Cell`.
2. **StampController**: Gerencia configurações em nível de cluster via
   `StampConfig`.
3. **MigrationController**: Lida com jobs `CellMigration`.

### 1.2 Lógica do Loop de Reconciliação

A função `Reconcile` é idempotente e acionada por nível (level-triggered).

```mermaid
flowchart TD
    Start(Evento) --> FetchCR{Busca CR}
    FetchCR -- Não Encontrado --> End
    FetchCR -- Encontrado --> CheckDeletion{Marcado p/ Deletar?}

    CheckDeletion -- Sim --> RunFinalizer[Executa Lógica Finalizer]
    RunFinalizer --> RemoveFinalizer[Remove Finalizer]
    RemoveFinalizer --> End

    CheckDeletion -- Não --> AddFinalizer{Tem Finalizer?}
    AddFinalizer -- Não --> AppendFinalizer

    AddFinalizer -- Sim --> CalcState["Calcula Estado Desejado (Core)"]
    CalcState --> Apply["Aplica Manifestos (Server-Side Apply)"]
    Apply --> CheckHealth[Verifica Prontidão Pod]
    CheckHealth --> UpdateStatus[Atualiza Status CR]
    UpdateStatus --> End
```

---

## 2. Especificações CRD (OpenAPI v3)

### 2.1 Cell CRD

A unidade atômica de provisionamento.

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: Cell
metadata:
  name: cell-merchant-123
spec:
  tenant: "merchant-123"
  version: "3.0.0"
  tier: "Gold" # Afeta recursos/isolamento

  resources:
    replicas: 3
    components:
      huginn:
        cpu: "1000m"
        memory: "2Gi"
      sidecar:
        cpu: "500m"
        memory: "1Gi"

  network:
    allowEgress: ["stripe-api", "visa-network"]

status:
  phase: "Running" # Provisioning, Running, Failed, Terminating
  observedGeneration: 12
  conditions:
    - type: Ready
      status: "True"
  endpoints:
    grpc: "cell-123.bifrost.svc:50051"
```

### 2.2 StampConfig CRD

Configuração Singleton para o Stamp inteiro.

```yaml
apiVersion: brokkr.bifrost.io/v1
kind: StampConfig
metadata:
  name: default
spec:
  region: "us-east-1"
  environment: "production"
  defaultImages:
    huginn: "ecr/huginn"
    sidecar: "ecr/sidecar"
```

---

## 3. Lógica Avançada

### 3.1 Finalizers (`cell.brokkr.bifrost.io/finalizer`)

Garante limpeza limpa antes que o K8s delete o objeto.

1. **Drenar Tráfego**: Atualiza Gateway VirtualService para parar de rotear
   tráfego.
2. **Arquivar Dados**: Dispara backup de dados locais (se houver) para S3.
3. **Remover Monitoramento**: Deleta targets do Prometheus.
4. **Permitir Deleção**: Remove string do finalizer.

### 3.2 Server-Side Apply (SSA)

O Brokkr usa Gerenciamento de Campo para coexistir com outras ferramentas (como
HPA). Ele reclama propriedade apenas de campos especificados no CRD, permitindo
que o HPA modifique `replicas` sem que o Brokkr sobrescreva infinitamente.

---

## 4. Configuração

| Variável                    | Tipo | Padrão | Descrição                   |
| :-------------------------- | :--- | :----- | :-------------------------- |
| `ENABLE_LEADER_ELECTION`    | Bool | `true` | Requerido para HA           |
| `MAX_CONCURRENT_RECONCILES` | Int  | `5`    | Threads paralelas de worker |
| `WEBHOOK_PORT`              | Port | `9443` | Porta Validador/Mutator     |

---

## 5. Confiabilidade

### 5.1 Rate Limiting

- **ItemExponentialFailureRateLimiter**:
  - BaseDelay: 5ms
  - MaxDelay: 1000s
  - Previne sobrecarga da API durante crash loops.
