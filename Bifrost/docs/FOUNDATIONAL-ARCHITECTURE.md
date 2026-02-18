---
id: bifrost-foundation
title: Arquitetura Fundacional do Bifrost
type: Solution-Architecture
version: 1.0.0
owner: Platform Engineering
status: Draft
---

# 🏗️ Arquitetura Fundacional (Level 0)

Este documento descreve os **elementos fundacionais** que devem existir antes de
qualquer componente de negócio (como Svalinn, Huginn ou Yggdrasil) ser
deployado. Sem esta fundação, a plataforma não tem onde rodar, como ser
monitorada ou como ser segura.

---

## 1. Visão Geral das Camadas

A fundação é dividida em 4 camadas essenciais:

1. **Infraestrutura Base (Infrastructure as Code)**
2. **Observabilidade (The Eyes)**
3. **Segurança Base (The Shield)**
4. **Entrega Contínua (The Factory)**

```mermaid
graph TD
    subgraph Level0 [Level 0: Foundation]
        IaC[Terraform & Crossplane]
        Obs[Observability Stack]
        Sec[Vault & Keycloak]
        CICD[ArgoCD & Registry]
    end

    subgraph Level1 [Level 1: Core Platform]
        Svalinn[Svalinn PKI]
        Yggdrasil[Yggdrasil Data]
    end

    IaC --> Obs
    IaC --> Sec
    IaC --> CICD

    Obs --> Level1
    Sec --> Level1
    CICD --> Level1
```

---

## 2. Infraestrutura Base (IaC)

Antes de Kubernetes, precisamos de redes e gestão de estado.

- **Ferramenta:** Terraform + Crossplane (para gestão contínua).
- **Componentes:**
  - **VPC/Networking:** Redes isoladas, subnets públicas/privadas, NAT Gateways.
  - **Kubernetes Clusters:** EKS/GKE/AKS provisionados e "hardened".
  - **Storage Classes:** Definições de storage rápido (SSD/NVMe) para bancos
    de dados.

## 3. Observabilidade (The Eyes)

A plataforma não pode ser um "voo cego". A stack de observabilidade é
pré-requisito para qualquer deploy.

- **Métricas:** Prometheus (coleta) + Thanos (retenção global e query).
- **Logs:** Promtail (coleta) + Loki (agregação) + Grafana (visualização).
- **Tracing:** OpenTelemetry Collector (recebimento) + Tempo (armazenamento de
  traces).
- **Dashboards:** Grafana com dashboards "Golden Signals" pré-provisionados via
  ConfigMaps.

> **Regra de Ouro:** Nenhum serviço sobe sem expor métricas `/metrics` e enviar
> logs estruturados para a saída padrão (stdout/json).

## 4. Segurança Base (The Shield)

Gestão de segredos e identidade fundamental.

- **Secret Management:** HashiCorp Vault.
  - Responsável por guardar credenciais de banco, chaves de API e certificados
    raiz.
  - Integração via `Vault Agent Injector` nos pods.
- **Identity Provider (IdP):** Keycloak.
  - Autenticação de humanos (Engenheiros, Operadores).
  - Gestão de Service Accounts para pipelines.
- **Cert Manager:** Gestão de certificados TLS internos e externos (Let's
  Encrypt / CA Interna).

## 5. Entrega Contínua (The Factory)

O motor que coloca as coisas em produção.

- **GitOps Controller:** ArgoCD.
  - Sincroniza o estado desejado no Git com o cluster.
  - Gerencia `Applications` e `AppProjects`.
- **Container Registry:** Harbor (ou ECR/GCR/ACR).
  - Armazenamento seguro de imagens Docker assinadas.
  - Scan de vulnerabilidades (Trivy/Clair).
- **Helm Charts Repository:** Onde residem os templates dos serviços Bifrost.

---

## 7. Estratégia Distribuída (Resiliência de Stamp)

Para garantir que cada **Stamp** seja uma unidade de sobrevivência autônoma, a
fundação também deve ser distribuída. Não podemos depender de um "cérebro central"
para operações críticas em tempo real.

### 7.1. Observabilidade Federada

O modelo é **"Coletar Localmente, Consultar Globalmente"**.

| Componente   | No Stamp (Local)                               | No Control Plane (Global)                | Resiliência                              |
| :----------- | :--------------------------------------------- | :--------------------------------------- | :--------------------------------------- |
| **Métricas** | **Prometheus + Thanos**<br>Dados recentes (2h) | **Thanos Query**<br>Visão federada       | Stamp segue coletando<br>se Global cair. |
| **Logs**     | **Promtail**<br>Coleta e envia                 | **Loki Distribuído**<br>Ingestão central | Buffer no node se<br>conexão cair.       |
| **Tracing**  | **OTEL Col.**<br>Amostragem                    | **Tempo**<br>Storage de traces           | Traces úteis para<br>debug global.       |

### 7.2. Segurança Distribuída

O modelo é **"Autoridade Central, Verificação Local"**.

| Componente     | No Stamp (Local)                       | No Global                          | Resiliência                            |
| :------------- | :------------------------------------- | :--------------------------------- | :------------------------------------- |
| **Secrets**    | **Vault Agent**<br>Cache de secrets    | **Vault Cluster**<br>Mestre        | Pod roda c/ cache<br>sem Vault Global. |
| **Identidade** | **Svalinn (Local)**<br>ou Cert-Manager | **Svalinn (Root)**<br>Emissor Raiz | Renovação local de<br>curta duração.   |

> **Conceito Chave:** O Stamp deve conseguir operar (processar pagamentos
> pré-autorizados ou em modo SiP) mesmo se o link com o Control Plane for
> cortado. A camada de fundação local garante isso.

---

## 8. Ordem de Bootstrapping

1. **Terraform Apply:** Cria VPCs, Clusters K8s e Banco de Dados de Gestão.
2. **Infra Apps Deploy:**
   1. Cert-Manager & External-DNS.
   2. Ingress Controllers.
   3. Vault (Unseal manual/automático).
   4. ArgoCD.
3. **Observability Deploy:**
   1. Prometheus Operator.
   2. Loki/Tempo stack.
4. **Platform Apps (Level 1):**
   1. Svalinn (usa Vault).
   2. Yggdrasil (usa Storage Classes).
