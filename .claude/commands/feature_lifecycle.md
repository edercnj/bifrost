# Bifrost Feature Lifecycle (IA-Driven)

Este documento define o fluxo oficial de desenvolvimento de uma feature no ecossistema Bifrost,
orquestrado pelos agentes IA e padronizado via Slash Commands Claude Code.

Todos os nomes de agentes e comandos correspondem exatamente aos arquivos oficiais.

---

## 1. Arquitetura da Feature

**Comando:** `/design-architecture`  
**Agente principal:** `architect-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost` (viabilidade de implementação)
- `observability-bifrost` (SLIs, impactos em métricas/spans)
- `security-bifrost` (implicações de segurança)
- `database-bifrost` (estratégias de dados)

**Saídas esperadas:**

- visão arquitetural
- componentes envolvidos
- contratos iniciais (REST/gRPC/eventos)
- riscos e trade-offs
- necessidade de ADR (opcional)

---

## 2. Implementação

**Comando:** `/implement-feature`  
**Agente principal:** `backend-go-bifrost`  
**Agentes de apoio:**

- `architect-bifrost`
- `tests-bifrost`
- `security-bifrost`
- `database-bifrost`
- `observability-bifrost`

**Saídas esperadas:**

- código Go funcional
- handlers REST/gRPC
- comandos/queries CQRS
- instrumentação OTel básica (logs/metrics/traces)
- testes unitários iniciais

---

## 3. Code Review

**Comando:** `/code-review`  
**Agentes envolvidos:**

- `backend-go-bifrost`
- `architect-bifrost`
- `security-bifrost`
- `observability-bifrost`
- `database-bifrost`

**Saídas esperadas:**

- melhorias de código e arquitetura
- riscos técnicos identificados
- padrões corrigidos

---

## 4. Revisão de Segurança

**Comando:** `/security-review`  
**Agente principal:** `security-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost`
- `devops-bifrost`

**Saídas esperadas:**

- validações de autorização e autenticação
- análise de dados sensíveis e RBAC
- revisão de secrets e políticas K8s
- recomendações obrigatórias

---

## 5. Análise de Performance

**Comando:** `/performance-analysis`  
**Agente principal:** `observability-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost`
- `architect-bifrost`
- `database-bifrost`
- `devops-bifrost`

**Saídas esperadas:**

- métricas relevantes
- gargalos identificados
- plano de otimização

---

## 6. Refatoração

**Comando:** `/refactor`  
**Agente principal:** `backend-go-bifrost`  
**Agentes de apoio:**

- `architect-bifrost`
- `tests-bifrost`
- `observability-bifrost`

**Saídas esperadas:**

- melhoria de legibilidade
- correção de dívidas técnicas
- cobertura de testes preservada

---

## 7. Execução e Estratégia de Testes

**Comando:** `/execute-tests`  
**Agente principal:** `tests-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost`
- `observability-bifrost`
- `devops-bifrost`

**Saídas esperadas:**

- pirâmide completa de testes
- cobertura ≥ 80% global, ≥ 90% domain/app
- testes de integração (DB, MQ, HTTP/gRPC)
- relatório final

---

## 8. Validação de Deploy

**Comando:** `/validate-deployment`  
**Agente principal:** `devops-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost`
- `observability-bifrost`
- `security-bifrost`

**Saídas esperadas:**

- Dockerfile validado
- manifests/Helm revisados
- SLIs/SLOs avaliados
- policies de segurança revisadas
- readiness para CD

---

## 9. Deploy e Monitoração

**Comando:** `/deploy-feature`  
**Agente principal:** `devops-bifrost`  
**Agentes de apoio:**

- `observability-bifrost`
- `security-bifrost`

**Saídas esperadas:**

- deploy aplicado
- monitoramento ativo (SLIs/SLOs)
- incidentes mitigados
- alertas ajustados

---
