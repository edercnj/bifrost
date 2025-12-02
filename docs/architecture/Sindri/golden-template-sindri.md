# 🪄 Bifrost — Golden Template Sindri (v1.0)

**Tipo:** Control-Plane-Spec (Golden Template)  
**Domínio:** Infrastructure Orchestration & Stamp Lifecycle  
**Responsável:** Platform Engineering — Infra & Core Systems  
**Status:** Draft (Baseado em Sindri 2.2 — Audit Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico do Sindri**, o orquestrador global de infraestrutura do Bifrost.

Ele serve como:

- Blueprint para **evoluções** do Sindri;
- Referência para **Crossplane, CAPI, Terraform e Observabilidade** do ciclo de vida físico dos Stamps;
- Base unificada para **IaC → K8s** na criação de novos ambientes;
- Padrão de governança para expansão, rotação e gestão de capacidade multi-região.

Em termos práticos:

- Quando você estiver **criando um Stamp novo**, é este template que define como o Sindri deve agir.
- Quando você estiver **evoluindo o Sindri**, esta é a estrutura documental a seguir.

---

### Herança de Princípios e Glossário Globais

Este Golden Template **não redefine** os princípios arquiteturais globais, o glossário ubíquo, os fluxos canônicos globais,
nem os padrões de segurança e observabilidade da plataforma Bifrost.

Para esses itens, a fonte de verdade é sempre o **Golden Template do Bifrost (Seção 2 — Glossário Ubíquo e Seção 4.2 — Princípios Arquiteturais Universais)**.
Este documento apenas **especializa** e **aprofundar** o que é específico do subsistema descrito aqui.


## 1. Sumário Executivo

**Sindri** é o **Global Infrastructure Provisioner** do Bifrost — o componente responsável por **forjar, rotacionar e destruir Stamps completos** (Cluster K8s + Rede + Dados) em múltiplas regiões.

Ele garante:

- **Provisionamento determinístico** e padronizado dos Stamps;
- **Scaling físico regional** baseado em capacidade agregada dos Brokkrs;
- **Rotação segura (Blue/Green)** de clusters Kubernetes;
- **Governança global de custos, limites e política regional**;
- **Agregação de métricas (via Thanos)** para decisões de expansão;
- **Consistência forte no estado do provisionamento** (YugabyteDB Global + Lease).

### 1.1 Visão de alto nível

O Sindri, no MVP ampliado, é composto por:

- **sindri-controller** (Go): loop global de capacidade + pipelines de provisionamento;
- **Crossplane**: criação declarativa de VPC, Subnets, NAT, etc.;
- **Cluster API (CAPI)**: criação/atualização de clusters K8s;
- **YugabyteDB Global**: Leader election & metadata;
- **State Store** (S3-like): estado IaC + logs;
- **Brokkr** como bootstrap de cada Stamp.

Em versões futuras:

- Auto-balancer baseado em custo por UBC;
- Otimização multi-cloud com placement físico preditivo;
- Regras dinâmicas de expansão atreladas ao Vanir.

---

## 2. Glossário Local e Herança Global

Este template herda o **Glossário Ubíquo** definido no Golden Template do Bifrost, que é a fonte de verdade
para termos globais como Bifrost, Stamp, UBC, Muninn, Heimdall, Yggdrasil, Vanir, Svalinn, Sindri e Brokkr.

Este documento define apenas termos **locais** quando necessário.  
No momento, não há termos adicionais exclusivos deste subsistema que precisem ser definidos aqui.


## 13. Uso do Template

Este Golden Template do Sindri é a referência para:

- Criar documentação de novas versões do Sindri;
- Desenhar e validar fluxos de provisão e rotação de Stamps;
- Construir e revisar módulos de IaC (Terraform / Crossplane) e Helm Charts;
- Elaborar prompts de IA que precisem compreender o papel do Sindri no ecossistema;
- Garantir consistência entre Sindri, Vanir, Yggdrasil, Heimdall e Brokkr em qualquer novo ambiente ou região.
