---
id: ADR-HUGINN-05
title: Fluxo de Autorização Zero-Latency com Resposta após Aceite do Sidecar (Write-Behind)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Pagamentos presenciais têm uma expectativa forte de resposta rápida para o usuário (poucos segundos), enquanto o sistema de persistência distribuída pode ter:

- Latência maior para gravação durável.
- Múltiplas etapas (Journal + projeções + replicação). fileciteturn6file0

Se o Huginn aguardar a escrita síncrona completa no banco distribuído antes de responder ao SDK, a experiência do cliente pode ser degradada.

## Decisão

Definir o fluxo de autorização do Huginn como **Zero-Latency-Oriented**, em que:

1. Huginn recebe a requisição do SDK.
2. Consulta contexto via `GetContext` (Sidecar).
3. Chama a adquirente e obtém `OK`.
4. Envia `AppendEvent(AUTHORIZED)` ao Sidecar.
5. Assim que o Sidecar responde **202 Accepted** (event enfileirado/escrita em progresso), o Huginn responde **200 OK** ao SDK.

A gravação durável no banco ocorre em **write-behind**, gerenciada pelo Sidecar, que também atualiza o cache L1.

## Consequências

### Positivas

- Otimiza a experiência do cliente, reduzindo o tempo total até a aprovação.
- Mantém a orquestração rápida, enquanto o data plane cuida da durabilidade.
- Explora o fato de que adquirentes já mantêm controle próprio de autorização e compensação.

### Negativas

- Pequena janela de risco na qual o cliente já recebeu aprovação, mas a escrita no banco pode falhar; mitigada por mecanismos de retry e SiP.
- Exige cuidado no desenho de compensações (ex.: reversais, conciliações) para lidar com falhas posteriores ao 202.

## Alternativas Consideradas

- **Esperar escrita síncrona completa no banco:** mais seguro do ponto de vista de durabilidade imediata, porém pior em latência.
- **Responder antes de chamar o Sidecar:** inseguro, pois não garante sequer que o evento chegou ao data plane.

## Referências

- Padrões de _write-behind_ e _async durability_ em sistemas distribuídos.
- Discussões de UX vs durabilidade em pagamentos (autorização vs captura vs compensação).
