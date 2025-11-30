---
description: Criar nome de branch padronizado para feature, bugfix ou refactor no fluxo Bifrost
argument-hint:  [feature-type] [feature-id]
---

# /create-branch — Sugerir branch para trabalho (Bifrost)

Use este comando para criar um nome de branch consistente com o workflow do Bifrost.

- Trate `$1` como **feature-id** (ex.: `PAY-1234`, `123`, `LED-98`).
- Trate `$2` como **tipo** (ex.: `feature`, `fix`, `refactor`, `chore`).

Se algum dos argumentos estiver faltando, pergunte explicitamente ao usuário.

## Objetivo

1. Criar uma branch com o nome padronizado no formato:

   - `<type>/<feature-id>`
     Ex.:
   - `feature/PAY-1234`
   - `fix/123`
   - `refactor/LED-98`

2. Gerar o comando Git correspondente, por exemplo:

```bash
git checkout -b $2/$1
```

3. Executar o comando Git.

```bash
git checkout -b $2/$1
```
