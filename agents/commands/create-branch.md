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

## 0. Fazer o checkout para a branch `main`

```bash
git checkout main
```

## 1. Fazer o pull para garantir que a branch `main` esteja atualizada

```bash
git pull origin main
```

## 2. Criar uma branch com o nome padronizado

- `<type>/<feature-id>`

Ex.:

- `feature/PAY-1234`
- `fix/123`
- `refactor/LED-98`

## 3. Gerar o comando Git correspondente

```bash
git checkout -b $2/$1
```

## 4. Executar o comando Git

```bash
git checkout -b $2/$1
```
