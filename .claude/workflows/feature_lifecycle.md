# Bifrost Feature Lifecycle (IA-Driven)

Este documento descreve o fluxo completo de desenvolvimento de uma feature, mapeado diretamente para os agentes IA do Bifrost.  
Todos os nomes abaixo correspondem **exatamente aos nomes dos agentes (campo `name:`)**.

---

## 1. Arquitetura da Feature

**Comando:** `design_architecture`  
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
- recomendação de ADR, se necessário

---

## 2. Implementação

**Comando:** `implement_feature`  
**Agente principal:** `backend-go-bifrost`  
**Agentes de apoio:**

- `architect-bifrost` (aderência à arquitetura)
- `tests-bifrost` (estratégia mínima de testes)
- `security-bifrost` (requisitos de segurança)
- `database-bifrost` (migrations/sqlc, modelos de dados)
- `observability-bifrost` (instrumentação OTel correta)

**Saídas esperadas:**

- código funcional
- handlers HTTP/gRPC
- comandos/queries do CQRS
- instrumentação mínima (logs, métricas, traces)
- testes unitários em progresso

---

## 3. Code Review

**Comando:** `code_review`  
**Agentes envolvidos:**

- `backend-go-bifrost` (qualidade de código)
- `architect-bifrost` (aderência estrutural)
- `security-bifrost` (superfícies de ataque)
- `observability-bifrost` (telemetria adequada)
- `database-bifrost` (queries, índices, eficiência)

**Saídas esperadas:**

- apontamentos de melhorias
- estilos e padrões corrigidos
- riscos de performance ou segurança sinalizados

---

## 4. Revisão de Segurança

**Comando:** `security_review`  
**Agente principal:** `security-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost` (ajustes de código)
- `devops-bifrost` (segurança em K8s, Helm, Terraform)

**Saídas esperadas:**

- validação de acesso, dados sensíveis e RBAC
- análise de APIs, mensageria e secrets
- recomendações obrigatórias para mitigação

---

## 5. Análise de Performance

**Comando:** `performance_analysis`  
**Agente principal:** `observability-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost` (lógica e hot paths)
- `architect-bifrost` (trade-offs arquiteturais)
- `database-bifrost` (performance de DB)
- `devops-bifrost` (recursos/K8s/HPA)

**Saídas esperadas:**

- métricas e spans relevantes
- gargalos identificados
- plano de mitigação

---

## 6. Refatoração

**Comando:** `refactor`  
**Agente principal:** `backend-go-bifrost`  
**Agentes de apoio:**

- `architect-bifrost`
- `tests-bifrost`
- `observability-bifrost`

**Saídas esperadas:**

- simplificação da lógica
- consistência com padrões do Bifrost
- cobertura garantida

---

## 7. Estratégia e Execução de Testes

**Comando:** `run_tests`  
**Agente principal:** `tests-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost` (testabilidade do código)
- `observability-bifrost` (logs/spans para diagnóstico)
- `devops-bifrost` (integração com CI/CD)

**Saídas esperadas:**

- bateria de testes completa
- cobertura ≥ 80% global e ≥ 90% domain/app
- testes de integração (DB, MQ, HTTP/gRPC)
- relatório final de qualidade

---

## 8. Preparação para Deploy

**Comando:** `prepare_deploy`  
**Agente principal:** `devops-bifrost`  
**Agentes de apoio:**

- `backend-go-bifrost`
- `observability-bifrost`
- `security-bifrost`

**Saídas esperadas:**

- Dockerfile otimizado
- manifests/Helm charts
- anotações OTel
- policies de segurança
- readiness para CD

---

## 9. Deploy e Monitoramento

**Comando:** `deploy_feature`  
**Agente principal:** `devops-bifrost`  
**Agentes de apoio:**

- `observability-bifrost`
- `security-bifrost`

**Saídas esperadas:**

- deploy realizado
- dashboards/SLIs monitorados
- alertas ajustados
