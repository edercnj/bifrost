# Visão Geral de Ambientes

Este documento centraliza os ambientes do Bifrost e como eles se relacionam ao código e à infraestrutura como código (IaC).

## Tabela de Ambientes

| Ambiente | Propósito | Tráfego real | Dados sensíveis | Infra owner | App owner | Região/Conta | Backend do state | CI associado |
| :------- | :-------- | :----------- | :-------------- | :---------- | :-------- | :------------| :--------------- | :----------- |
| Local    | Desenvolvimento individual com mocks (LocalStack/MinIO) | Não | Não | Eng. | Eng. | workstation | State local | N/A |
| Dev      | Integração entre times; validação funcional | Não | Baixo (dados sintéticos) | SRE/Eng. | Eng. | definir | definir (S3/remote) | GitHub Actions (ci-*) |
| Staging  | Pré-produção, ensaios operacionais | Parcial (shadow/cópias mascaradas) | Médio | SRE | Eng./Ops | definir | definir (S3/remote) | GitHub Actions (ci-*) |
| Prod     | Tráfego de clientes | Sim | Alto | SRE | Ops/Eng. | definir | definir (S3/remote) | GitHub Actions (ci-*) |

> Substitua os campos `definir` com conta/região e backend de state reais (ex.: bucket remoto com locking).

## Fontes de Verdade
- Código de aplicação: `src/<componente>/`.
- Infraestrutura: `infra/terraform/modules/*` e ambientes em `infra/terraform/envs/<env>/`.
- Documentação de arquitetura: `docs/architecture/<Componente>/`.
- Catálogo de ADRs: `docs/architecture/<Componente>/ADR/`.
- Backlog e requisitos: `docs/stories/<Domínio>/`.

## Ciclo de Promoção (sugerido)
1. Local: desenvolvimento + testes rápidos (compose + terraform validate + go test).
2. Dev: integração de branches; testes funcionais e smoke (plan/validate).
3. Staging: ensaios de operação, observabilidade e segurança; dry-run de migrações.
4. Prod: tráfego real; mudanças apenas após passar por Dev e Staging.

## Convenções
- Tags mínimas em recursos: `environment`, `bounded_context`, `service_name`.
- Separar estados por ambiente; não reutilizar workspaces para isolar ambientes distintos.
- Mocks e dados sintéticos somente em Local/Dev; mascaramento obrigatório antes de copiar dados para Staging.
