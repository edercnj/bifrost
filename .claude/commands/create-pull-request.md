# Create Pull Request - Criar PR Estruturado no GitHub

Crie um Pull Request profissional com descrição detalhada e linkedagem de issues.

## Objetivo

Criar um Pull Request bem documentado que facilite code review e integração com o repositório.

## Quando Usar

- Após fazer commit com `/commit-code`
- Quando feature/bugfix está pronta para review
- Quando quer solicitar code review da equipe
- Sempre antes de fazer merge para main/develop

## Processo de Criação de PR

### Phase 1: Validação Pré-PR (Sequential)

- **Java Developer**:
  - Verificar que branch está atualizado com main/develop
  - Validar que todos os commits estão presentes
  - Confirmar que código está limpo
  - Gerar summary das mudanças

- **Backend Developer**:
  - Revisar design das mudanças
  - Validar impacto em arquitetura
  - Verificar integração com sistema
  - Documentar mudanças de API/database se houver

### Phase 2: Preparação de PR (Sequential)

- **Java Developer**:
  - Coletar informações do branch
  - Gerar título descritivo
  - Gerar descrição detalhada
  - Identificar reviewers apropriados
  - Ligar issues relacionadas

### Phase 3: Análise de Impacto (Parallel)

- **Test Expert**:
  - Confirmar cobertura de testes
  - Listar testes adicionados
  - Validar que não há testes falhando
  
- **Security Reviewer**:
  - Revisar segurança das mudanças
  - Verificar se há vulnerabilidades
  - Listar considerações de segurança

### Phase 4: Criação de PR (Sequential)

- **Java Developer**:
  - Executar `git push origin <branch>`
  - Criar PR via GitHub (manual ou via API)
  - Adicionar labels apropriadas
  - Requestar reviewers
  - Adicionar ao projeto/milestone se houver

## Formato de PR

### Título (30-50 caracteres)

```
[feat] Add OAuth2 authentication
[fix] Resolve NullPointerException in UserService
[refactor] Simplify database queries
```

### Descrição

```
## O que foi mudado?
Breve descrição das alterações.

## Por que?
Justificativa e contexto das mudanças.
Por que essa solução foi escolhida.

## Como testar?
Passos para validar as mudanças:
1. [passo 1]
2. [passo 2]
3. [passo 3]

## Checklist
- [x] Código seguindo SOLID principles
- [x] Testes unitários adicionados
- [x] Documentação atualizada
- [x] Sem breaking changes
- [x] Performance validada
- [x] Segurança revisada

## Issues Relacionadas
Closes #123
Related to #456

## Screenshots (se aplicável)
[screenshots aqui]

## Notas adicionais
[outras informações relevantes]
```

## Entrada Esperada

Forneça:

```
/create-pull-request
---
Branch: feature/oauth2-auth
Title: Add OAuth2 authentication
Description: [descrição detalhada]
Target: main (ou develop)
Reviewers: @user1, @user2
Labels: feature, auth, documentation
Issues: #123, #456
---
```

Ou deixe em branco para usar automático:
```
/create-pull-request
```

## Saída Esperada

### 1. Validação Pré-PR
```
✓ Branch atualizado com main
✓ Commits validados
✓ Código limpo e formatado
✓ Testes: 150 passed (85% coverage)
✓ Segurança: OK
✓ Pronto para PR
```

### 2. Informações do PR
```
PR Title: feat(auth): Add OAuth2 authentication
Branch: feature/oauth2-auth → main
Commits: 5 commits
Changes: 4 files changed, 245 insertions(+), 87 deletions(-)

Labels: feature, auth, documentation
Reviewers: @user1, @user2
Linked Issues: #123, #456

PR URL: https://github.com/seu-repo/pull/789
```

### 3. Resumo
```
✅ Pull Request criado com sucesso!

URL: https://github.com/seu-repo/pull/789
Status: Ready for review

Próximas ações:
1. Aguardar code review
2. Resolver comentários se houver
3. Fazer merge quando aprovado
4. Deploy em produção
```

## Boas Práticas de PR

✅ **FAÇA:**
- Descrição clara e detalhada
- Título conciso e descritivo
- Ligar issues relacionadas
- Adicionar labels apropriadas
- Mencionar reviewers
- Descrever como testar
- Incluir screenshot/gif se visual
- Atualizar com feedback do review

❌ **NÃO FAÇA:**
- PR muito grande (quebrar em multiple PRs)
- Descrição vaga ou incompleta
- Esquecer de testar antes
- Ligar issues não relacionadas
- Aprovar sua própria PR
- Ignorar comentários do review
- Merging sem aprovação

## Quality Gates para PR

```
✓ Título descritivo (30-50 caracteres)
✓ Descrição clara e completa
✓ Testes passando (100%)
✓ Coverage >= 80%
✓ Sem conflitos com main/develop
✓ Code review aprovado
✓ CI/CD passing
✓ Issues linkedadas
```

## Templates de Descrição

### Para Feature
```
## O que foi implementado?
Nova funcionalidade de autenticação OAuth2.

## Por que?
Melhorar segurança e permitir login social.

## Como testar?
1. Fazer login com Google/GitHub
2. Validar que token é gerado
3. Fazer logout e re-login

## Issues
Closes #123
```

### Para Bug Fix
```
## Qual era o problema?
NullPointerException em UserService.validateEmail()

## Como foi resolvido?
Adicionado null check e proper exception handling.

## Como testar?
1. Registrar com email nulo
2. Validar que retorna 400 Bad Request
3. Registrar com email válido (deve funcionar)

## Issues
Fixes #456
```

### Para Refactoring
```
## O que foi refatorado?
Queries ao banco de dados foram consolidadas.

## Por que?
Melhorar performance e manutenibilidade.

## Impacto?
- Performance: 30% mais rápido
- Legibilidade: muito melhor
- Testes: todos passando

## Issues
Related to #789
```

## Instruções para Subagentes

```
Use these subagents sequentially:
- `use subagent java-developer for branch validation and preparation`
- `use subagent backend-developer for impact analysis`
- `use subagent test-expert for test validation`
- `use subagent security-reviewer for security analysis`
- `use subagent java-developer for PR creation`

Each phase must complete before next starts.
```

## Dicas

1. **Depois de commit**: Execute `/create-pull-request` imediatamente
2. **Descrição**: Seja específico e completo
3. **Reviewers**: Adicione pessoas certas para review
4. **Testes**: Garanta que CI/CD passa antes de PR
5. **Feedback**: Responda comentários do review prontamente
6. **Frequência**: Um PR por feature/bugfix completo

## Após Criar PR

- [ ] Enviar mensagem à equipe notificando PR
- [ ] Aguardar code review
- [ ] Resolver comentários/sugestões
- [ ] Fazer re-review se necessário
- [ ] Merge quando aprovado
- [ ] Deploy quando apropriado
- [ ] Comunicar status da feature

## Workflow Completo

```
1. Implementar feature          → /implement-feature
2. Fazer commit                 → /commit-code
3. Fazer push                   → git push origin <branch>
4. Criar PR                     → /create-pull-request
5. Code review                  → Equipe faz review
6. Merge                        → GitHub merge
7. Deploy                       → CI/CD pipeline
8. Pronto em produção! ✅
```

---

Pull Request Request:

$ARGUMENTS

(Se deixar em branco, detecta informações automaticamente)
