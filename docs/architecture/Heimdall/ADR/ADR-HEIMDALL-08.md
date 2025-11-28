---
id: ADR-HEIMDALL-08
title: Uso de Jitter e Exponential Backoff no Fallback para Evitar Thundering Herd
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Em um cenário de falha massiva da CDN, milhões de dispositivos podem tentar, simultaneamente, consultar os Seed Nodes ou endpoints de fallback. Sem controle, isso cria um **“thundering herd”** que pode derrubar os Seeds, agravando o incidente. fileciteturn5file0L258-L302

## Decisão

Padronizar no SDK o uso combinado de:

- **Jitter Aleatório:** antes de chamar um Seed Node, o SDK deve aguardar um tempo aleatório (ex.: 0–5000ms).
- **Exponential Backoff:** em caso de falha no Seed, o SDK deve aplicar backoff exponencial (2s, 4s, 8s, ... até um máximo) com jitter em cada tentativa. fileciteturn5file0L258-L302

Essa lógica é representada explicitamente nos diagramas de fluxo do Heimdall.

## Consequências

### Positivas

- Espalha no tempo as tentativas de reconexão, impedindo picos instantâneos de carga nos Seeds.
- Aumenta a chance dos Seed Nodes se manterem estáveis durante incidentes.
- Cria um comportamento previsível e normatizado em todos os SDKs.

### Negativas

- Pode aumentar o tempo de recuperação individual de um dispositivo em incidentes severos (loops de backoff prolongados).
- Precisa ser cuidadosamente configurado para não gerar backoffs excessivos em cenários de falhas breves.

## Alternativas Consideradas

- **Tentativas imediatas e frequentes sem jitter:** claramente arriscado, levando a DDoS autoinfligido.
- **Timeout fixo sem backoff:** não se adapta bem a diferentes níveis de saturação de infraestrutura.

## Referências

- Google SRE Book — seções sobre _exponential backoff_ e _jitter_ em clientes.
- Práticas de retry resiliente em gRPC/HTTP.
