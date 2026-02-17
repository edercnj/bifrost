# BRK-000: Fundação Brokkr (Local Forge)

**Epic Type:** Foundation / Platform Core
**Versão:** 3.0.0
**Status:** Draft
**Autor:** Platform Engineering Team
**Data de Criação:** 2026-02-17
**Escopo:** Infrastructure Stamp Orchestration

---

## 1. Objetivo Executivo

Implementar o **Brokkr**, o operador local do Bifrost que gerencia o ciclo de vida completo das Cells dentro de um Infrastructure Stamp. O Brokkr é responsável pela orquestração autônoma de unidades de computação (Huginn instances) baseada em métricas de demanda, garantindo elasticidade sem intervenção humana.

Este Epic fornece a fundação para que cada Stamp seja capaz de escalar horizontalmente suas Cells através do processo de **Mitose** (clonagem de infraestrutura), sempre dentro de limites de segurança.

---

## 2. Contexto Técnico

### Posição na Arquitetura

```
Global Plane (Sindri — Operador Global)
        ↓
    Creates & Manages
        ↓
Infrastructure Stamps (Kubernetes Clusters)
        ↓
    Each Stamp has ONE Brokkr
        ↓
Brokkr — Gerencia Cells
        ├── Cell 1 (Huginn + Yggdrasil + DB User)
        ├── Cell 2 (Huginn + Yggdrasil + DB User)
        └── Cell N (Huginn + Yggdrasil + DB User)
```

### Pilares Arquiteturais

| Pilar | Descrição | Implementação |
|-------|-----------|---------------|
| **Soberania Local** | Cada Stamp é autônomo. Brokkr não depende de conectividade com Sindri para curar ou escalar cells locais. | SPOF mitigation: Brokkr continua operando em modo degradado se Sindri fica offline. |
| **Operação Declarativa** | O estado desejado é definido em CRDs. Brokkr reconcilia realidade com manifesto. | Go Operator SDK + Kubernetes API + Reconciliation Loop |
| **Segurança por Design** | Nenhuma Cell pode se auto-replicar. Criação de infraestrutura é privilégio exclusivo do Brokkr. | The Forge (broker-forge) é o único componente que executa DDL. |
| **Blast Radius Limitado** | Falha em um Stamp não afeta globalidade. Falha em uma Cell não afeta outras Cells do mesmo Stamp. | Namespace isolation + Network Policies + RBAC |

---

## 3. Escopo das Stories

Este Epic agrupa **6 Stories** que cobrem a fundação completa do Brokkr:

| Story | Descrição | Responsável | Dependência |
|-------|-----------|------------|-------------|
| **STORY-001** | **Operator CRDs (Cell, CellSet)** — Definição de recursos customizados, reconciliador, finalizer com timeout | Platform Team | Nenhuma |
| **STORY-002** | **The Forge (Provisioning Pipeline)** — Pipeline atômico de provisionamento com rollback transacional | Platform Team | STORY-001 |
| **STORY-003** | **Cell Splitting (Mitose)** — Fluxo completo de divisão de cell com migração de dados | Platform Team | STORY-001, STORY-002 |
| **STORY-004** | **Metrics Server** — Coleta e exposição de métricas de operação do Brokkr (Prometheus) | Platform Team | STORY-001 |
| **STORY-005** | **Sindri Integration** — Integração com operador global (eventos, image signing Sigstore) | Platform Team | STORY-001, STORY-002 |
| **STORY-006** | **Observabilidade** — Traces, logs estruturados e SLIs/SLOs para operação do Brokkr | Platform Team | STORY-001, STORY-004 |

---

## 4. Requisitos Globais

### Requisitos Funcionais

| ID | Requisito | Critério de Aceitação |
|----|-----------|----------------------|
| **FR-BRK-01** | O Brokkr DEVE gerenciar o ciclo de vida de Cells (Create, Update, Delete, Monitor) | Cells criam/deletam em resposta a mudanças de CRD dentro de 30s |
| **FR-BRK-02** | O Brokkr DEVE detectar saturação e iniciar Mitose automaticamente | Quando TPS atinge threshold, nova Cell é criada em < 2 minutos |
| **FR-BRK-03** | O Brokkr DEVE manter número de Cells dentro de limites de capacidade (Stamp Cap) | Nunca excede maxCells definido em CellAutoscaler |
| **FR-BRK-04** | O Brokkr DEVE respeitar Cool-down Period para evitar oscilações | Espera X segundos antes de nova Mitose após última |
| **FR-BRK-05** | O Brokkr DEVE ser idempotente (aplicar CRD múltiplas vezes = mesmo resultado) | Replicação é safe |
| **FR-BRK-06** | O Brokkr DEVE perseverar na presença de falhas transientes | Retry automático com backoff exponencial |

### Requisitos Não-Funcionais

| ID | Requisito | Target |
|----|-----------|--------|
| **NFR-BRK-01** | **Autonomy** | Brokkr opera sem conectividade com Sindri por até 24h |
| **NFR-BRK-02** | **Latência de Reconciliação** | Mudança em CRD → reflexo em Stamp em máximo 30 segundos |
| **NFR-BRK-03** | **Latência de Mitose** | Detecção de saturação → Cell pronta para tráfego em < 2 minutos |
| **NFR-BRK-04** | **Availability** | Brokkr pod crash → recuperação automática em < 5 segundos |
| **NFR-BRK-05** | **Observabilidade** | 100% das operações rastreáveis via OpenTelemetry (Traces, Metrics, Logs) |
| **NFR-BRK-06** | **Memory Footprint** | Brokkr pod < 256MB RSS em cluster com 100 Cells |

---

## 5. Regras de Negócio (BRK Rules)

### RULE-BRK-01: Finalizer Obrigatório com Timeout

**Descrição:** Todo Cell CRD DEVE ter um finalizer que garanta limpeza ordeira (graceful shutdown) antes de deletar o recurso.

```
CellDeletion Request
    ↓
Brokkr detecta deletion (DeletionTimestamp != null)
    ↓
Se finalizer "brokkr.bifrost.io/cell-cleanup" NÃO está presente:
    → Adiciona finalizer
    → Volta para reconciliação
    ↓
Se finalizer ESTÁ presente:
    → Inicia drainagem de tráfego (5-minute timeout)
    → Aguarda que conexões TCP existentes se fechem
    → Se timeout expira:
        → Force-kills remaining connections
        → Prossegue com deletação
    → Remove finalizer (permite K8s deletar o recurso)
```

**Implementação:** Go code no reconciliador com `FinalizerName` = `"brokkr.bifrost.io/cell-cleanup"`.

---

### RULE-BRK-02: Provisionamento Atômico com Rollback

**Descrição:** Toda operação de provisionamento de Cell (Namespace, DB User, Secrets, Deployments) DEVE ser totalmente atômica. Se qualquer etapa falha, TUDO é desfeito.

**Etapas Transacionais:**
1. Criar Namespace
2. Criar DB User no YugabyteDB
3. Criar PVC para dados
4. Criar Secrets (DB credentials)
5. Criar ConfigMap (Cell configuration)
6. Criar Deployment (Huginn)
7. Criar Service + Endpoints

**Rollback Automático:** Se qualquer etapa falha, deletar todos os recursos criados em ordem reversa.

---

### RULE-BRK-03: Mitose Não Causa Downtime

**Descrição:** O processo de Cell Splitting (Mitose) NUNCA resulta em downtime para Cells existentes. Fluxo:

```
1. Validação (capacidade disponível, permissões)
2. Clonagem de Template (não afeta Cell original)
3. Sincronização de Dados (cópia completa)
4. Warm-up (nova Cell aquece cache)
5. Registro em Heimdall (nova Cell visível para roteamento)
6. Período de transição (ambas Cells ativas, tráfego distribuído)
7. Monitoramento (confirma health da nova Cell)
```

Durante TODO este fluxo, a Cell original continua recebendo e processando mensagens normalmente.

---

### RULE-BRK-04: Imagens Assinadas via Sigstore

**Descrição:** TODOS os container images usados pelo Brokkr (Huginn, Yggdrasil, Connector) DEVEM ser assinados via Cosign/Sigstore antes de serem deployados.

- **Sign:** Pipeline CI assina imagem com chave privada do Bifrost
- **Verify:** Brokkr valida assinatura usando chave pública (JWKS publicada)
- **Revoke:** Se imagem comprometida, CRL é atualizada e Brokkr recusa nova aplicação

---

## 6. Temas Transversais

### Observabilidade
- Brokkr expõe métricas em `/metrics` (Prometheus-compatible)
- Todos os eventos de reconciliação → OpenTelemetry Traces
- Logs estruturados (JSON) para cada operação significativa

### Segurança
- RBAC: Brokkr service account tem permissões MÍNIMAS (create/update/delete Cells, read Secrets)
- Network Policies: Brokkr only speaks to: Kubernetes API, YugabyteDB, Heimdall
- Audit: Todas as mudanças de CRD são auditadas (quem pediu, quando, por quê)

### Resiliência
- Retry automático com exponential backoff
- Circuit breaker para serviços externos (YugabyteDB, Heimdall)
- Leader election se múltiplas instâncias Brokkr (HA mode — futuro)

---

## 7. Critérios de Sucesso do Epic

Este Epic é considerado **COMPLETO** quando:

- [ ] STORY-001: CRDs Cell e CellAutoscaler definidas e testadas
- [ ] STORY-002: The Forge provisiona Cell end-to-end com rollback
- [ ] STORY-003: Mitose divide Cell sem downtime
- [ ] STORY-004: Métricas Brokkr expostas e dashboards existem
- [ ] STORY-005: Brokkr integra com Sindri (pull/push de estado)
- [ ] STORY-006: Traces, logs, SLIs/SLOs implementados
- [ ] Smoke tests passando (BRK-smoke-test.sh)
- [ ] Deploy em staging Kubernetes validado
- [ ] Documentation completa (API, runbook, troubleshooting)

---

## 8. Referências Externas

| Ref | Descrição |
|-----|-----------|
| **ARCHITECTURE-OVERVIEW.md** | Visão geral de Brokkr e posição na Bifrost Chain |
| **ADR-OPS-001** | Decisão: Brokkr como Operator (vs. StatefulSet controller) |
| **ADR-OPS-002** | Decisão: The Forge como pipeline atômico |
| **ADR-OPS-003** | Decisão: Cell CRD design (spec/status) |
| **ADR-OPS-004** | Decisão: CellAutoscaler e Cool-down Period |
| **EPIC-001** | Visão global do Bifrost Chain |

---

**Próximas Ações:**
→ Detalhar STORY-001 (CRD definitions)
→ Preparar skeleton de Go code (operator/reconciler)
→ Setup de ambiente de desenvolvimento (Kind, local YugabyteDB)
