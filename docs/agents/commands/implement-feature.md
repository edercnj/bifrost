# Implement Feature - Implementar Completo com Java Developer

Implemente uma feature completa usando orquestração de múltiplos agentes, com **Java Developer** como especialista principal.

## Objetivo

Implementar uma feature do zero ao deploy-ready, passando por design, implementação,
testes, segurança e documentação, com **Java Developer** liderando a implementação.

## Fases de Implementação

```
┌─────────────────────────────────────────────┐
│ Phase 1: Design & Planning (Sequential)     │
│ Backend Dev: Design API, Database, Schema   │
└────────────────┬────────────────────────────┘
                 │
┌────────────────▼────────────────────────────┐
│ Phase 2: Implementation (Parallel)          │
├──────────────────────────────────────────────┤
│ Java Dev: Code, Business Logic (PRINCIPAL)  │
│ Backend Dev: API, Database, Integration     │
│ Test Expert: Unit Tests, Test Data          │
└────────────────┬────────────────────────────┘
                 │
┌────────────────▼────────────────────────────┐
│ Phase 3: Quality Assurance (Parallel)       │
├──────────────────────────────────────────────┤
│ Test Expert: Integration Tests, E2E Tests   │
│ Security Reviewer: Security Analysis        │
│ Backend Dev: Performance Testing            │
└────────────────┬────────────────────────────┘
                 │
┌────────────────▼────────────────────────────┐
│ Phase 4: Review & Polish (Sequential)       │
├──────────────────────────────────────────────┤
│ Java Dev: Code Review & Refactoring         │
│ Backend Dev: Architecture Validation        │
│ Security Reviewer: Final Security Check     │
└────────────────┬────────────────────────────┘
                 │
┌────────────────▼────────────────────────────┐
│ Phase 5: Documentation (Sequential)         │
├──────────────────────────────────────────────┤
│ Backend Dev: API Documentation (OpenAPI)    │
│ Java Dev: Code Comments & Examples          │
│ Test Expert: Testing Guide                  │
└────────────────┬────────────────────────────┘
                 │
                 ▼
         READY FOR DEPLOYMENT ✅
```

## Formato de Feature Requirement

```
Feature: [Feature Name]
Epic: [Epic/User Story]
Priority: [Critical/High/Medium/Low]

Description:
[Detailed description of feature]

Acceptance Criteria:
- [ ] Criteria 1
- [ ] Criteria 2
- [ ] Criteria 3

Technical Requirements:
- Involved services/systems
- Database changes
- API contracts
- External integrations
- Performance requirements
- Security requirements

Definition of Done:
- Code implemented
- Unit tests (80%+ coverage)
- Integration tests passing
- Security review passed
- Performance validated
- Documentation complete
- API documented
- Ready for production
```

## Processo Detalhado

### Phase 1: Design & Planning (Sequential)

#### Backend Developer
- Analisa requirements e acceptance criteria
- Cria especificação técnica detalhada
- Desenha fluxo de dados
- Especifica endpoints da API (OpenAPI)
- Cria database schema
- Planeja integrações
- Identifica dependências
- Documenta design decisions

**Deliverables**:
- [ ] Requirements document
- [ ] API specification (OpenAPI)
- [ ] Database schema
- [ ] Data flow diagrams
- [ ] Integration plan
- [ ] Testing strategy
- [ ] Deployment plan

### Phase 2: Implementation (Parallel)

Execute subagentes em paralelo:

```
Use these subagents simultaneously:
- `use subagent java-developer for business logic and core implementation`
- `use subagent backend-developer for api implementation and database`
- `use subagent test-expert for test design and unit test creation`

Wait for all to complete
```

#### Java Developer (PRINCIPAL)
**Responsibility**: Business Logic, Implementation Details, Clean Code

- [ ] Create domain models/entities
- [ ] Implement business logic classes
- [ ] Apply SOLID principles
- [ ] Use appropriate design patterns
- [ ] Implement validation logic
- [ ] Add error handling
- [ ] Write clean, readable code
- [ ] Add JavaDoc comments
- [ ] Refactor for clarity
- [ ] Optimize performance if needed
- [ ] Consider thread safety
- [ ] Use Spring annotations appropriately
- [ ] Implement proper exception handling

**Deliverables**:
- [ ] Domain models created
- [ ] Business logic implemented
- [ ] Validation layer created
- [ ] Error handling robust
- [ ] Code is clean and documented
- [ ] SOLID principles followed
- [ ] Performance optimized

#### Backend Developer
**Responsibility**: API, Database, Integration

- [ ] Create API endpoints according to spec
- [ ] Implement request/response DTOs
- [ ] Create database tables and migrations
- [ ] Implement data access layer (repositories)
- [ ] Implement service layer
- [ ] Add logging and monitoring
- [ ] Handle error cases appropriately
- [ ] Create API documentation
- [ ] Add OpenAPI/Swagger annotations
- [ ] Implement pagination, filtering, sorting if needed

**Deliverables**:
- [ ] API endpoints implemented
- [ ] Database schema migrated
- [ ] Service layer ready
- [ ] Integration points working
- [ ] API documentation updated
- [ ] Integration tests created

#### Test Expert
**Responsibility**: Unit Tests, Test Strategy

- [ ] Create test fixtures and builders
- [ ] Write comprehensive unit tests
- [ ] Mock external dependencies
- [ ] Test business logic thoroughly
- [ ] Ensure edge cases covered
- [ ] Validate error scenarios
- [ ] Create test data
- [ ] Setup CI/CD test integration

**Deliverables**:
- [ ] Unit tests (80%+ coverage)
- [ ] Test fixtures and builders
- [ ] Test data prepared
- [ ] All unit tests passing
- [ ] Coverage reports generated

### Phase 3: Quality Assurance (Parallel)

Execute em paralelo:

```
Use these subagents simultaneously:
- `use subagent test-expert for integration and e2e testing`
- `use subagent security-reviewer for security analysis`
- `use subagent backend-developer for performance testing`

Wait for all to complete
```

#### Test Expert
**Responsibility**: Integration, E2E, Performance Tests

- [ ] Create integration tests with TestContainers
- [ ] Test API endpoints end-to-end
- [ ] Test database operations
- [ ] Test external integrations
- [ ] Create E2E workflows
- [ ] Run performance tests
- [ ] Generate coverage reports
- [ ] Validate quality gates

**Deliverables**:
- [ ] Integration tests passing
- [ ] E2E tests passing
- [ ] Coverage report (80%+)
- [ ] Performance baseline
- [ ] Quality gates met

#### Security Reviewer
**Responsibility**: Security Analysis, Vulnerability Scanning

- [ ] Scan code for vulnerabilities
- [ ] Validate input validation
- [ ] Check secrets management
- [ ] Review authentication/authorization
- [ ] Check dependency vulnerabilities
- [ ] Validate data handling
- [ ] Review error messages
- [ ] Check logging for sensitive data

**Deliverables**:
- [ ] Security scan report
- [ ] Vulnerabilities identified and fixed
- [ ] No hardcoded secrets
- [ ] OWASP Top 10 compliant
- [ ] Dependencies secure
- [ ] Data handling secure

#### Backend Developer
**Responsibility**: Performance Testing, Load Testing

- [ ] Run load tests
- [ ] Profile for memory leaks
- [ ] Test database query performance
- [ ] Validate caching strategy
- [ ] Check API response times
- [ ] Test under load
- [ ] Identify bottlenecks
- [ ] Propose optimizations

**Deliverables**:
- [ ] Performance metrics
- [ ] Load test results
- [ ] Database query optimization
- [ ] Caching strategy validated
- [ ] Performance acceptable

### Phase 4: Review & Polish (Sequential)

#### Java Developer
**Responsibility**: Code Review, Refactoring

- [ ] Review code quality
- [ ] Refactor for clarity
- [ ] Remove duplication
- [ ] Optimize complex methods
- [ ] Add missing documentation
- [ ] Ensure consistency
- [ ] Validate SOLID adherence
- [ ] Prepare for merge

**Deliverables**:
- [ ] Code reviewed and refined
- [ ] Quality improved
- [ ] Documentation complete
- [ ] Ready for code review

#### Backend Developer
**Responsibility**: Architecture Validation

- [ ] Validate API design
- [ ] Check database schema
- [ ] Validate integration points
- [ ] Ensure scalability
- [ ] Check for technical debt
- [ ] Validate design decisions
- [ ] Prepare documentation

**Deliverables**:
- [ ] Architecture validated
- [ ] Design decisions documented
- [ ] Technical debt addressed
- [ ] Ready for merge

#### Security Reviewer
**Responsibility**: Final Security Check

- [ ] Perform final security scan
- [ ] Validate all fixes implemented
- [ ] Check for regressions
- [ ] Approve security posture

**Deliverables**:
- [ ] Security approved
- [ ] No outstanding issues
- [ ] Ready for production

### Phase 5: Documentation (Sequential)

#### Backend Developer
**Responsibility**: API Documentation

- [ ] Update OpenAPI/Swagger spec
- [ ] Document all endpoints
- [ ] Provide usage examples
- [ ] Document error codes
- [ ] Create API guide
- [ ] Document integration points

**Deliverables**:
- [ ] API documentation complete
- [ ] Examples provided
- [ ] Integration guide created

#### Java Developer
**Responsibility**: Code Documentation

- [ ] Add JavaDoc comments
- [ ] Create code examples
- [ ] Document patterns used
- [ ] Create architecture guide
- [ ] Document business logic

**Deliverables**:
- [ ] Code well documented
- [ ] Architecture documented
- [ ] Ready for team

#### Test Expert
**Responsibility**: Testing Guide

- [ ] Document testing strategy
- [ ] Provide test examples
- [ ] Document test fixtures
- [ ] Create performance guide
- [ ] Document known limitations

**Deliverables**:
- [ ] Testing guide complete
- [ ] Examples provided
- [ ] Coverage metrics documented

## Entrada Esperada

**Novo: Agora com suporte a Feature ID!**

### Opção 1: Feature ID + Descrição Inline (Recomendado)
```
/implement-feature 123 "OAuth2 authentication with Google and GitHub"
```

### Opção 2: Feature ID + Arquivo Template
```
/implement-feature 123 /path/to/feature-template.yaml
```
Use o arquivo `FEATURE-TEMPLATE.yaml` como referência.

### Opção 3: Formato Completo com Feature ID
```
/implement-feature
---
Feature ID: 123
Title: OAuth2 Authentication
Epic: Authentication Overhaul
Priority: High

Description:
Implementar autenticação OAuth2 com suporte a Google e GitHub.
Permitir que usuários façam login usando suas contas sociais.

Acceptance Criteria:
- [ ] Login com Google funciona
- [ ] Login com GitHub funciona
- [ ] Session management implementado
- [ ] Token refresh funciona
- [ ] Logout funciona
- [ ] 80%+ test coverage

Technical Requirements:
- Spring Security OAuth2
- JWT tokens
- PostgreSQL schema update
- Redis para cache

Timeline: 2-3 semanas
Branch: feature/123-oauth2-auth
---
```

### Opção 4: Formato Original (sem Feature ID)
```
/implement-feature
---
Name: OAuth2 Authentication
Description: [descrição...]
---
```

## Saída Esperada

### 1. Sumário de Implementação
```
Feature: [Name]
Status: ✅ COMPLETE & READY FOR PRODUCTION

Duration: X days
Lines of Code: +XXXX/-XX
Files Created: XXX
Files Modified: XXX
```

### 2. Implementação Completa
- [ ] All acceptance criteria met
- [ ] Code implemented and reviewed
- [ ] All tests passing
- [ ] Coverage 80%+
- [ ] Security approved
- [ ] Performance validated
- [ ] Documentation complete
- [ ] Ready for merge to main

### 3. Testing Summary
- [ ] Unit tests: XXX (XX%)
- [ ] Integration tests: XXX (XX%)
- [ ] E2E tests: XXX (XX%)
- [ ] Coverage: XX%
- [ ] Performance: GOOD

### 4. Documentation
- [ ] API documentation
- [ ] Code documentation
- [ ] Architecture guide
- [ ] Testing guide
- [ ] Deployment guide

### 5. Approval Status
- ✅ Java Developer: APPROVED
- ✅ Backend Developer: APPROVED
- ✅ Security Reviewer: APPROVED
- ✅ Test Expert: APPROVED

### 6. Deployment Ready
- [ ] All tests passing
- [ ] No security issues
- [ ] Performance acceptable
- [ ] Documentation complete
- [ ] Ready for production deployment

## Dicas para Sucesso

1. **Requisitos claros**: Mais tempo em planning = menos tempo em rework
2. **Testes primeiro**: Design tests enquanto implementa
3. **Comunicação**: Coordene entre especialistas
4. **Iteração**: Feedback early, ajuste frequentemente
5. **Documentation**: Documente enquanto implementa
6. **Testing**: Teste continuamente durante desenvolvimento

## Workflow Completo com Feature ID (NOVO!)

```
1. Criar Branch          → /create-branch 123 "oauth2-auth"
                         → feature/123-oauth2-auth criada

2. Implementar Feature   → /implement-feature 123 "descrição"
                         → Feature completa com testes

3. Fazer Commit         → /commit-code
                         → Commit com mensagem estruturada

4. Fazer Push           → git push origin feature/123-oauth2-auth

5. Criar Pull Request   → /create-pull-request 123
                         → PR criada no GitHub

6. Code Review          → Equipe faz review

7. Merge                → GitHub merge para main

8. Deploy               → CI/CD pipeline para produção
```

## 🎯 Próximos Passos Após Implementação

Após completar a implementação e testes, use:

1. **`/commit-code`** - Fazer commit estruturado
   - Valida código
   - Executa commit com mensagem clara
   - Prepara para PR

2. **`/create-pull-request <FEATURE_ID>`** - Criar Pull Request
   - Cria PR no GitHub com Feature ID
   - Adiciona descrição detalhada
   - Linkedagem de issues
   - Solicita code review

3. **Merge e Deploy** - Após aprovação de PR
   - Code review
   - Resolver comentários
   - Merge para main/develop
   - Deploy em produção



---

Feature Request:

$ARGUMENTS

(Forneça descrição clara e completa da feature)
