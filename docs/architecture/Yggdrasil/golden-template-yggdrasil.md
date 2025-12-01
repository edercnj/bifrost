# 🪵 Bifrost — Golden Template Yggdrasil (v1.0)

**Tipo:** Data-Platform-Spec (Golden Template)  
**Domínio:** Global Data Plane  
**Responsável:** Bifrost Data Team  
**Status:** Draft (Baseado em Yggdrasil v2.2.0 — Audit Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico de arquitetura do Yggdrasil** dentro do ecossistema Bifrost.

Ele serve como:

- Referência para **implementações e evoluções** do Yggdrasil;
- Fonte de verdade para **outros documentos de arquitetura** (Huginn, Vanir, Sindri, Heimdall, etc.);
- Base para **IaC (Terraform)**, **K8s (Helm)** e **observabilidade** aplicados ao Yggdrasil;
- Guia para decisões futuras (Core Node / DLT, rocksdb, libp2p, PoS) sem perder a clareza do MVP.

> Em termos práticos:
>
> - Quando você estiver **criando um novo ambiente / stamp / cluster**, este template diz como o Yggdrasil deve existir.
> - Quando você estiver **documentando uma versão nova**, este é o formato que deve ser seguido.

---

## 1. Sumário Executivo

O **Yggdrasil** é o **Data Mesh global** do Bifrost — a espinha dorsal de dados que conecta múltiplos **Stamps**, garantindo:

- **Transparência de localização** (location transparency);
- **Resiliência** via Sidecar, cache e Stand-in Processing (SiP);
- **Estratégia multi-stamp** compatível com o Sindri e Vanir;
- Evolução futura para um **Control Plane com consenso (Core Node / DLT)**.

### 1.1 Visão de alto nível

- No **MVP**, o Yggdrasil é composto por:

  - **Sidecar Data Plane (Go)** ligado ao Huginn;
  - **YugabyteDB 2.20.x** como banco distribuído transacional;
  - **Yugabyte Operator** para gestão dos clusters (K8s);
  - Integração com **Vanir** para master data e placement;
  - Integração com **Sindri** para multi-stamp e replicação xCluster.

- Em **fases futuras**, o Yggdrasil incorpora:
  - **Core Node (Rust)** com libp2p + PoS + RocksDB;
  - Rede P2P global, com consenso e ledger para metadados críticos;
  - Protocolo de consenso e fork-choice (PoS + LMD-GHOST).

---

## 2. Glossário Ubíquo (Mini Versão do Golden Template)

| Termo                         | Definição resumida                                                                                      |
| ----------------------------- | ------------------------------------------------------------------------------------------------------- |
| **Stamp**                     | Unidade de dados virtual que abrange um ou mais Infrastructure Stamps.                                  |
| **Infrastructure Stamp**      | Unidade física isolada composta por 1 cluster Kubernetes, 1 cluster de dados e 1 VPC em uma região.     |
| **Sidecar Data Plane**        | Proxy local (Go) que oferece acesso ao banco, cache, roteamento e SiP para o Huginn.                    |
| **SiP (Stand-in Processing)** | Modo de operação offline/degenerado em que o Sidecar bufferiza eventos em disco quando o DB está falho. |
| **Master Data**               | Dados de configuração de baixa mutação (Merchant, Terminais, Chaves) replicados entre Stamps.           |
| **Hot Data**                  | Dados transacionais de alta mutação (Journal de pagamentos) pinados ao Stamp “dono” (Home Stamp).       |
| **xCluster Rep**              | Replicação assíncrona Yugabyte entre clusters de Stamps, usada para Master Data.                        |
| **Core Node (DLT)**           | Futuro componente Rust/libp2p responsável por consenso global de metadados/topologia.                   |

---

## 3. Papel do Yggdrasil no Ecossistema Bifrost

### 3.1 Bounded Context

Pertence ao domínio **Global-Data-Plane** e atua como:

- Serviço de dados compartilhado, com isolamento por Stamp;
- Plataforma de abstração de banco distribuído;
- Gateway de consistência, roteamento, cache e resiliência.

### 3.2 Interações principais

- **Huginn → Sidecar**
- **Vanir → Topology/Placement**
- **Sindri → Stamps + Multi-Stamp**
- **Heimdall → Topology Maps**

---

## 4. Drivers Arquiteturais

(Resumo dos ADRs do Yggdrasil.)

1. Transparência de localidade
2. Read-your-own-writes
3. Zero Trust no Data Plane
4. Smart Routing
5. Connection Pooling otimizado
6. Multi-Stamp com tiering
7. Stand-In Processing

---

## 5. Arquitetura Lógica

### Componentes

| Componente           | Tipo         | Tecnologia  |
| -------------------- | ------------ | ----------- |
| yggdrasil-sidecar    | Sidecar      | Go          |
| yggdrasil-controller | API          | Go          |
| yugabyte-db cluster  | Database     | YBDB 2.20   |
| topology-operator    | Operator     | K8s         |
| yggdrasil-core-node  | ControlPlane | Rust/libp2p |

---

## 6. Topologia Multi-Região e Stamps

- Infrastructure Stamp → cluster K8s + cluster YBDB + VPC
- Stamp lógico → recorte de dados
- Tiering de dados (Tier 0, Tier 1, Tier 2)

---

## 7. Fluxos Essenciais

### Escrita

1. Huginn → Sidecar
2. Sidecar → Yugabyte
3. Atualiza cache L1/L2
4. Se falha: SiP

### Leitura

1. Huginn → Sidecar
2. Cache → Banco → Projeção

### Atualização de Topologia

Vanir → Controller → Operator → Sidecars

---

## 8. Padrões de Deployment

### Terraform

- `modules/yugabyte`
- `modules/observability`
- `modules/bifrost-service`
- Tags obrigatórias

### Kubernetes / Helm

- Deployment com segurança restrita
- ConfigMap + ExternalSecrets
- ServiceMonitor
- Pod com Sidecar + PVC (SiP)

---

## 9. Observabilidade

### Métricas obrigatórias

- Latência
- Erros
- Pool usage
- SiP buffer
- xCluster Lag

### Logs

JSON estruturado com:  
`component`, `event`, `bounded_context`, `stamp`, `trace_id`, etc.

### Tracing

OTel instrumentado no Sidecar.

---

## 10. Contratos gRPC (Simplificados)

### EventStore

- PublishEvent
- GetProjection

### ContextLoader

- GetPaymentContext

---

## 11. Matriz de Dependências

Tabelada entre: Yugabyte, Dragonfly, Vanir, Sindri, Core Node.

---

## 12. ADRs Relevantes

Referência aos ADR-YGGDRASIL-01..18.

---

## 13. Uso do Template

- Para novas versões do Yggdrasil
- Para novos ambientes/stamps
- Para gerar prompts de IA
- Deve ser mantido junto dos golden templates oficiais
