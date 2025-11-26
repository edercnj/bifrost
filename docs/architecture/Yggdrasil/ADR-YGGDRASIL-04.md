---
id: ADR-YGGDRASIL-04
title: Read-Your-Own-Writes via Sidecar Projector e L1 Cache em Memória
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Huginn Team" ]
---

## Contexto

No modelo de Event Sourcing, eventos são gravados em um *Journal* e projeções são derivadas desses eventos. Ler o estado atualizado imediatamente após uma escrita pode envolver:

- Nova consulta ao banco, com latência de rede.
- Potenciais efeitos de replicação assíncrona.

Para garantir **Read-Your-Own-Writes** com baixa latência, é desejável que a leitura logo após a escrita reflita o novo evento, mesmo que a projeção ainda não tenha sido materializada de forma tradicional.

O Yggdrasil define o Sidecar como um **Projector em tempo real**, mantendo o estado mais recente em um cache L1 em memória. fileciteturn11file0

## Decisão

Definir que:

- O Huginn publica eventos via `PublishEvent` (gRPC) para o Sidecar.
- Ao receber um evento novo, o Sidecar:
  - Persiste o evento no Journal (YugabyteDB).
  - Aplica imediatamente o evento à projeção in-memory correspondente (cache L1).
- Quando o Huginn chama `GetProjection` logo em seguida:
  - O Sidecar retorna o estado consolidado diretamente da RAM, sem round-trip ao banco, garantindo *Read-Your-Own-Writes*.

## Consequências

### Positivas

- Latência mínima para leitura após gravação (ideal para fluxos síncronos com APIs do SDK).
- Evita queries extras no banco para reconstruir estado recém-atualizado.
- Mantém o modelo de Event Sourcing, com a projeção derivada dos eventos.

### Negativas

- Aumenta o consumo de memória no Sidecar para manter projeções de streams ativos.
- Exige implementação cuidadosa de lógica de redução (reduce) de eventos, incluindo handling de concorrência/versão.

## Alternativas Consideradas

- **Consultar sempre o banco após publicar evento**: mais simples, porém com maior latência e risco de não ver imediatamente o novo evento em cenários de replicação.
- **Materializar projeções em tabelas auxiliares no banco**: continua útil, mas não elimina a necessidade de cache L1 para os caminhos mais quentes.

## Referências

- Conceitos de Event Sourcing e Projeções (CQRS).
- Padrões de *Read-Your-Own-Writes* em sistemas distribuídos.
