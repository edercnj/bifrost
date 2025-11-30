---
id: ADR-HUGINN-03
title: Aggregated Context Fetch (GetPaymentContext) ao Invés de N+1 Consultas
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

Para autorizar um pagamento, o Huginn precisa de múltiplas informações de contexto:

- Merchant, Device, Terminais, Rotas de Adquirentes.
- Regras de negócio, limites, configurações específicas.

Uma abordagem ingênua faria várias chamadas ao Sidecar (ou ao banco) para cada tipo de dado, criando um padrão de **N+1 Requests**, aumentando latência e carga no data plane. fileciteturn6file0

## Decisão

Adotar o padrão **Aggregated Context Fetch**:

- O Huginn realiza uma única chamada `GetPaymentContext` para o Sidecar.
- O Sidecar agrega na RAM todas as informações necessárias (merchant, device, rotas, etc.) e devolve em um único payload.
- O Huginn processa toda a lógica de negócio em memória com base nesse contexto consolidado.

## Consequências

### Positivas

- Redução significativa da latência da fase de leitura de contexto.
- Menor pressão sobre o data plane (Sidecar / banco), com menos round-trips.
- Contrato de contexto único facilita evolução e testes da lógica de negócio.

### Negativas

- O payload de contexto pode crescer em tamanho; precisa ser modelado com cuidado para não se tornar excessivo.
- Alterações de dados necessários exigem evolução do contrato `GetPaymentContext`.

## Alternativas Consideradas

- **Várias chamadas por entidade (merchant, device, rota):** flexível, porém com pior latência e maior acoplamento do Huginn aos detalhes de dados.
- **Cache interno no Huginn:** mitigaria parte do custo, mas contradiz a decisão de mantê-lo stateless e delegar cache ao Sidecar.

## Referências

- Padrão de agregação de consultas em APIs (GraphQL-like, BFF patterns).
- Princípios de redução de round-trips em sistemas distribuídos (latency-aware design).
