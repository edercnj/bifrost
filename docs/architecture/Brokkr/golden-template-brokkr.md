# 🔨 Bifrost — Golden Template Brokkr (v1.0)
**Tipo:** Infrastructure-Orchestrator-Spec (Golden Template)  
**Domínio:** Infraestrutura Local por Stamp (Provisionamento de UBCs)  
**Responsável:** Bifrost Platform Team — Infra/Core  
**Status:** Draft  
**Fontes:** golden-template-heimdall.md† (estrutura) fileciteturn2file0 + Brokkr.md (conteúdo base) fileciteturn2file1

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico do Brokkr**, o operador local que governa a criação, escala, cura e ciclo de vida das **UBCs (Unified Business Cells)** dentro de cada **Infrastructure Stamp**.

Funciona como:

- Blueprint para evolução futura do Brokkr e seus CRDs;  
- Fonte de verdade para governança, segurança e operação de Stamps;  
- Base para integração com Heimdall, Sindri, Vanir e Huginn;  
- Referência obrigatória para ADRs, CADs e novos Stamps;  
- Modelo para auditar consistência e resiliência em escala horizontal.

Assim como o Heimdall governa o caminho até as UBCs, o Brokkr governa a **existência** dessas UBCs.

---

## 1. Sumário Executivo

O **Brokkr** é o **ferreiro da Bifrost**. Ele constrói, repara e replica **Unidades de Negócio completas**. Não replica pods. Não replica deployments. Ele replica **arquiteturas inteiras** com compute + dados + rede.

Responsabilidades centrais:

- Criar novas UBCs sob demanda (`Mitose`);  
- Proteger o Stamp com políticas rígidas de segurança e limites (Stamp Cap);  
- Garantir convergência entre “estado desejado” e “estado atual” via Operator;  
- Provisionar dados (schemas YugabyteDB), identidade e segredos;  
- Garantir que cada UBC seja funcional e isolada;  
- Publicar novas células para o Heimdall registrar na topologia.

O Brokkr é o guardião local, subordinado ao Sindri (global). Cada Stamp tem o seu Brokkr.

---

## 2. Glossário Ubíquo

| Termo | Definição |
|-------|-----------|
| **UBC (Unified Business Cell)** | Unidade básica de computação e dados da Bifrost. |
| **Mitose** | Processo automatizado de criação de uma nova UBC. |
| **The Forge** | Pipeline atômico de provisionamento completo da UBC. |
| **Stamp** | Cluster físico isolado com compute + dados. |
| **Stamp Cap** | Limite de células suportadas pelo hardware. |
| **Reconciliation Loop** | Ciclo automático que ajusta o cluster ao estado desejado. |
| **Fresh Start** | Nova UBC nasce vazia e absorve nova carga. |
| **Cell Splitting** | UBC específica é dividida logicamente para isolar Tenants ruidosos. |
| **Safety Rails** | Conjunto de proteções anti-exaustão (limitadores). |
| **Brokkr Operator** | Processo Go/K8s responsável pelo ciclo de vida das células. |

---

## 3. Papel do Brokkr no Ecossistema

### 3.1 Bounded Context

**Infrastructure Core — Local Cell Fabrication & Governance**

Responsável por:

- Gerenciar a infraestrutura operacional dentro de cada Stamp;  
- Provisionar UBCs completas através de CRDs declarativas;  
- Tomar decisões baseadas em métricas (autoscaling via Prometheus);  
- Comunicar novas células ao Heimdall;  
- Garantir isolamento, resiliência e governança local.

### 3.2 Interações principais

- **Sindri → Brokkr**  
  Cria o Stamp e suas permissões/escopos.

- **Prometheus → Brokkr**  
  Envia sinais de escala (TPS/CPU thresholds).

- **Brokkr → YugabyteDB**  
  Cria schemas, roles e credenciais.

- **Brokkr → Kubernetes API**  
  Cria Namespaces, Secrets, Deployments e Services.

- **Brokkr → Heimdall**  
  Registra a nova UBC para topologia global.

- **Vanir / Controle Global**  
  Fornece políticas e templates de UBC.

---

## 4. Drivers Arquiteturais

1. **Infra-as-Code declarativa** via CRDs.  
2. **Isolamento de Blast Radius** por Stamp.  
3. **Segurança por design** — apenas Brokkr cria infra.  
4. **Provisionamento atômico** — ou funciona ou reverte.  
5. **Elasticidade controlada** baseada em métricas reais.  
6. **Governança integrada** com Heimdall e Sindri.  
7. **Observabilidade completa** de provisionamento e saúde.

---

## 5. Arquitetura Lógica (Golden Template)

### 5.1 Componentes

| Componente | Tipo | Função |
|------------|------|--------|
| `brokkr-operator` | Operator | Executa reconciliação e cria UBCs. |
| `brokkr-metrics-server` | Service | Expõe métricas para Prometheus. |
| `UnifiedBusinessCell` CRD | Spec | Define o que é uma célula. |
| `CellAutoscaler` CRD | Policy | Define quando criar novas células. |

### 5.2 Modelo de Operação

- Brokkr observa continuamente CRDs (`UBC`, `Autoscaler`);  
- Determina se há divergência entre estado atual e desejado;  
- Executa o pipeline **The Forge** quando necessário;  
- Valida todas as etapas (rede, compute, dados);  
- Publica a nova célula no Heimdall;  
- Entra em cooldown controlado.

---

## 6. Topologia Multi‑UBC dentro de um Stamp

Um Stamp contém:

- N células vivas (`Active`);  
- Células `Draining` sendo retiradas;  
- Zero ou mais células em `Maintenance`;  
- Uma política de autoscaling que determina expansão.

As UBCs crescem horizontalmente como **entidades completas**, permitindo que o Huginn opere com compute isolado e Sidecar próprio.

---

## 7. Fluxos Essenciais

### 7.1 Processo de Mitose (Happy Path)

1. Prometheus detecta saturação.  
2. Brokkr valida Stamp Cap + cooldown + anti-flapping.  
3. Inicia The Forge:  
   - Cria namespace;  
   - Cria schema e usuário no YugabyteDB;  
   - Gera Secrets e Config;  
   - Deploy de Huginn + Sidecar;  
4. Aguarda readiness de pods e serviços;  
5. Registra nova célula no Heimdall;  
6. Entra em cooldown.

### 7.2 Self‑Healing

Se qualquer componente declarado de uma UBC faltar:

- O Reconciliation Loop recria automaticamente.  
- Nenhuma célula entra em “Partial State”.

### 7.3 Cell Splitting (Noisy Neighbor)

- Tenant saturado?  
- Brokkr cria nova UBC.  
- Heimdall atualiza Home Cell do Tenant.  
- Migração lógica sem mover dados.

---

## 8. Padrões de Deployment

### 8.1 Kubernetes / Helm

- `brokkr-operator` em Deployment HA;  
- ServiceAccount com RBAC de cluster admin restrito;  
- Webhooks de validação ativados;  
- Métricas expostas em `/metrics`;  
- Rollouts controlados com PodDisruptionBudget.

### 8.2 Infraestrutura

- Requer acesso seguro ao cluster YugabyteDB;  
- Requer Prometheus dedicado por Stamp;  
- Requer integração com Heimdall gRPC;  
- Requer CRDs versionadas via GitOps.

---

## 9. Observabilidade

### 9.1 Métricas

- `brokkr_reconcile_duration_seconds`  
- `brokkr_provisioning_errors_total`  
- `brokkr_active_ubcs`  
- `brokkr_stamp_saturation_ratio`

### 9.2 Logs

- JSON estruturado;  
- Campos essenciais: `reconcile_id`, `ubc_id`, `reason`, `state`.

---

## 10. Contratos

### 10.1 CRD — UnifiedBusinessCell (UBC)

```yaml
apiVersion: bifrost.io/v1alpha1
kind: UnifiedBusinessCell
metadata:
  name: ubc-01
spec:
  region: sa-east-1
  version: "v2.1.0"
  state: Active
  resources:
    profile: Medium
```

### 10.2 CRD — CellAutoscaler

```yaml
apiVersion: bifrost.io/v1alpha1
kind: CellAutoscaler
metadata:
  name: autoscale-br
spec:
  metrics:
    - type: TPS
      threshold: 300
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60
      maxCellsPerStamp: 50
```

### 10.3 gRPC — Registro no Heimdall

```protobuf
rpc Register_Topology(RegisterTopologyRequest) returns (RegisterTopologyResponse);
```

---

## 11. Matriz de Dependências

| De | Para | Criticidade | Observação |
|----|------|-------------|------------|
| Brokkr | Prometheus | Crítica | Sem métricas, escala é congelada. |
| Brokkr | YugabyteDB | Alta | Sem DB, célula não nasce. |
| Brokkr | K8s API | Crítica | Sem API, operador cego. |
| Brokkr | Heimdall | Média | Sem registro, célula existe mas não recebe tráfego. |

---

## 12. ADRs Relevantes

- ADR-BROKKR-01: Escopo Local por Stamp  
- ADR-BROKKR-02: Operador Kubernetes como padrão  
- ADR-BROKKR-03: Proibição de auto-provisionamento  
- ADR-BROKKR-04: Autoscaling baseado em métricas  
- ADR-BROKKR-05: Provisionamento atômico  
- ADR-BROKKR-06: Fresh Start como padrão  
- ADR-BROKKR-07: Cell Splitting  
- ADR-BROKKR-08: Safety Rails completos  
- ADR-BROKKR-09: Governança via CRDs  
- ADR-BROKKR-10: Fail-Static Mode

---

## 13. Uso do Template

Este Golden Template é obrigatório para criar ou atualizar qualquer documentação do Brokkr, incluindo:

- CADs por versão;  
- ADRs específicos;  
- Templates de autoscaling;  
- Estruturas GitOps;  
- Prompt engineering relacionado a Stamps/UBCs.

Qualquer evolução do Brokkr deve **partir deste template** e atualizar suas seções antes de alterar o sistema.

