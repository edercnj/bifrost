# Create Branch - Criar Nova Branch para Feature

Crie uma branch padronizada para sua feature usando Feature ID (string, máx 30 caracteres)
A feature ID está descrita no arquivo de história de usuário no campo **ID:**.

## Objetivo

Criar uma branch seguindo padrão profissional: `<type>/<feature-id>`

- Exemplo: `feature/PROJ-123` ou `feature/123`

## Quando Usar

- Antes de implementar uma nova feature
- Quando vai corrigir um bug
- Para organizar seu workflow de desenvolvimento
- Sempre que começar um novo trabalho

## Tipos de Branch com Exemplos

### Feature Branch (Feature Nova)

```bash
# Simples
claude /create-branch --feature-id=123 --type=feature
# Resultado: feature/123
```

### Fix Branch (Bug Fix)

```bash
# Simples
claude /create-branch --feature-id=789 --type=fix
# Resultado: fix/789
```

### Refactoring Branch

```bash
# Simples
claude /create-branch --feature-id=202 --type=refactor
# Resultado: refactor/202
```

### Documentation Branch

```bash
# Simples
claude /create-branch --feature-id=101 --type=docs
# Resultado: docs/101
```

## Processo de Criação de Branch

### Phase 1: Validação (Sequential)

- **Java Developer**:
  - Validar que está no repositório correto
  - Verificar que branch não já existe
  - Validar nome da branch (padrão e comprimento)
  - Confirmar que está atualizado com main/develop

### Phase 2: Criação de Branch (Sequential)

- **Java Developer**:
  - Criar branch local
  - Configurar tracking com remote (opcional)
  - Validar que branch foi criada
  - Reportar informações da branch

### Phase 3: Documentação (Sequential)

- **Java Developer**:
  - Criar commit inicial com informações da feature
  - Ou deixar branch limpa pronta para começar

## Entrada Esperada

**Novo: Um parâmetros obrigatórios!**

### ✅ Formato Correto

```bash
claude /create-branch --feature-id=<FEATURE_ID> --type=<TYPE>
```

**Parâmetros**:

- `<FEATURE_ID>`: String até 30 caracteres (ex: 123, PROJ-123, FEAT-001)
- `<TYPE>`: Tipo da branch (ex: feature, fix, refactor, docs)

### Exemplos Corretos ✅

```bash

claude /create-branch --feature-id=101 --type=feature
# Branch criada: feature/101
```

## Validações Obrigatórias

```bash
✓ Feature ID fornecido (obrigatório)
✓ Feature ID até 30 caracteres
✓ Feature ID sem espaços ou caracteres inválidos
✓ Feature TYPE fornecido (obrigatório)
✓ Feature TYPE com até 20 caracteres
✓ Feature TYPE sem espaços ou caracteres inválidos

✗ Se Feature ID > 30 caracteres:
  "ERRO: Feature ID deve ter no máximo 30 caracteres.
   Atual: XX caracteres"

✗ Se Feature ID contém espaços:
  "ERRO: Feature ID não deve conter espaços"

✗ Se Feature TYPE contém espaços:
  "ERRO: Feature TYPE não deve conter espaços"

✗ Se Feature TYPE inválido:
  "ERRO: Feature TYPE inválido"

✗ Se Feature TYPE > 20 caracteres:
  "ERRO: Feature TYPE deve ter no máximo 20 caracteres"
```

## Saída Esperada

### 1. Validação

```bash
✓ Feature ID válido: "PROJ-123" (7 caracteres)
✓ Repositório válido
✓ Branch "feature/PROJ-123" não existe
✓ Atualizado com main
✓ Pronto para criar branch
```

### 2. Branch Criada com Sucesso

```bash
✅ Branch criada com sucesso!

Branch: feature/PROJ-123
Type: feature
Feature ID: PROJ-123
Remote Tracking: origin/feature/PROJ-123

Status:
  Local: ✓ Created
  Remote: ✓ Configured
  Checkout: ✓ Already on new branch

Próximo: /implement-feature PROJ-123
```

### Validações Estritas

**Feature ID (Obrigatório)**:

- Tipo: String (não apenas números)
- Máximo: 30 caracteres
- Permite: Letras, números e hífens (ex: 123, PROJ-123, USER-001)
- Proíbe: Espaços, caracteres especiais (@, #, !, etc)

### Processamento

```bash
1. ✓ Validar Feature ID: "PROJ-123"
   - Tipo: String ✓
   - Comprimento: 8 caracteres ✓ (máx 30)
   - Sem espaços ✓
   - Caracteres válidos ✓
2. ✓ Validar TYPE: "feature"
   - Tipo: String ✓
   - Comprimento: 8 caracteres ✓ (máx 20)
   - Sem espaços ✓
   - Caracteres válidos ✓
3. ✓ Criar branch local
4. ✓ Configurar remote tracking
```

==

## Quality Gates

```bash
✓ Repositório válido
✓ Branch não existe
✓ Atualizado com main
✓ Nome segue padrão
✓ Comprimento válido
✓ Feature ID único
```

## Instruções para Subagentes

```bash
Use this subagent sequentially:
- `use subagent backend-go-bifrost for validation and creation`

The process is simple and single-phase.
```
