---
description: Enviar a branch atual para o repositório remoto usando o padrão do workflow Bifrost
argument-hint:  [feature-id] [feature-type]
---

# /push-branch — Publicar branch no repositório remoto (Bifrost)

Use este comando para enviar a branch atual para o repositório remoto seguindo o fluxo padrão do Bifrost.

- `$1` pode ser o **feature-id** (ex.: `PAY-1234`, `123`, `LED-98`).
- `$2` pode ser o **tipo** (ex.: `feature`, `fix`, `refactor`, `chore`).

Esses argumentos são opcionais — servem apenas para validação caso o usuário deseje confirmar que está empurrando a branch correta.

Se os argumentos forem fornecidos e não coincidirem com o padrão da branch atual, peça confirmação explícita ao usuário antes de executar.

## Objetivo

1. Identificar automaticamente a branch atual.
2. Validar opcionalmente se seu nome segue o padrão `<type>/<feature-id>`.
3. Realizar o push remoto criando a branch caso ela ainda não exista no repositório remoto.

## Comando Git resultante

```bash
git push -u origin $(git branch --show-current)
```
