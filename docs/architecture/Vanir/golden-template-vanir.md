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

### Herança de Princípios e Glossário Globais

Este Golden Template **não redefine** os princípios arquiteturais globais, o glossário ubíquo, os fluxos canônicos globais,
nem os padrões de segurança e observabilidade da plataforma Bifrost.

Para esses itens, a fonte de verdade é sempre o **Golden Template do Bifrost (Seção 2 — Glossário Ubíquo e Seção 4.2 — Princípios Arquiteturais Universais)**.
Este documento apenas **especializa** e **aprofundar** o que é específico do subsistema descrito aqui.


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

## 2. Glossário Local e Herança Global

Este template herda o **Glossário Ubíquo** definido no Golden Template do Bifrost, que é a fonte de verdade
para termos globais como Bifrost, Stamp, UBC, Muninn, Heimdall, Yggdrasil, Vanir, Svalinn, Sindri e Brokkr.

Este documento define apenas termos **locais** quando necessário.  
No momento, não há termos adicionais exclusivos deste subsistema que precisem ser definidos aqui.


## 13. Uso do Template

Usado para:

- Documentar novas versões do Vanir  
- Criar novos ambientes  
- Configurar IaC e K8s  
- Gerar prompts de IA  
- Manter consistência com Yggdrasil, Sindri e Heimdall

