# Execute Tests - Executar Testes Completos com Test Expert

Execute a suite completa de testes e gere relatórios de qualidade.

## Objetivo

Executar testes em todos os níveis (Unit, Integration, E2E), validar cobertura de código,
e fornecer análise detalhada de qualidade do sistema.

## Estratégia de Testes (Pirâmide)

```
         /\
        /  \
       / E2E \          ~10% - End-to-End tests
      /        \
     /----------\
    /            \
   / Integration   \    ~20% - Integration tests
  /                \
 /------------------\
/                      \
/  Unit Tests (70%)     \   ~70% - Unit tests
/                        \
/------------------------ \
```

## Processo de Execução de Testes

### Phase 1: Preparação
- **Test Expert**:
  - Verificar estrutura de testes
  - Validar dependências de teste
  - Preparar dados de teste/fixtures
  - Configurar ambiente de teste
  - Verificar configuração do Maven/Gradle

### Phase 2: Execução de Testes
- **Test Expert** executa em ordem:
  1. **Unit Tests** (JUnit 5)
     - Testes mais rápidos (< 1 segundo cada)
     - Mocks para dependências externas
     - Alto coverage (80%+ do código)
     - Feedback rápido
  
  2. **Integration Tests** (TestContainers)
     - Testam interações entre componentes
     - Usam bancos de dados reais (containerizados)
     - Testam APIs internas
     - Mais lentos mas mais realistas
  
  3. **End-to-End Tests** (REST Assured)
     - Testam workflows completos
     - Simular usuário real
     - Validam integração de ponta a ponta
     - Mais lentos, menos frequentes

### Phase 3: Análise de Cobertura
- **Test Expert**:
  - Gerar relatório JaCoCo
  - Analisar cobertura por classe/método
  - Identificar gaps de cobertura
  - Validar contra quality gate (80%+)
  - Gerar mapa de cobertura

### Phase 4: Análise de Qualidade
- **Test Expert**:
  - Analisar testes flaky (aleatórios)
  - Verificar tempo de execução
  - Validar qualidade dos testes
  - Identificar testes duplicados
  - Sugerir melhorias
  
- **Backend Developer**:
  - Revisar testes de integração
  - Validar dados de teste
  - Sugerir otimizações
  
- **Security Reviewer**:
  - Revisar fixtures de teste para dados sensíveis
  - Validar não há hardcoding de credentials

### Phase 5: Relatório Final
- **Test Expert**:
  - Sumário de execução
  - Testes passados vs falhados
  - Cobertura de código
  - Performance de testes
  - Recomendações

## Tipos de Testes a Executar

### Unit Tests
```
Command: mvn test
Tempo esperado: < 2 minutos
Coverage esperada: 80%+
Tools: JUnit 5, Mockito, AssertJ
```

### Integration Tests
```
Command: mvn verify -Dgroups=integration
Tempo esperado: 3-5 minutos
Coverage esperada: 15-20% adicional
Tools: TestContainers, Spring Boot Test
```

### End-to-End Tests
```
Command: mvn verify -Dgroups=e2e
Tempo esperado: 5-10 minutos
Coverage esperada: 5-10% adicional
Tools: REST Assured, WireMock
```

### Performance Tests
```
Command: mvn verify -Dgroups=performance
Tempo esperado: 10+ minutos
Metrics: Response time, throughput, memory
Tools: JMH, LoadTest
```

## Entrada Esperada

Opcionalmente forneça:
- Tipos de teste a executar (unit, integration, e2e, all)
- Filtros de teste específicos (ex: com.empresa.*.test)
- Limites de cobertura customizados
- Configurações especiais (ex: skip slow tests)

## Execução via Subagentes

```
Use these subagents simultaneously:
- `use subagent test-expert for test execution and analysis`
- `use subagent backend-developer for integration test validation`
- `use subagent security-reviewer for security test review`

After test execution:
1. Test Expert: Analisa resultados, cobertura, performance
2. Backend Developer: Valida testes de integração
3. Security Reviewer: Verifica segurança dos testes

Final: Test Expert consolida relatório
```

## Métricas de Qualidade (Quality Gates)

| Métrica | Target | Status |
|---------|--------|--------|
| Code Coverage | 80%+ | ⚠️  |
| Line Coverage | 75%+ | ⚠️  |
| Branch Coverage | 70%+ | ⚠️  |
| Test Pass Rate | 100% | ⚠️  |
| Flaky Tests | 0 | ⚠️  |
| Test Duration | < 5 min | ⚠️  |
| Critical Issues | 0 | ⚠️  |
| High Issues | 0 | ⚠️  |

## Saída Esperada

### 1. Sumário de Execução
```
Total Tests: XXX
Passed: XXX (XX%)
Failed: X
Skipped: X
Duration: XX seconds
```

### 2. Testes com Falha (se houver)
```
- Test Name: [name]
  Class: [full class name]
  Error: [error message]
  Stack Trace: [stack]
  Status: [FAILED/SKIPPED]
```

### 3. Cobertura de Código
```
Overall Coverage: XX%
Line Coverage: XX%
Branch Coverage: XX%
Method Coverage: XX%

Coverage by Package:
- com.empresa.service: XX%
- com.empresa.repository: XX%
- com.empresa.controller: XX%
```

### 4. Performance de Testes
```
Slowest Tests:
1. com.empresa.service.UserServiceTest.testCreateUser: 2.5s
2. com.empresa.integration.DatabaseIntegrationTest: 2.1s
3. com.empresa.e2e.UserFlowTest: 1.8s

Unit Tests: 1m 45s
Integration Tests: 2m 30s
E2E Tests: 1m 50s
Total: 6m 5s
```

### 5. Análise de Qualidade
```
Issues Found:
- Flaky Tests: None
- Slow Tests: 3 (> 1 second)
- Low Coverage: 5 classes (< 80%)
- Duplicated Tests: 2

Recommendations:
1. Optimize slow tests X, Y, Z
2. Add tests for classes A, B, C
3. Refactor duplicated test cases
4. Consider parameterized tests for X
```

### 6. Quality Gate Status
```
✅ Code Coverage: 85% (target: 80%)
✅ Test Pass Rate: 100% (target: 100%)
✅ No Critical Issues
✅ No High Issues
⚠️  3 Medium Issues

OVERALL: PASS ✅
```

## Comando Maven para Referência

```bash
# Unit tests apenas
mvn clean test

# Unit + Integration tests
mvn clean verify

# Com relatório de cobertura
mvn clean verify jacoco:report

# Com análise SonarQube
mvn clean verify sonar:sonar -Dsonar.projectKey=seu-projeto

# Performance tests
mvn clean verify -Dgroups=performance -DthreadCount=4

# Sem testes slow
mvn clean test -Dgroups=!slow
```

## Dicas

1. **Antes de fazer commit**: Execute testes localmente
2. **CI/CD**: Execute testes em todo commit
3. **Code Review**: Valide testes estão presentes
4. **Before Release**: Execute suite completa com performance tests
5. **Performance**: Monitore degradação ao longo do tempo

## Próximas Ações (após execução)

- [ ] Review testes falhados
- [ ] Aumentar cobertura em areas baixas
- [ ] Otimizar testes lentos
- [ ] Remover testes flaky
- [ ] Atualizar testes obsoletos
- [ ] Adicionar novos testes para novos features
- [ ] Documentar padrões de teste

---

Teste Execution Request:

$ARGUMENTS

(Se deixar em branco, será executada suite completa)
