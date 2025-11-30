# Commit Code - Fazer Commit Estruturado com Git

Faça commit da sua feature/bugfix de forma profissional e bem documentada.

## Objetivo

Realizar um commit bem estruturado com mensagem clara, validações de código e preparação para Pull Request.

## Quando Usar

- Após implementar uma feature completa (use após `/implement-feature`)
- Após debugar e corrigir um bug (use após `/debug-bug`)
- Após fazer refatoração de código
- Sempre que tiver código pronto para compartilhar

## Processo de Commit

### Phase 1: Validação Pré-Commit (Sequential)

- **Java Developer**:
  - Verificar se código está limpo e bem formatado
  - Validar se segue SOLID principles
  - Checar se há comentários necessários
  - Remover código morto ou debug

- **Test Expert**:
  - Verificar se todos os testes passam
  - Validar cobertura de testes
  - Confirmar que nenhum teste ficou "skipped"
  - Gerar relatório final de testes

### Phase 2: Preparação Git (Sequential)

- **Java Developer**:
  - Verificar status do git (`git status`)
  - Revisar mudanças (`git diff`)
  - Confirmar que mudanças desejadas estão staging
  - Preparar mensagem de commit estruturada

### Phase 3: Validação de Segurança (Sequential)

- **Security Reviewer**:
  - Verificar se não há secrets/credentials commitadas
  - Validar que .env não está incluído
  - Verificar se há dados sensíveis expostos
  - Confirmar segurança antes de commit

### Phase 4: Commit (Sequential)

- **Java Developer**:
  - Executar `git add` apropriadamente
  - Executar `git commit` com mensagem bem estruturada
  - Validar que commit foi criado
  - Reportar informações do commit

## Formato de Mensagem de Commit

Seguir padrão: **Conventional Commits**

```
<type>(<scope>): <subject>

<body>

<footer>
```

### Tipos de Commit

- **feat**: Nova feature
- **fix**: Correção de bug
- **refactor**: Refatoração de código
- **test**: Adição/modificação de testes
- **docs**: Documentação
- **style**: Formatação de código
- **perf**: Melhoria de performance
- **chore**: Tarefas de manutenção

### Exemplos

```
feat(auth): add OAuth2 authentication

- Implement OAuth2 provider integration
- Add JWT token generation and validation
- Create user authentication service

Closes #123
```

```
fix(user-service): resolve NullPointerException in email validation

The validation method was not handling null inputs correctly.
Added proper null checks and exception handling.

Fixes #456
```

```
refactor(database): simplify query generation

Extract common query patterns into utility methods.
Improve code readability and maintainability.
```

## Entrada Esperada

Forneça:

```
/commit-code
---
Branch: feature/oauth2-auth
Message: feat(auth): add OAuth2 authentication
Body: [Descrição detalhada das mudanças]
Issue: #123 (se houver)
Type: feat|fix|refactor|test|docs|style|perf|chore
---
```

Ou deixe em branco para usar detecção automática:
```
/commit-code
```

## Saída Esperada

### 1. Validação Pré-Commit
```
✓ Code quality: GOOD
✓ Tests: 150 passed, 0 failed
✓ Test coverage: 85%
✓ No secrets found
✓ Ready to commit
```

### 2. Informações do Commit
```
Branch: feature/oauth2-auth
Commit Hash: abc123def456
Author: Your Name <email@example.com>
Date: 2025-11-19 22:10:00

Message:
feat(auth): add OAuth2 authentication

Changes:
  4 files changed
  245 insertions(+)
  87 deletions(-)
```

### 3. Próximos Passos
```
✅ Commit realizado com sucesso!

Próximas ações:
1. Fazer push: git push origin feature/oauth2-auth
2. Criar PR: use /create-pull-request
3. Code review e merge
4. Deploy em produção
```

## Boas Práticas

✅ **FAÇA:**
- Commit frequente com mudanças focadas
- Mensagens claras e descritivas
- Testes passando antes de commitar
- Referência a issues relacionadas
- Uma mudança lógica por commit

❌ **NÃO FAÇA:**
- Commits grandes demais
- Mensagens vagas ("fix" ou "update")
- Commitar código quebrado
- Incluir mudanças não relacionadas
- Commitar secrets ou arquivos sensíveis

## Quality Gates

```
✓ Código compila/executa sem erros
✓ Todos os testes passam (100%)
✓ Coverage >= 80%
✓ Sem secrets/credentials expostos
✓ Mensagem de commit clara
✓ Mudanças relevantes e focadas
```

## Instruções para Subagentes

```
Use these subagents sequentially:
- `use subagent java-developer for code validation and preparation`
- `use subagent test-expert for test validation`
- `use subagent security-reviewer for security check`
- `use subagent java-developer for final commit execution`

Each phase must complete before the next starts.
```

## Dicas

1. **Antes de commitar**: Sempre execute `git status` e `git diff`
2. **Mensagem clara**: Seja específico sobre o que foi mudado
3. **Testes**: Garanta que todos os testes passam
4. **Frequência**: Faça commits pequenos e frequentes
5. **Branch**: Use branch descritivo (feature/oauth2, fix/null-pointer, etc)
6. **Próxima ação**: Use `/create-pull-request` para PR

## Depois do Commit

- [ ] Fazer push: `git push origin <branch>`
- [ ] Criar Pull Request: use `/create-pull-request`
- [ ] Aguardar code review
- [ ] Fazer merge quando aprovado
- [ ] Deploy em staging/produção

---

Commit Request:

$ARGUMENTS

(Se deixar em branco, detecta informações automaticamente)
