# Analyze PR - Análise Completa de Pull Request

Analise profunda de Pull Request com validação de TODOS os 7 especialistas simultaneamente.

## Objetivo

Obter uma análise detalhada de um PR com perspectivas de cada especialista (Java Dev, Test Expert, Backend Dev, Security, Database, DevOps, Observability), com recomendações de aprovação/rejeição.

## Quando Usar

- Antes de fazer merge de qualquer PR
- Para code review profissional
- Para validação multi-disciplinar
- Para tomar decisão de aprovação/rejeição
- Para melhorias estratégicas

## Processo de Análise

### Phase 1: Coleta de Informações (Paralelo)

Todos os 7 agentes analisam simultaneamente:
- Código implementado
- Testes adicionados/modificados
- Banco de dados (se afetado)
- Infraestrutura (se afetada)
- Segurança geral
- Observabilidade
- Performance

### Phase 2: Análise Individual (Paralelo)

Cada agente fornece:
1. **Considerações** - O que avaliou
2. **Pontos de Melhoria** - Sugestões específicas
3. **Recomendação** - Aprovar, Recusar, ou Aprovar com Condições

### Phase 3: Consolidação (Sequencial)

Resumo executivo com:
- Recomendação geral
- Pontos críticos encontrados
- Ações recomendadas
- Próximos passos

## Entrada Esperada

### Opção 1: Com URL do GitHub
```bash
/analyze-pr https://github.com/seu-projeto/pull/123
```

### Opção 2: Com Feature ID
```bash
/analyze-pr PROJ-123
```

### Opção 3: Completo
```bash
/analyze-pr
---
PR URL: https://github.com/seu-projeto/pull/123
Branch: feature/PROJ-123-oauth2-auth
Base Branch: main
Title: feat(oauth2): Implement OAuth2 authentication
Description: Detailed PR description
---
```

## Saída Esperada

### Resumo Executivo

```
PULL REQUEST ANALYSIS REPORT

PR #123: feat(oauth2): Implement OAuth2 authentication
Branch: feature/PROJ-123-oauth2-auth → main
Status: 🔍 ANALYZING...

═══════════════════════════════════════════════════════════════

ANÁLISE CONSOLIDADA

Recomendação Geral: ⚠️ APROVAR COM CONDIÇÕES
Confiança: 85%

Pontos Críticos:
1. ⚠️ Segurança: Tokens não têm expiração
   Severidade: ALTA
   
2. ⚠️ Performance: Query sem índice
   Severidade: MÉDIA
   
3. ⚠️ Observabilidade: Logs não estruturados
   Severidade: BAIXA

Recomendação: Resolver 1 e 2 antes de merge

═══════════════════════════════════════════════════════════════
```

### Análise por Agente (Detalhado)

---

## 1️⃣ JAVA DEVELOPER - Implementação e Código

### Considerações:
```
✅ Código segue padrões de clean code
✅ Design patterns aplicados corretamente
✅ Classes bem estruturadas
⚠️ Método com 50 linhas (máximo recomendado: 30)
❌ Duplicação de código em 3 pontos
```

### Pontos de Melhoria:
```
1. REFACTOR: Extrair lógica de validação em método separado
   Arquivo: OAuthController.java, linhas 45-65
   Benefício: Reutilização, testabilidade
   
2. IMPROVE: Usar record para DTO simples
   Arquivo: OAuthTokenDTO.java
   Benefício: Menos código boilerplate
   
3. REFACTOR: Aplicar Strategy pattern para providers
   Arquivo: OAuthService.java
   Benefício: Facilitar novos providers
```

### Recomendação:
```
⚠️ APROVAR COM CONDIÇÕES

Condições:
- Resolver duplicação de código
- Refatorar método grande

Racional:
Código está funcional mas há oportunidades de melhoria.
Recomendo resolver antes de merge.

Score: 7/10
```

---

## 2️⃣ TEST EXPERT - Testes e Qualidade

### Considerações:
```
✅ 45 testes adicionados
✅ Coverage: 85% (target: 80%)
✅ Testes integração: OK
⚠️ E2E missing para happy path OAuth2
❌ Alguns testes muito genéricos
```

### Pontos de Melhoria:
```
1. ADD: E2E test para fluxo completo OAuth2
   Arquivos: test/e2e/OAuthE2ETest.java
   Estimado: 2 horas
   
2. IMPROVE: Testes com dados mais realistas
   Arquivos: test/unit/OAuthServiceTest.java, linha 156
   Mudança: Usar faker para dados de teste
   
3. ADD: Performance tests
   Estimado: 3 horas
   
4. IMPROVE: Testar edge cases (tokens expirados, etc)
   Atual: 2 casos
   Recomendado: 8 casos
```

### Recomendação:
```
⚠️ APROVAR COM CONDIÇÕES

Condições:
- Adicionar E2E tests
- Testar edge cases de tokens

Racional:
Coverage está bom mas faltam testes críticos do fluxo OAuth2.

Score: 7.5/10
```

---

## 3️⃣ BACKEND DEVELOPER - Arquitetura e APIs

### Considerações:
```
✅ APIs seguem REST principles
✅ Versioning strategy clara
✅ Documentação OpenAPI completa
⚠️ Paginação não implementada em endpoints
❌ Sem tratamento de rate limiting
```

### Pontos de Melhoria:
```
1. ADD: Paginação em /oauth/tokens
   Endpoint: GET /api/v1/oauth/tokens
   Parâmetros: page, size, sort
   Estimado: 1 hora
   
2. ADD: Rate limiting
   Usar: Spring Security + Bucket4j
   Configuração: 1000 req/hora por usuário
   Estimado: 2 horas
   
3. IMPROVE: Error responses
   Status: 400, 401, 403, 429 não tratados explicitamente
   Adicionar ResponseEntity com error details
   
4. ADD: Webhook suport para OAuth events
   Events: token_created, token_refreshed, token_revoked
```

### Recomendação:
```
⚠️ APROVAR COM CONDIÇÕES

Condições:
- Implementar rate limiting
- Adicionar validações de erro

Racional:
Arquitetura é sólida mas faltam proteções para produção.

Score: 7/10
```

---

## 4️⃣ SECURITY REVIEWER - Segurança

### Considerações:
```
❌ CRÍTICO: Tokens sem expiração automática
❌ CRÍTICO: Secrets em environment variables (não em vault)
⚠️ ALTO: CSRF protection não habilitada
⚠️ ALTO: SQL injection risk em query customizada
✅ Passwords hashed com bcrypt
✅ JWT structure OK
```

### Pontos de Melhoria:
```
1. CRITICAL: Implementar token expiration
   Arquivo: OAuthTokenService.java
   Ação: Adicionar expiração em 1 hora
   Risco: Sem isso, tokens vivem forever
   Estimado: 1 hora
   
2. CRITICAL: Usar secrets manager
   Substituir: hardcoded secrets
   Por: AWS Secrets Manager / HashiCorp Vault
   Estimado: 3 horas
   
3. HIGH: Habilitar CSRF protection
   Framework: Spring Security
   Configuração: @EnableWebSecurity + CSRF filter
   Estimado: 30 min
   
4. HIGH: Usar prepared statements
   Arquivo: OAuthUserRepository.java, linha 42
   Risco: SQL injection vulnerability
   Estimado: 1 hora
   
5. MEDIUM: Add input validation
   Todos endpoints devem validar entrada
   Usar: @Valid + custom validators
   
6. MEDIUM: Implement audit logging
   Log: Todas operações de autenticação
   Arquivo: Novo: OAuthAuditLog.java
```

### Recomendação:
```
❌ RECUSAR

Motivo: Vulnerabilidades críticas encontradas

Problemas Críticos:
1. Tokens sem expiração (CRÍTICO)
2. Secrets em plain text (CRÍTICO)
3. Sem CSRF protection (ALTO)
4. SQL injection risk (ALTO)

Não aprovar até resolver estes problemas críticos.

Score: 3/10 (muitos problemas de segurança)
```

---

## 5️⃣ DATABASE SPECIALIST - Banco de Dados

### Considerações:
```
⚠️ Schema não versionado
⚠️ Índices não otimizados
❌ Sem plano de scaling
✅ Relationships estão OK
✅ Types apropriados
```

### Pontos de Melhoria:
```
1. CRITICAL: Criar migration versionada
   Arquivo: db/migrations/V1__create_oauth_tables.sql
   Status: Faltando
   
2. HIGH: Adicionar índices
   Índice 1: UNIQUE(user_id, oauth_provider)
   Índice 2: INDEX(created_at) para cleanup de tokens antigos
   Índice 3: INDEX(expires_at) para busca de expirados
   
3. MEDIUM: Planejar particionamento
   Estratégia: Partition por created_at (mensal)
   Razão: Tabela oauth_tokens crescerá rapidamente
   
4. MEDIUM: Adicionar soft delete
   Coluna: deleted_at
   Razão: Auditoria de tokens revogados
   
5. LOW: Documentar schema
   Arquivo: db/schema.md
```

### Recomendação:
```
❌ RECUSAR

Motivo: Banco de dados não pronto para produção

Problemas:
1. Sem migration (CRÍTICO)
2. Sem índices (CRÍTICO)
3. Sem estratégia de scaling (ALTO)

Precisa de trabalho de database antes de produção.

Score: 4/10
```

---

## 6️⃣ DEVOPS ENGINEER - Deployment e Infraestrutura

### Considerações:
```
⚠️ Dockerfile ausente
⚠️ Kubernetes manifests não atualizados
❌ Sem health check para novo serviço
⚠️ Environment variables não documentadas
```

### Pontos de Melhoria:
```
1. CRITICAL: Criar Dockerfile
   Arquivo: Dockerfile
   Base: openjdk:21-slim
   Multi-stage build
   Size target: < 500MB
   
2. CRITICAL: Atualizar Kubernetes manifests
   Arquivo: k8s/deployment-oauth.yaml
   Replicas: 2 (HA)
   Resources: requests/limits
   
3. HIGH: Implementar health check
   Endpoint: /health/oauth
   Response: {"status":"healthy", "timestamp":"..."}
   
4. HIGH: Documentar variáveis de ambiente
   Arquivo: docs/environment-variables.md
   Variáveis: 15 (client_id, client_secret, etc)
   
5. MEDIUM: CI/CD pipeline
   Arquivo: .github/workflows/oauth-deploy.yml
   Stages: Build → Test → Scan → Deploy
   
6. MEDIUM: Readiness probe
   Endpoint: /health/ready
   Delay: 30s
```

### Recomendação:
```
❌ RECUSAR

Motivo: Não pronto para deployment

Problemas:
1. Sem Dockerfile (CRÍTICO)
2. Sem Kubernetes manifests (CRÍTICO)
3. Sem health checks (ALTO)

Não pode fazer deploy sem infraestrutura.

Score: 2/10
```

---

## 7️⃣ OBSERVABILITY ENGINEER - Logging, Métricas e Tracing

### Considerações:
```
❌ Logs não estruturados
❌ Sem métricas Prometheus
❌ Sem distributed tracing
⚠️ Sem SLO/SLI targets
```

### Pontos de Melhoria:
```
1. CRITICAL: Implementar structured logging
   Formato: JSON com trace_id, span_id, user_id
   Exemplo:
   {
     "timestamp": "2024-11-20T00:00:00Z",
     "level": "INFO",
     "service": "oauth-service",
     "trace_id": "abc123...",
     "action": "oauth.login",
     "provider": "google",
     "status": "success",
     "duration_ms": 145
   }
   
2. CRITICAL: Adicionar Prometheus metrics
   Métrica 1: oauth2_requests_total{provider="google"}
   Métrica 2: oauth2_request_duration_seconds
   Métrica 3: oauth2_errors_total{error_type="invalid_token"}
   Métrica 4: oauth2_active_sessions
   
3. HIGH: Implementar distributed tracing
   Tool: Jaeger
   Instrumentação: OpenTelemetry
   Spans: authorize → validate → generate_token → create_session
   
4. HIGH: Criar dashboards
   Dashboard 1: Service Health
   Dashboard 2: OAuth2 Metrics
   Dashboard 3: Error Tracking
   
5. MEDIUM: Definir SLOs
   Availability: 99.9%
   Latency P99: < 500ms
   Error Rate: < 0.1%
   
6. MEDIUM: Alerting rules
   Alert 1: Error rate > 5%
   Alert 2: Latency P99 > 1s
   Alert 3: Service down (no heartbeat)
```

### Recomendação:
```
❌ RECUSAR

Motivo: Sem observabilidade para produção

Problemas:
1. Sem structured logging (CRÍTICO)
2. Sem métricas (CRÍTICO)
3. Sem tracing (ALTO)
4. Sem alertas (ALTO)

Impossível observar em produção sem isso.

Score: 1/10
```

---

## 📊 RESUMO CONSOLIDADO

```
RECOMENDAÇÃO FINAL: ❌ RECUSAR

Motivo: Múltiplas lacunas críticas encontradas

BREAKDOWN POR AGENTE:
  ☕ Java Developer ........... ⚠️ APROVAR COM CONDIÇÕES (7/10)
  🧪 Test Expert ............. ⚠️ APROVAR COM CONDIÇÕES (7.5/10)
  🏗️ Backend Developer ........ ⚠️ APROVAR COM CONDIÇÕES (7/10)
  🔒 Security Reviewer ........ ❌ RECUSAR (3/10) - CRÍTICO
  🗄️ Database Specialist ..... ❌ RECUSAR (4/10) - CRÍTICO
  🚀 DevOps Engineer ......... ❌ RECUSAR (2/10) - CRÍTICO
  📊 Observability Engineer .. ❌ RECUSAR (1/10) - CRÍTICO

Score Médio: 4.2/10

═══════════════════════════════════════════════════════════════

PROBLEMAS CRÍTICOS (Devem ser resolvidos):

SEGURANÇA:
  1. ❌ Tokens sem expiração automática
  2. ❌ Secrets em plain text
  3. ⚠️ Sem CSRF protection
  4. ⚠️ SQL injection risk

INFRAESTRUTURA:
  5. ❌ Sem Dockerfile
  6. ❌ Sem Kubernetes manifests
  7. ⚠️ Sem health checks

BANCO DE DADOS:
  8. ❌ Sem migration versionada
  9. ❌ Sem índices de performance
  10. ⚠️ Sem estratégia de scaling

OBSERVABILIDADE:
  11. ❌ Sem structured logging
  12. ❌ Sem métricas Prometheus
  13. ❌ Sem distributed tracing

═══════════════════════════════════════════════════════════════

PROBLEMAS ALTOS (Devem ser resolvidos antes de produção):

TESTES:
  - Adicionar E2E tests para OAuth2
  - Testar edge cases

ARQUITETURA:
  - Implementar rate limiting
  - Adicionar validações de erro

BANCO DE DADOS:
  - Adicionar índices
  - Documentar schema

═══════════════════════════════════════════════════════════════

AÇÕES RECOMENDADAS:

PRÓXIMAS STEPS (Prioridade):
1. CRÍTICO (Fazer agora):
   - Implementar token expiration
   - Mover secrets para vault
   - Criar Dockerfile e K8s manifests
   - Implementar structured logging
   
2. ALTO (Próxima iteração):
   - Adicionar CSRF protection
   - Implementar índices de DB
   - Criar health checks
   - Adicionar Prometheus metrics
   
3. MÉDIO (Depois):
   - Refatorar código duplicado
   - Adicionar E2E tests
   - Implementar rate limiting
   - Criar dashboards

═══════════════════════════════════════════════════════════════

RECOMENDAÇÃO DE MERGE: ❌ NÃO APROVAR

Status: Retornar para revisão

Ações:
1. Autor: Resolver problemas críticos de segurança
2. Autor: Preparar infraestrutura (Docker, K8s)
3. Autor: Implementar observabilidade
4. Autor: Atualizar PRF com mudanças
5. Equipe: Nova análise após mudanças

═══════════════════════════════════════════════════════════════
```

## 🎯 Recomendações Finais

### Por que RECUSAR?

Esta PR não está pronta para produção devido a:

1. **Segurança crítica**: Tokens sem expiração é um bug grave
2. **Infraestrutura incompleta**: Sem deployment pronto
3. **Falta de observabilidade**: Impossível monitorar
4. **Banco de dados imaturo**: Sem migrations e índices

### O que fazer?

**Para o autor do PR:**
1. Resolver todos os problemas **CRÍTICOS** listados
2. Implementar **ALTO** priority items
3. Atualizar a PR com as mudanças
4. Solicitar nova análise

**Para a equipe:**
1. Ajudar a corrigir itens críticos
2. Fazer pair programming se necessário
3. Focar em segurança e infraestrutura
4. Ter segunda análise pronta

---

## 📋 Formato de Saída Padrão

Para cada agente:

### Considerações
- ✅ Pontos positivos
- ⚠️ Alertas
- ❌ Problemas

### Pontos de Melhoria
- Número, tipo de melhoria, arquivo, estimativa
- Benefício e racional

### Recomendação
- Status final (✅ APROVAR / ⚠️ CONDIÇÕES / ❌ RECUSAR)
- Score: X/10
- Racional breve

---

## 🔄 Workflow com `/analyze-pr`

```
1. PR criada no GitHub
   ↓
2. Rodar: /analyze-pr <PR_URL>
   ↓
3. Obter análise de 7 agentes em paralelo
   ↓
4. Revisar recomendações e problemas
   ↓
5. Se OK: Fazer merge
   Se problemas: Retornar ao autor com lista
   ↓
6. Autor corrige e atualiza PR
   ↓
7. Rodar `/analyze-pr` novamente
   ↓
8. Se aprovado por todos → Merge!
```

---

## ✅ Boas Práticas

✅ **FAÇA:**
- Use `/analyze-pr` antes de qualquer merge
- Resolva TODOS os problemas CRÍTICOS
- Considere problemas ALTOS também
- Faça nova análise após mudanças
- Documente decisões de merge

❌ **NÃO FAÇA:**
- Ignorar recomendações dos agentes
- Fazer merge com problemas críticos
- Pular análise porque PR é "pequena"
- Ignorar security findings
- Fazer merge sem aprovação

---

## 📞 Suporte

**Dúvidas sobre a análise?**
- Cada agente explica seu ponto de vista
- Recomendações são justificadas
- Priorizadas por severidade

**Discorda da recomendação?**
- Documente seu raciocínio
- Crie um GitHub discussion
- Equipe decide junto

---

PR Analysis Request:

$ARGUMENTS

(Forneça URL do GitHub PR ou Feature ID)
