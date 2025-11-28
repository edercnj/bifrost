---
id: ADR-HUGINN-04
title: Adoção de Event Sourcing no Huginn com APPEND de Fatos e Projeções no Sidecar
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

No domínio de pagamentos, é essencial:

- Manter trilha de auditoria completa de cada transação.
- Permitir reprocessamento de eventos (chargeback, conciliação, disputas).
- Evitar inconsistências de estado causadas por múltiplas atualizações destrutivas.

Um modelo de UPDATE/DELETE direto de estado dificulta reconstrução precisa de histórico. fileciteturn6file0

## Decisão

Adotar **Event Sourcing** no Huginn, com as seguintes características:

- O Huginn não grava **estado** (como saldo ou status final) diretamente.
- Ele grava **fatos** em forma de eventos imutáveis, via chamada `AppendEvent` ao Sidecar, por exemplo:
  - `AUTHORIZED`
  - `DECLINED`
  - `REVERSED`
- O Sidecar, por sua vez, é responsável por:
  - Persistir os eventos no Journal.
  - Manter projeções (ex.: saldo, últimas transações) em cache e/ou estruturas otimizadas de leitura.

## Consequências

### Positivas

- Trilha de auditoria completa e reprocessável.
- Huginn permanece focado em orquestração e decisão, delegando persistência e projeção ao data plane.
- Permite evolução das projeções sem quebrar as decisões já registradas (replay de eventos).

### Negativas

- Introduz complexidade conceitual (eventos e projeções) para desenvolvedores.
- Exige infraestrutura confiável de Journal e projecções (Yggdrasil Sidecar + banco distribuído).

## Alternativas Consideradas

- **CRUD tradicional com UPDATE/DELETE:** mais simples, porém com rastreabilidade menor e difícil reprocessamento.
- **Log de eventos apenas para auditoria, com escrita principal em modelo CRUD:** adiciona redundância conceitual e risco de divergência entre log e estado.
 
## Referências

- Greg Young — conceitos de Event Sourcing e CQRS.
- Martin Fowler — artigos sobre Event Sourcing.
- Martin Kleppmann — _Designing Data-Intensive Applications_ (capítulos de logs e streams).
