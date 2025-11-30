# Debug Bug - Corrigir Bugs com Java Developer

Debug e corrija bugs de forma sistemática usando múltiplos especialistas, com foco em **Java Developer**.

## Objetivo

Debugar problemas em código Java de forma estruturada, com análise profunda do código e implementação de correções robustas.

## Processo de Debugação

### Step 1: Análise Rápida (Java Developer) 
- Reproduzir o bug em ambiente local
- Identificar arquivo/classe/método afetado
- Análise de stack trace e error messages
- Revisar logs de execução
- Isolar o código problemático
- Verificar se é null pointer, casting, thread safety, etc

### Step 2: Investigação Profunda
- **Java Developer**: Análise detalhada do código relacionado
  - Verificar null pointers e edge cases
  - Analisar estado dos objetos
  - Revisar dependências injetadas
  - Procurar problemas de concurrency
  - Verificar configurações Spring
  - Analisar ordem de inicialização
  
- **Backend Developer** (se aplicável):
  - Verificar integração com banco de dados
  - Analisar queries e performance
  - Verificar integração com serviços externos
  - Revisar cache se aplicável
  - Analisar impacto em outras funcionalidades

- **Test Expert**:
  - Criar testes que reproduzem o bug
  - Identificar gaps em cobertura de testes
  - Sugerir melhorias em estratégia de testes

### Step 3: Desenvolvimento da Solução
- **Java Developer**:
  - Implementar correção seguindo SOLID principles
  - Refatorar se necessário para melhor legibilidade
  - Adicionar proper error handling
  - Adicionar logging apropriado
  - Validar tipos e null safety
  - Considerar thread safety se relevante
  
- **Test Expert**:
  - Escrever testes unitários que validam a fix
  - Escrever testes de integração se necessário
  - Garantir cobertura adequada
  - Executar todos os testes

### Step 4: Validação de Segurança
- **Security Reviewer**:
  - Revisar código para vulnerabilidades
  - Verificar se não introduz riscos de segurança
  - Validar tratamento de erros
  - Verificar dados sensíveis

### Step 5: Validação Final
- **Test Expert**:
  - Executar suite completa de testes
  - Verificar code coverage
  - Validar performance da solução
  - Gerar relatório de testes

### Step 6: Documentação
- **Java Developer**:
  - Documentar a causa raiz
  - Documentar a solução implementada
  - Adicionar comentários no código se necessário
  - Criar caso de teste para regressão

## Formato de Entrada

Forneça o bug report com:
1. **Descrição**: O que está acontecendo
2. **Passos para Reproduzir**: Como reproduzir o bug
3. **Comportamento Esperado**: O que deveria acontecer
4. **Comportamento Atual**: O que está acontecendo
5. **Stack Trace**: Se disponível
6. **Logs**: Se relevante
7. **Ambiente**: Java version, Spring version, etc

## Exemplo de Uso

```
/debug-bug
---
User registration failing with NullPointerException
Reproduzir: Tentar fazer register com email já existente
Esperado: Deve retornar erro 409 Conflict
Atual: Retorna 500 Internal Server Error
Stack Trace: 
  Exception in thread "main" java.lang.NullPointerException
    at com.empresa.service.UserService.validateEmail(UserService.java:42)
    at com.empresa.controller.AuthController.register(AuthController.java:25)
Logs: [logs aqui]
Ambiente: Java 21, Spring Boot 3.3.0, PostgreSQL
---
```

## Saída Esperada

1. ✓ Raiz do bug identificada e documentada
2. ✓ Testes criados que reproduzem o bug
3. ✓ Solução implementada (Java Developer)
4. ✓ Todos os testes passando
5. ✓ Code coverage validado
6. ✓ Security review completo
7. ✓ Performance validada
8. ✓ Documentação atualizada

## Arquivos Afetados

Liste os arquivos que serão modificados:
- [ ] Source files (.java)
- [ ] Test files (*Test.java)
- [ ] Configuration files (application.yml)
- [ ] Documentation

## Validação Final

- [ ] Bug é reproduzível antes da fix
- [ ] Bug é resolvido com a fix
- [ ] Nenhum novo bug é introduzido
- [ ] Code coverage não diminui
- [ ] Performance não é degradada
- [ ] Compatibilidade mantida
- [ ] Documentação atualizada

## Instruções para Subagentes

Delegue tarefas em PARALELO quando possível:

```
Use these subagents simultaneously:
- `use subagent java-developer for code investigation and fix implementation`
- `use subagent test-expert for bug reproduction and test creation`
- `use subagent security-reviewer for security analysis`
- `use subagent backend-developer for integration impact analysis`

Wait for all subagents to complete, then consolidate results.
```

## Dicas

- Forneça stack traces completos
- Inclua logs relevantes
- Especifique ambiente/configuração
- Forneça passos claros para reproduzir
- Mencione quando o bug começou (se regressão)
- Indique severidade/impact
- Forneça informações de versão do projeto

## IMPORTANTE: Java Developer Focus

O Java Developer será o **especialista principal** neste comando:
- Análise profunda do código Java
- Seguir SOLID principles na fix
- Usar padrões apropriados (Factory, Builder, Strategy, etc)
- Garantir código limpo e legível
- Considerar JVM performance (memory, GC)
- Validar Spring Boot configuration

---

Bug Report:

$ARGUMENTS
