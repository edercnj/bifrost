---
id: ADR-YGGDRASIL-11
title: Stand-in Processing (SiP) com Buffer em Disco e StatefulSet para Resiliência
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "SRE Team" ]
---

## Contexto

Falhas temporárias do banco de dados não podem causar queda imediata total das operações de pagamento. Entretanto:

- Nem sempre é possível garantir disponibilidade do banco em 100% do tempo.
- É desejável ter um modo de operação degradado que permita receber requisições e armazená-las para posterior drenagem.

O Yggdrasil define o **Stand-in Processing (SiP)**, em que o Sidecar:

- Entra em estado *DEGRADED* ao detectar falhas de banco.
- Persiste requisições de escrita em um buffer local (PVC).
- Drena o buffer quando o banco volta a ficar saudável.

Esse mecanismo exige o uso de **StatefulSets** para garantir identidade e armazenamento estáveis. fileciteturn11file0

## Decisão

Definir que:

- O pod de aplicação (`Huginn + Sidecar`) roda como **StatefulSet**:
  - Identidade estável (ex.: `huginn-0`).
  - PVC persistente montado, onde o Sidecar escreve o *SiP Buffer*.
- O Sidecar implementa uma máquina de estados com transições claras (`HEALTHY`, `DEGRADED`, `DRAINING`):
  - Em `DEGRADED`, grava eventos no buffer de disco e responde 202 Accepted.
  - Em `DRAINING`, lê lote a lote do buffer e grava no banco, até esvaziar.

## Consequências

### Positivas

- Mantém o sistema operacional em modo degradado, em vez de indisponível, em falhas transitórias de banco.
- O uso de StatefulSet + PVC garante que, mesmo após restart, o Sidecar possa continuar drenando o buffer pendente.

### Negativas

- Introduz complexidade no tratamento de falhas (reordenação, idempotência, backpressure).
- Existe risco de perda de buffer em caso de falhas catastróficas de armazenamento local.

## Alternativas Consideradas

- **Simplesmente retornar erro em qualquer falha de banco**: reduz complexidade, mas piora a experiência em cenários de instabilidade temporária.
- **Persistir o buffer em outro armazenamento remoto**: adicionaria mais dependências e latência ao caminho de fallback.

## Referências

- Padrões de *Circuit Breaker* e *Queueing* em sistemas resilientes.
- Boas práticas para StatefulSets e uso de PVCs em Kubernetes.
