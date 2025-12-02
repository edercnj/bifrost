# 🛡️ Bifrost — Golden Template Svalinn (v1.0)

**Tipo:** Security-Control-Plane-Spec (Golden Template)  
**Domínio:** Global Zero-Trust Identity & PKI Plane  
**Responsável:** Bifrost Security Team  
**Status:** Draft (Baseado em Svalinn v2.2.0 — Audit-Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico de arquitetura do Svalinn**, a Autoridade Certificadora (CA) Global e Provedor de Identidade Criptográfica do Bifrost.

Ele serve como:

- Referência para implementações, revisões de segurança e auditorias;  
- Fonte de verdade para componentes que dependem de mTLS e identidade forte;  
- Base para IaC (Terraform), Kubernetes (Helm) e observabilidade;  
- Guia para rotação, revogação, governança e distribuição de CRLs.

---

### Herança de Princípios e Glossário Globais

Este Golden Template **não redefine** os princípios arquiteturais globais, o glossário ubíquo, os fluxos canônicos globais,
nem os padrões de segurança e observabilidade da plataforma Bifrost.

Para esses itens, a fonte de verdade é sempre o **Golden Template do Bifrost (Seção 2 — Glossário Ubíquo e Seção 4.2 — Princípios Arquiteturais Universais)**.
Este documento apenas **especializa** e **aprofundar** o que é específico do subsistema descrito aqui.


## 1. Sumário Executivo

O **Svalinn** é a fundação de segurança do Bifrost, implementando:

- Identidade criptográfica forte para Muninn e workloads;  
- mTLS obrigatório entre serviços;  
- Assinatura de payloads no caminho crítico;  
- Validação descentralizada pelas aplicações e sidecars;  
- Modelo Zero-Trust completo para o ecossistema.

### 1.1 Visão de alto nível

No MVP, o Svalinn é composto por:

- `svalinn-api`  
- `svalinn-crl-distributor`  
- PKI Engine (HashiCorp Vault)  
- cert-manager (Workload Identity)  
- Banco de auditoria

Em evolução futura:

- OCSP distribuído  
- Políticas dinâmicas de revogação  
- Suporte completo a SPIFFE/SPIRE  
- Intermediárias regionais automatizadas

---

## 2. Glossário Local e Herança Global

Este template herda o **Glossário Ubíquo** definido no Golden Template do Bifrost, que é a fonte de verdade
para termos globais como Bifrost, Stamp, UBC, Muninn, Heimdall, Yggdrasil, Vanir, Svalinn, Sindri e Brokkr.

Este documento define apenas termos **locais** quando necessário.  
No momento, não há termos adicionais exclusivos deste subsistema que precisem ser definidos aqui.


## 13. Uso do Template

Usado para:

- Documentar novas versões do Svalinn  
- Criar ambientes Bifrost  
- Configurar PKI global  
- Criar automações de segurança  
- Definir governança de certificados  
- Criar prompts de IA alinhados ao Control Plane  
- Manter consistência com Vanir, Sindri, Yggdrasil e Heimdall

