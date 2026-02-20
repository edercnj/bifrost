---
description: Workflow para criar commits com mensagens semânticas
---

# Commit Workflow

Este workflow guia a criação de commits seguindo o padrão Conventional Commits.

## Passos

1. Verificar o status atual do repositório:

```bash
git status
```

2. Verificar as mudanças detalhadas:

```bash
git diff --stat
```

3. Analisar as mudanças e determinar o tipo de commit:

   - `feat`: Nova funcionalidade
   - `fix`: Correção de bug
   - `docs`: Alterações na documentação
   - `style`: Formatação, sem mudanças de código
   - `refactor`: Refatoração de código
   - `test`: Adição ou correção de testes
   - `chore`: Manutenção, configuração, dependências

4. Adicionar os arquivos ao stage:

```bash
git add .
```

// turbo 5. Criar o commit com mensagem semântica no formato:

```
<tipo>(<escopo opcional>): <descrição curta>

<corpo opcional com mais detalhes>
```

Exemplo:

```bash
git commit -m "docs(architecture): atualiza documentação do Bifrost para Java/Quarkus"
```

## Notas

- Use sempre verbos no imperativo: "adiciona", "corrige", "atualiza"
- Mantenha a primeira linha com no máximo 72 caracteres
- Se necessário, adicione um corpo explicativo após uma linha em branco
