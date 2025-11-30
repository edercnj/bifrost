---
id: ADR-HUGINN-02
title: Uso de Go 1.21, gRPC Interno e ISO8583/TCP Externo
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

O Huginn precisa processar um volume alto de transações simultâneas, com:

- Alta concorrência para lidar com múltiplos sockets ISO8583 abertos.
- Baixa utilização de memória por conexão.
- Contratos binários eficientes tanto com o Sidecar quanto com conectores internos. fileciteturn6file0

Além disso, o acesso a redes de adquirentes segue o padrão de mercado **ISO 8583 sobre TCP**, com requisitos rígidos de framing, timeouts e reuso de sockets.

## Decisão

Adotar a seguinte stack tecnológica para o Huginn:

- **Runtime:** Go 1.21
  - Uso intensivo de goroutines e channels para multiplexar fluxos de pagamento com baixo overhead.
- **Protocolo interno (intra-plataforma):** gRPC / Protobuf
  - Comunicação binária eficiente com o Sidecar e com os Conectores.
- **Protocolo externo (adquirentes):** ISO 8583 / TCP
  - Manutenção de sockets persistentes e multiplexados por conector.

## Consequências

### Positivas

- Go fornece modelo de concorrência adequado para serviços de orquestração de rede intensivos em I/O.
- gRPC simplifica a definição de contratos fortes e multi-idioma com o Sidecar e Conectores.
- Manter ISO8583/TCP como fronteira externa garante compatibilidade com adquirentes legados.

### Negativas

- Dependência em Go exige que times estejam confortáveis com o ecossistema e tooling da linguagem.
- Misturar paradigmas de gRPC e ISO8583 aumenta a complexidade do stack de rede no Huginn e conectores.

## Alternativas Consideradas

- **Runtime em Java ou .NET:** maturidade alta, mas footprint de memória geralmente maior em workloads de alta concorrência simples de rede.
- **REST/JSON para comunicação interna:** flexível, porém menos eficiente em latência e tamanho de payload comparado ao gRPC.

## Referências

- gRPC — documentação oficial e práticas de alto throughput.
- Especificação ISO 8583 para mensageria financeira.
- Boas práticas de serviços de rede em Go (net/http, net.Conn, context).
