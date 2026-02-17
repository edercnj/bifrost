# ADR-BIF-001: Arquitetura Celular como Modelo de Isolamento

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Equipe de Arquitetura Bifrost
**Deciders:** Equipe de Arquitetura Bifrost, Lideranças Técnicas

---

## Contexto

O Bifrost é uma plataforma global de _Payments-as-Infrastructure_ que processa transações financeiras em múltiplos mercados, para múltiplos merchants (tenants), com requisitos rigorosos de disponibilidade, isolamento e conformidade regulatória.

A arquitetura original considerava várias abordagens para isolamento de tenants:
1. **Namespaces do Kubernetes por tenant** — simples, mas sem isolamento forte de recursos físicos
2. **Cluster dedicado por tenant** — isolamento máximo, mas overhead operacional insustentável em escala
3. **Arquitectura Celular** — balanço entre isolamento, escalabilidade e custo operacional

A decisão de adotar **Arquitetura Celular** (Cells como unidades de negócio autonômicas) não foi documentada formalmente. Este ADR formaliza essa decisão, explicando o raciocínio arquitetural, as consequências e as alternativas consideradas.

### Drivers Arquiteturais

- **Isolamento de Falhas (Blast Radius):** Uma transação com mau comportamento ou uma regra de negócio errada não deve afetar todos os tenants da plataforma.
- **Escalabilidade Independente:** Merchants com tráfego desproporcional (Black Friday, "vizinhos barulhentos") devem poder escalar sem afetar vizinhos.
- **Conformidade de Dados:** Leis como LGPD e GDPR exigem que dados de clientes permaneçam em regiões específicas — o Bifrost precisa garantir localização física de dados.
- **Redução de Complexidade Operacional:** Falhass regionais não devem exigir intervenção global imediata; cada região deve ser semi-autônoma.

---

## Decisão

O **Bifrost adota Arquitetura Celular como modelo primário de isolamento**, onde:

### 1. Cell — Unidade Mínima de Isolamento

Uma **Cell** é uma unidade de compute + data que:
- Contém o orquestrador de transações (**Huginn**), proxy de dados (**Yggdrasil Sidecar**) e conectores ISO 8583
- Processa um subconjunto controlado de merchants/terminais
- Possui isolamento de falhas rígido: se uma Cell cai, apenas os tenants dentro dela são afetados
- Roda como um **namespace Kubernetes** separado (`bifrost-cell-01`, `bifrost-cell-02`, etc.)
- Acessa dados via um **shard do YugabyteDB** (ou tabelas particionadas no mesmo cluster, com isolamento via RBAC)

**Propósito:** Reduzir o raio de impacto (blast radius) de qualquer falha ou comportamento anômalo a um grupo controlado de tenants, não a toda a plataforma.

### 2. Stamp — Unidade Física de Infraestrutura

Um **Stamp** é um cluster Kubernetes regional que hospeda múltiplas Cells:
- Localiza-se em uma região geográfica específica (ex: `sa-east-1` para Brasil)
- Contém:
  - 1 Cluster Kubernetes
  - 1 Instância YugabyteDB (SQL distribuído para dados regionais quentes)
  - 1 Cache L2 (Dragonfly)
  - Múltiplas Cells (potencialmente 50+)
  - Ingress Controller, observabilidade local, agentes de segurança
- É gerenciado pelo **Brokkr** (operador local que escala Cells automaticamente)

**Propósito:** Materializar isolamento físico entre regiões, permitir conformidade de dados por região, e ser a unidade de operação independente.

### 3. Region — Domínio de Conformidade Regulatória

Uma **Region** é um agrupamento de Stamps em uma unidade geográfica/regulatória:
- Exemplo: América Latina (BR-South, BR-Southeast, MX)
- Todos os Stamps em uma Region compartilham as mesmas políticas de conformidade
- Podem haver múltiplos Stamps por Region para redundância e escalabilidade

**Propósito:** Garantir conformidade com leis de residência de dados (LGPD = dados BR no Brasil, etc.).

### 4. Fluxo de Isolamento em 3 Camadas

```
┌─────────────────────────────────────────────────────────────┐
│                  Region (Conformidade)                       │
│                    ex: América Latina                        │
│                                                               │
│  ┌──────────────────────────┐  ┌──────────────────────────┐  │
│  │   Stamp (Infraestrutura) │  │   Stamp (Infraestrutura) │  │
│  │      BR-South            │  │    BR-Southeast          │  │
│  │                          │  │                          │  │
│  │ ┌──────────┐ ┌────────┐ │  │ ┌──────────┐ ┌────────┐ │  │
│  │ │ Cell-01  │ │ Cell-02│ │  │ │ Cell-03  │ │ Cell-04│ │  │
│  │ │(Huginn)  │ │(Huginn)│ │  │ │(Huginn)  │ │(Huginn)│ │  │
│  │ └──────────┘ └────────┘ │  │ └──────────┘ └────────┘ │  │
│  │                          │  │                          │  │
│  │   YugabyteDB (Regional)  │  │   YugabyteDB (Regional)  │  │
│  └──────────────────────────┘  └──────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
```

### 5. Decisões Derivadas

#### 5.1 Roteamento de Tenants → Cells

Cada tenant (Merchant) tem uma **Home Cell** determinada por:
- Localização geográfica do merchant (LGPD: dados BR → Stamp BR)
- Capacidade disponível na Cell (algoritmo de placement do Vanir)
- Preferências de latência (Bring Compute to Data)

O **Vanir** (Master Data Hub) mantém o mapeamento `Merchant → Home Cell` de forma centralizada no Stamp‑MGMT (Control Plane Global).

#### 5.2 Failover e Redundância

Se a Home Cell falha:
- O SDK (Muninn) falha automaticamente para uma **Spare Cell** no mesmo Stamp (se disponível)
- O mecanismo de **Blind Reversal** permite estornar transações sem consultar o banco da Cell original
- Dados quentes permanecem "pinados" à Home Cell; Spare Cells podem acessar via XCluster (replicação de dados)

#### 5.3 Escala Autônoma (Mitose)

O **Brokkr** (Operador Local) monitora métricas por Cell (TPS, CPU):
- Quando uma Cell atinge threshold (ex: 300 TPS), Brokkr cria nova Cell automaticamente
- Nenhuma comunicação necessária com o Control Plane Global para decisão local de escala
- Apenas notifica ao Heimdall (descoberta) quando nova Cell está ready

#### 5.4 Data Residency via Geo-Partitioning

- Dados de um merchant permanecem no Stamp onde foi atribuído (Home Stamp)
- Master Data (Vanir) reside apenas no Stamp‑MGMT (global) e replica para Stamps regionais via RabbitMQ
- Cada Cell acessa apenas dados do seu shard/partition, aplicado via RBAC no YugabyteDB

---

## Consequências

### Positivas

1. **Isolamento de Falhas Forte**
   - Uma Cell em mau estado (memory leak, bug em regra) não derruba o Stamp inteiro
   - Impacto máximo: tenants naquela Cell recebem `503 Service Unavailable`; demais Stamps operam normalmente
   - SLA de 99.95% atingível mesmo com bugs ocasionais em uma Cell

2. **Escalabilidade Elástica e Independente**
   - Escala de Cell é automática (Brokkr + Prometheus) sem sincronização com Control Plane Global
   - "Vizinhos barulhentos" (tenants com tráfego anômalo) podem ser realocados para nova Cell sem afetar vizinhos
   - Suporta crescimento explosivo em um merchant sem comprometer outros

3. **Conformidade de Dados Nativa**
   - LGPD (Brasil), GDPR (Europa), etc. são implementados naturalmente via Geo-Partitioning
   - Dados de um merchant nunca cruzam bordas regionais sem consentimento explícito
   - Simplifica auditoria e compliance

4. **Operação Descentralizada**
   - Cada Stamp é semi-autônomo; Brokkr toma decisões locais sem aguardar Control Plane
   - Falha do Stamp‑MGMT não paralisa o processamento regional (apenas impedem escala ou onboarding)
   - Reduz latência de decisão de autoscale de minutos para segundos

5. **Prototipagem de Novos Tenants Facilitada**
   - Novo tenant = nova Cell vazia (fresh start) → zero risco de contaminação cruzada
   - Políticas de isolamento são aplicadas no nível de infraestrutura, não em software (defense in depth)

6. **Cloud-Agnostic e Reprodutível**
   - Cada Cell é idêntica (mesmo template Kubernetes)
   - Células podem migrar entre clouds/regiões conservando SLA
   - Disaster Recovery é mais simples: recriar Cell a partir de estado no Yggdrasil Ledger

### Negativas

1. **Overhead Operacional**
   - Cada Cell adiciona complexidade: namespaces, RBAC, secrets, service discovery
   - Provisionar 50 Cells em um Stamp = 50x mais recursos K8s a monitorar
   - Brokkr deve ser altamente confiável; bugs no operador podem criar Cells instáveis

2. **Duplicação de Dados (Partial)**
   - Master Data é replicado para cada Stamp (RabbitMQ) — overhead de armazenamento
   - Cada Cell cache L1 dados de seus merchants — potencial inconsistência de cache
   - Replicação eventual (segundos) vs. consistência forte (milissegundos) — trade-off deliberado

3. **Complexidade de Migração de Tenants**
   - Mover um merchant de Cell-A para Cell-B requer orquestração (mudança de Home Cell em Vanir + notificação via Heimdall)
   - Transações em voo podem perder contexto durante migração (mitigado por Blind Reversal, mas ainda complexo)

4. **Resource Hunger em Escala**
   - 100 Cells × 2 pods Huginn × 256Mi RAM = 51GB apenas em app layer
   - Prometheus e observabilidade escaláveis localmente é obrigatório (senão observabilidade vira SPOF)

---

## Riscos Residuais

1. **Degradação de Stamp-MGMT**
   - Se o Control Plane Global (Stamp‑MGMT) falhar, Stamps regionais continuam processando
   - Mas não conseguem escalar novas Cells, onboard novos tenants, ou rotacionar certificados
   - **Mitigação:** HA múltipla de Stamp‑MGMT (replicação xCluster), disaster recovery planejado

2. **Cascata de Falhas em Brokkr**
   - Um bug crítico no Brokkr poderia deletar Cells ou criar loops de recriação
   - **Mitigação:** Testes de chaos engineering, rate limiting em ações do operador, auditoria via Kubernetes Events

3. **Hotspots de Dados Não Previstos**
   - Se um merchant cresce explosivamente (Black Friday), sua Cell pode saturar
   - Cell Splitting (Brokkr cria nova Cell + Vanir realoca tenants) leva tempo
   - **Mitigação:** Políticas de rate limiting por tenant, previsão de capacidade com ML, testes de carga regulares

---

## Alternativas Consideradas

### Alternativa 1: Namespace-per-Tenant

**Proposta:** Cada tenant tem um namespace isolado, rodando seu próprio orquestrador (Huginn), Sidecar, etc.

**Prós:**
- Isolamento muito forte a nível de Kubernetes
- Fácil de provisionar (apenas um manifesto Kustomize por tenant)
- Escalabilidade horizontal trivial

**Contras:**
- Overhead de recursos imenso: centenas de microsserviços em um cluster
- Compartilhamento de YugabyteDB regional entre tenants = complexidade de RBAC não trivial
- Não resolve problema de "vizinhos barulhentos" (um tenant consome toda a quota de CPU do Stamp)
- Conformidade de dados ainda exigiria geo-partitioning complexa no aplicativo
- **Rejeitado:** Melhor servir aos múltiplos tenants de forma mais densa e controlada

### Alternativa 2: Cluster-per-Tenant (Full Isolation)

**Proposta:** Cada tenant tem seu próprio Stamp (Kubernetes + PostgreSQL + tudo).

**Prós:**
- Isolamento absoluto de falhas (falha de um tenant = impacto zero em outros)
- LGPD/GDPR triviais (dados de um tenant = um cluster inteiro)
- Upgrades independentes (cada Stamp em versão diferente)

**Contras:**
- Custo operacional proibitivo: 1000 tenants = 1000 clusters
- Overhead de networking massivo (comunicação inter-cluster para roteamento global)
- Não há economia de escala em infraestrutura
- Onboarding de novo tenant leva horas/dias (criar cluster do zero)
- **Rejeitado:** Impraticável para Payments-as-Infrastructure em escala global

### Alternativa 3: Shared-Nothing Puro (Sem Cells)

**Proposta:** Todos os tenants em um "super-Stamp" global, com isolamento apenas via Kubernetes RBAC e quota.

**Prós:**
- Simplicidade: uma única região global, deploy uma vez
- Economia de escala extrema

**Contras:**
- **Violação de LGPD/GDPR:** dados BR armazenados em cluster global violariam conformidade
- Não há isolamento real de falhas: um tenant bugado afeta *todos*
- Escalabilidade ilimitada é mito: YugabyteDB single-region tem limites de TPS
- Vizinhos barulhentos saturam recursos compartilhados
- **Rejeitado:** Não viável para requirements de conformidade e resiliência

---

## Decisões Relacionadas

Este ADR habilita (depende de) as seguintes decisões arquiteturais:

| ADR | Título | Impacto Neste ADR |
|-----|--------|-------------------|
| ADR-BIF-003 | Everything on Kubernetes (Stamps + Stamp‑MGMT) | Infraestrutura base para hostear Cells |
| ADR-BIF-004 | Topologia Física em Stamps | Define fronteira entre Stamp e Cell |
| ADR-BIF-010 | Arquitetura Locality-Aware (Geo-Partitioning) | Implementa data residency dentro de Cells |
| ADR-BIF-011 | Survival Units + Cell Splitting | Herda conceito de Cell deste ADR |
| ADR-OPS-001 | Brokkr Operator (Mitose de Cells) | Orquestração automática de Cells |
| ADR-OPS-003 | CRD `Cell` | Modelo de dados de Cell em Kubernetes |

---

## Validação e Métricas de Sucesso

### Métricas Técnicas

- **Blast Radius:** Falha de uma Cell → impacto máximo em 2% de tenants
- **MTTR (Mean Time To Recovery):** < 5 minutos (Brokkr recreia Cell)
- **Escalabilidade:** Suportar 1000+ Cells em um Stamp sem degradação
- **Data Consistency:** Eventual (segundos) via RabbitMQ; forte (ms) intra-Cell

### Validação Arquitetural

1. ✅ Cada Cell é Survival Unit: roda offline (SiP) sem dependência de Control Plane Global
2. ✅ Isolamento de falhas: um bug na Cell-01 não crasheia Cell-02
3. ✅ Geo-Partitioning: dados de merchant sempre na Home Cell (região)
4. ✅ Escalabilidade independente: nova Cell criada em < 2 min sem sincronização com Control Plane

---

## Referências

- **Bifrost ARCHITECTURE-OVERVIEW.md** — Visão geral de Células, Stamps, Regions
- **Brokkr.md** — Operador local que gerencia Cells (Mitose)
- **Yggdrasil.md** — Data Mesh responsável por topologia e sharding
- **Vanir.md** — Master Data e Placement (Merchant → Cell mapping)
- **Huginn.md** — Orquestrador stateless que roda em cada Cell
- **ADR-BIF-003, ADR-BIF-004, ADR-BIF-010, ADR-BIF-011** — Decisões relacionadas
