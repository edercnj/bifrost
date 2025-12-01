---
description: Projetar ou evoluir modelo de dados para um domínio/feature do Bifrost (Yugabyte/Postgres)
argument-hint: [dominio-ou-feature]
---

# /design-database — Desenhar modelo de dados (Bifrost)

Use este comando quando uma feature impactar a camada de dados e for necessário projetar ou revisar o schema.

Se `$ARGUMENTS` não estiver vazio, trate-o como nome do domínio/feature (ex.: `payments`, `chargeback`, `conciliação`)
e peça detalhes como volume esperado, padrões de leitura/escrita e requisitos de consistência.

## Objetivo

1. Propor tabelas, colunas, constraints e índices alinhados ao domínio.
2. Sugerir queries principais e como integrá-las via `sqlc` no Go.
3. Pensar em particionamento/sharding e impacto em performance.
4. Ajudar a planejar migrations e estratégia de evolução de schema.

## Orquestração sugerida

- `database-bifrost`: liderar modelagem relacional e índices.
- `architect-bifrost`: garantir alinhamento com bounded contexts e fluxos.
- `backend-go-bifrost`: alinhar modelo aos repositórios e casos de uso.
- `tests-bifrost`: propor testes de integração para validar operações críticas.

Estruture a saída com:

- **Modelo proposto** (tabelas, campos, relacionamentos)
- **Índices e rationale**
- **Queries principais (SQL)**
- **Migrations sugeridas**
- **Riscos / pontos de atenção**
