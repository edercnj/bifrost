# Code Review - Revisar Código com Múltiplos Especialistas

Revise código usando múltiplos especialistas em paralelo, com **Java Developer** como especialista principal.

## Objetivo

Validar qualidade do código, arquitetura, segurança e testes através de revisão
sistemática com especialistas em diferentes áreas.

## Áreas de Revisão

### 1. Code Quality & Implementation (Java Developer) - PRINCIPAL
- Aderência a SOLID principles
- Design patterns apropriados (Factory, Builder, Strategy, etc)
- Nomes significativos (variáveis, métodos, classes)
- Métodos pequenos e focados (Single Responsibility)
- Reutilização de código adequada
- Complexidade ciclomática
- DRY principle (Don't Repeat Yourself)
- Tratamento de erros robusto
- Logging adequado
- Performance local do código
- Thread safety e concurrency
- Null safety e validação
- Exception handling patterns

### 2. Architecture & Integration (Backend Developer)
- Design de API (RESTful, GraphQL, etc)
- Integração com banco de dados
- Padrões de integração (síncrono, assíncrono)
- Escalabilidade e performance
- Database schema design
- Caching strategy
- Message queue usage
- Dependency injection appropriateness

### 3. Security & Vulnerabilities (Security Reviewer)
- Vulnerabilidades comuns (OWASP Top 10)
- Input validation e sanitization
- SQL Injection prevention
- XSS prevention
- CSRF protection
- Authentication e authorization
- Secrets management
- Dependency vulnerabilities
- Data encryption
- Logging (sem dados sensíveis)

### 4. Testing Strategy & Coverage (Test Expert)
- Testes unitários presentes e adequados
- Testes de integração apropriados
- Cobertura de testes adequada (80%+)
- Qualidade dos testes (não flaky)
- Edge cases cobertos
- Mocking adequado
- Test data builders
- Performance de testes

## Processo de Revisão

### Step 1: Preparação
- Coletar código para review
- Identificar contexto (novo feature, bug fix, refactoring)
- Definir scope de review
- Preparar ambiente de análise

### Step 2: Revisão em PARALELO

Delegue para múltiplos especialistas simultaneamente:

```
Execute em paralelo:
- `use subagent java-developer for code quality review`
- `use subagent backend-developer for architecture review`
- `use subagent security-reviewer for security analysis`
- `use subagent test-expert for test strategy review`

Wait for all subagents to complete analysis
```

#### Java Developer Analysis (PRINCIPAL)
- Analisa código Java em detalhes
- Valida SOLID principles
- Revisa design patterns
- Verifica tratamento de erros
- Checa logging e documentação
- Analisa thread safety
- Propõe refatorações
- Avalia performance local

#### Backend Developer Analysis
- Revisa design da API
- Valida integração com databases
- Analisa escalabilidade
- Revisa padrões de integração
- Verifica cache strategy
- Propõe otimizações

#### Security Reviewer Analysis
- Escaneia vulnerabilidades
- Valida input validation
- Revisa secrets handling
- Checa dependencies por CVEs
- Analisa OWASP Top 10
- Propõe melhorias de segurança

#### Test Expert Analysis
- Analisa cobertura de testes
- Valida qualidade dos testes
- Identifica gaps de testing
- Revisa test data strategy
- Propõe novos testes
- Calcula coverage metrics

### Step 3: Consolidação de Resultados
- Unificar todos os feedbacks
- Priorizar issues por severidade
- Agrupar comentários relacionados
- Criar action items

### Step 4: Reportagem
- Gerar relatório detalhado
- Sumarizar findings
- Fornecer recomendações priorizadas

## Tipos de Code Review

### Feature Review
Revisar novo feature antes de merge para main:

```
Scope:
- All new classes and methods
- Modified existing code
- New tests
- Documentation updates

Quality Gates:
- 80%+ code coverage
- Zero security issues
- Follows SOLID principles
- Tests present and passing
```

### Bug Fix Review
Revisar correção de bug:

```
Scope:
- Root cause analysis
- Fix implementation
- Regression test
- Impact on other code

Quality Gates:
- Bug is reproducible and fixed
- Regression test present
- No new issues introduced
- Performance not degraded
```

### Refactoring Review
Revisar refatoração sem mudança funcional:

```
Scope:
- Code simplification
- Performance improvements
- Design pattern upgrades
- Technical debt reduction

Quality Gates:
- No functional changes
- Tests still passing
- Performance improved or same
- Code is cleaner/simpler
```

### Security Review
Revisar mudanças relacionadas a segurança:

```
Scope:
- Authentication/authorization changes
- Secrets management
- Data encryption
- Security configurations

Quality Gates:
- Zero critical security issues
- OWASP Top 10 compliance
- Security best practices followed
- Dependencies secure
```

## Entrada esperada

Forneça uma das opções:

1. **GitHub PR Link**: Será analisado código da PR
2. **Branch Name**: Será comparado com main/develop
3. **Paste Code**: Cole o código diretamente
4. **File Paths**: Especifique arquivos específicos para review

```
/code-review
---
Type: Feature Review
Files: src/main/java/com/empresa/service/UserService.java
Description: New user registration feature with email verification
PR: https://github.com/seu-repo/pull/123
---
```

## Saída Esperada

### 1. Sumário Executivo
```
Code Review Summary

Changed Files: 12
Total Lines Changed: +245/-87
Estimated Review Time: 15 minutes
Overall Assessment: GOOD WITH MINOR ISSUES
```

### 2. Findings por Área

#### Code Quality (Java Developer)
- ✅ SOLID principles: GOOD
- ⚠️ Method complexity: HIGH in UserService.validateEmail()
- ✅ Error handling: GOOD
- ❌ Missing JavaDoc in public methods
- Recommendations: Simplify validateEmail(), add JavaDoc

#### Architecture (Backend Developer)
- ✅ API design: GOOD
- ✅ Database design: EXCELLENT
- ⚠️ Caching strategy: MISSING
- Recommendations: Implement caching for repeated queries

#### Security (Security Reviewer)
- ✅ Input validation: GOOD
- ✅ No hardcoded secrets: GOOD
- ⚠️ Email validation could be stronger
- Recommendations: Use RFC-compliant email validation

#### Testing (Test Expert)
- ✅ Test coverage: 85% (target: 80%)
- ✅ Unit tests: GOOD
- ⚠️ Integration tests: MISSING
- Recommendations: Add integration tests for email service

### 3. Issues by Severity

#### Critical (Blocker)
- None

#### High (Should Fix)
- None

#### Medium (Nice to Fix)
1. Add missing JavaDoc to UserService public methods
2. Implement caching for repeated email queries
3. Add integration tests for email verification flow

#### Low (Consider)
1. Extract email validation logic to dedicated utility class
2. Add logging for email verification events
3. Consider using Spring's email validation

### 4. Checklist de Review
- [x] Code follows style guide
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling adequate
- [x] Tests present and passing
- [x] Documentation adequate
- [x] No performance degradation
- [ ] No security issues
- [x] PR description clear
- [x] No merge conflicts

### 5. Recommendations
1. **Before Merge** (MUST DO)
   - Add missing JavaDoc
   - Verify all tests pass

2. **Consider** (NICE TO HAVE)
   - Add integration tests
   - Implement caching
   - Extract validation logic

3. **For Next Sprint**
   - Refactor email validation
   - Add logging
   - Performance profiling

### 6. Approve/Request Changes

```
STATUS: ✅ APPROVED WITH MINOR FIXES

Approval Status: APPROVED
Required Changes: 1 (JavaDoc)
Recommended Changes: 2 (caching, tests)
Reviewed by: Java Developer, Backend Developer, Security Reviewer, Test Expert
```

## Dicas para Melhor Review

1. **Seja específico**: Cite linhas de código e conceitos
2. **Seja construtivo**: Proponha soluções, não só críticas
3. **Seja educativo**: Explique o porquê das recomendações
4. **Priorize**: Diferencie critical vs nice-to-have
5. **Considere contexto**: Refactoring != bug fix != new feature
6. **Aprecie bom código**: Reconheça boas práticas também
7. **Seja consistente**: Use os mesmos padrões para todos

## Depois da Review

- [ ] Implementar required changes
- [ ] Considerar recommended changes
- [ ] Executar testes novamente
- [ ] Validar cobertura de testes
- [ ] Atualizar documentação se necessário
- [ ] Fazer follow-up review após mudanças
- [ ] Merge para main quando aprovado

---

Code to Review:

$ARGUMENTS

(Pode ser link de PR, branch name, ou código direto)
