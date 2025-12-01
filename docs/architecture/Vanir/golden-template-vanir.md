# 🪄 Bifrost — Golden Template Vanir (v1.0)

**Tipo:** Control-Plane-Spec (Golden Template)  
**Domínio:** Master Data & Placement Plane  
**Responsável:** Bifrost Data Team  
**Status:** Draft (Baseado em Vanir v3 — Audit Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico de arquitetura do Vanir** dentro do ecossistema Bifrost.

Ele serve como:

- Referência para **implementações e evoluções** do Vanir;  
- Fonte de verdade para **outros documentos** relacionados a Stamps, Placement, Master Data e Topologia;  
- Base para **IaC (Terraform)**, **K8s (Helm)** e **observabilidade** aplicados ao Vanir;  
- Guia para decisões futuras de catalogação, roteamento global e reconstrução da topologia multi-stamp.

> Em termos práticos:  
> - Quando você estiver **criando um novo ambiente / stamp / região**, este template define como o Vanir deve existir.  
> - Quando você estiver **documentando uma nova versão**, este é o formato a seguir.

---

## 1. Sumário Executivo

**Vanir** é o **Master Data Hub & Placement Engine** do Bifrost.  
Ele determina **“quem vive onde”** no universo multi-stamp, definindo o **Home Stamp** e mantendo a consistência global dos dados de configuração.

Ele garante:

- **Catálogo único** de Merchants, Terminals e Produtos;  
- **Placement determinístico** de entidades para Home Stamp;  
- Publicação de **eventos de topologia e catálogo**;  
- Base para o roteamento do **Huginn**, projeções do **Heimdall** e direitos de replicação do **Sindri**;  
- Compatibilidade com o **Yggdrasil**, que consome decisões de placement.

### 1.1 Visão de alto nível

No MVP, o Vanir é composto por:

- **API Admin/Backoffice** (GraphQL ou REST) para cadastro;  
- **Placement Engine** determinístico / rule-based;  
- **Master Data Store** (YugabyteDB 2.20.x, isolamento forte);  
- **CDC/Event Publisher** para replicação para os Stamps;  
- **Topology Feed** consumido por Yggdrasil, Heimdall, Sindri;

Em fases futuras, Vanir incorpora:

- **Placement Engine probabilístico**;  
- **Rules DSL** versionado;  
- **Auto-balancer inteligente** com sinais do Sindri;  
- **Conciliação distribuída** via Core Node (quando Yggdrasil Core Node existir).

---

## 2. Glossário Ubíquo (Mini Versão)

| Termo               | Definição resumida |
|--------------------|--------------------|
| **Master Data** | Dados cadastrais de baixa mutação (Merchant, Terminais, Chaves de Configuração). |
| **Home Stamp** | Stamp principal ao qual uma entidade pertence. |
| **Replica Stamp** | Stamp opcional com réplicas para leitura e failover. |
| **Placement Rule** | Regra que define como escolher um Home Stamp. |
| **Catalog Event** | Evento emitido pelo Vanir quando Master Data é criado/alterado. |
| **Topology Event** | Evento que distribui informações de Stamp e placement para todo o ecossistema. |
| **Placement Engine** | Motor determinístico que decide Home/Replica Stamp. |

---

## 3. Papel do Vanir no Ecossistema Bifrost

### 3.1 Bounded Context

Vanir pertence ao domínio:  
**Master-Data & Placement Plane**

E sua responsabilidade é:

- Centralizar cadastros críticos;  
- Determinar Home Stamp e regras de replicação;  
- Publicar topologia global;  
- Alimentar sistemas consumidores (Huginn, Heimdall, Sindri, Yggdrasil).

### 3.2 Interações principais

- **Heimdall** recebe topologia para montar mapas.  
- **Huginn** usa Home Stamp para roteamento de pagamento.  
- **Yggdrasil** usa decisões de placement como insumo.  
- **Sindri** valida capacidade de Stamps e ativa replicação.  
- **Backoffice** cria e atualiza Master Data.

---

## 4. Drivers Arquiteturais

1. **Master Data Centralizado**  
2. **Placement Determinístico e Transparente**  
3. **Consistência Forte (SERIALIZABLE)**  
4. **Event-Driven Replication (Catalog + Topology)**  
5. **Multi-Stamp Awareness**  
6. **Zero Trust nos Canais de Administração**  
7. **Auditoria e Versionamento de Mudanças**

---

## 5. Arquitetura Lógica (Golden Template)

### 5.1 Componentes

| Componente          | Tipo | Tecnologia | Papel |
|--------------------|------|-----------|-------|
| vanir-api          | Serviço | Go | API Admin + Publicação de Eventos |
| placement-engine   | Lib interna | Go | Escolhe Home/Replica Stamp |
| vanir-worker-cdc   | Worker | Go | Propaga atualizações (Catalog/Topology) |
| master-data-store  | Database | Yugabyte 2.20 | Persistência de Master Data |
| rules-registry     | Config/Store | Tabela/arquivo versionado | DSL/Regras de Placement |
| vanir-operator     | K8s Operator | Go/K8s | Reconciliador entre intenção e estado dos Stamps |

### 5.2 Container Model

- `vanir-api` → leitura/escrita de Master Data  
- `vanir-worker-cdc` → escuta mudanças e publica eventos  
- `configmap` → regras e feature flags  
- `ExternalSecrets` → credenciais do banco  
- Workload sem sidecar

---

## 6. Topologia Multi-Stamp e Placement

### 6.1 Regras de Placement

```text
1. Merchant → Home Stamp baseado na região do negócio.
2. Terminal → Home Stamp do Merchant.
3. Produtos/Chaves → Herdam Home Stamp do Merchant.
4. Re-homing permitido via API administrativa.
5. Replica Stamp opcional.
```

### 6.2 Tiering de Dados

| Tier | Dado | Estratégia |
|------|------|------------|
| Tier 0 | Master Data | Replicado entre Stamps prioritários. |
| Tier 1 | Placement Rules | Persistência centralizada. |
| Tier 2 | Histórico | Replicação eventual. |

---

## 7. Fluxos Essenciais (Golden Template)

### 7.1 Onboarding

1. Backoffice → Vanir  
2. Valida regras de placement  
3. Persiste Master Data  
4. Publica `CatalogEvent`  
5. Publica `TopologyEvent`

### 7.2 Re-homing

1. Solicitação administrativa  
2. Avaliação com Sindri  
3. Atualização de Stamp  
4. Publicação de `TopologyEvent(rehoming=true)`

### 7.3 Atualização de Master Data

1. Backoffice → Update  
2. Persistência + versionamento  
3. Emissão de eventos

---

## 8. Padrões de Deployment

### 8.1 Terraform

- `modules/bifrost-service`  
- `modules/yugabyte`  
- `modules/observability`  
- Tags mínimas:  
  - `Project=Bifrost`  
  - `BoundedContext=Master-Data-Plane`  
  - `Service=Vanir`  

### 8.2 Kubernetes / Helm

- Deployment seguro (PSA restricted)  
- ConfigMap para rules  
- ExternalSecret para credenciais  
- ServiceMonitor para métricas  

---

## 9. Observabilidade

### 9.1 Métricas obrigatórias

- `vanir_api_request_latency_seconds`  
- `vanir_api_write_failures_total`  
- `vanir_cdc_events_published_total`  
- `vanir_placement_rule_evaluations_total`

### 9.2 Logs

Campos mínimos:

- `component=vanir`  
- `event=create|update|rehoming|rule_evaluation`  
- `entity_id`, `stamp`, `trace_id`

### 9.3 Tracing

- OTel injetado  
- Span por operação  
- Tag automática `stamp=<home-stamp>`

---

## 10. Contratos (Simplificados)

### 10.1 PlacementService (gRPC)

- `GetHomeStamp(merchant_id)`  
- `EvaluatePlacement(request)`  
- `ListPlacementRules()`

### 10.2 MasterDataService (gRPC)

- `CreateMerchant`  
- `UpdateMerchant`  
- `GetMerchant`

### 10.3 TopologyFeed (Eventos)

- `MerchantCreated`  
- `MerchantUpdated`  
- `Rehomed`  
- `TopologyChanged`

---

## 11. Matriz de Dependências

| De | Para | Tipo | Observação |
|----|------|------|------------|
| Vanir | Yugabyte | Runtime | Persistência |
| Vanir | Sindri | Lógico | Capacidade |
| Vanir | Heimdall | Lógico | Topologia |
| Vanir | Yggdrasil | Lógico | Placement |
| Vanir | RabbitMQ | Runtime | Eventos |

---

## 12. ADRs Relevantes

- ADR-VANIR-01: Master Data Centralization  
- ADR-VANIR-02: Placement Engine Determinístico  
- ADR-VANIR-03: Event-Driven Master Data  
- ADR-VANIR-04: Rehoming & Stamp Lifecycle  
- ADR-VANIR-05: Topology Feed

---

## 13. Uso do Template

Usado para:

- Documentar novas versões do Vanir  
- Criar novos ambientes  
- Configurar IaC e K8s  
- Gerar prompts de IA  
- Manter consistência com Yggdrasil, Sindri e Heimdall

