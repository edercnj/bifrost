---
id: ADR-MUNINN-01
title: Muninn como Smart SDK Único e Porta Oficial de Entrada da Plataforma
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

A plataforma Bifrost precisa de um ponto de entrada único para todos os clientes (mobile, POS e backends), garantindo:

- Comportamento consistente de roteamento.
- Implementação homogênea de segurança.
- Evolução coordenada entre SDK, Heimdall e Huginn.

Sem um SDK oficial, cada integrador tenderia a implementar sua própria lógica de chamadas HTTP, timeouts, retries e segurança, o que levaria a uma superfície de bugs e inconsistências enorme.

O documento Muninn define o Muninn como **"Smart SDK"** multi-plataforma (Kotlin, Swift, C++, Java, .NET, Node.js, Go) e o descreve como **a única porta de entrada para a plataforma Bifrost**.

## Decisão

Definir o **Muninn** como:

- **Smart SDK oficial** da plataforma Bifrost, de uso obrigatório para integrações suportadas.
- **Única porta de entrada** para chamadas de autorização, confirmação e cancelamento de pagamento.
- Responsável por implementar:
  - Client-Side Load Balancing (CSLB).
  - Segurança na borda (mTLS, validação de topologia, panToken opaco).
  - Idempotência de requisições.

## Consequências

### Positivas

- Centraliza a complexidade de roteamento e resiliência em um componente versionado e testado.
- Reduz a variabilidade de comportamento entre integrações (menos “cada cliente faz de um jeito”).
- Facilita a introdução de novas estratégias de failover, segurança e telemetria sem mudanças em todos os clientes.

### Negativas

- Adoção obrigatória do SDK pode ser vista como restritiva por alguns integradores avançados.
- Requer manter versões em múltiplas plataformas em relativa sincronia.

## Alternativas Consideradas

- **Apenas documentação HTTP/REST** para que clientes implementem sua própria lógica: mais flexível, porém muito mais difícil de garantir consistência e segurança.
- **Vários SDKs não oficiais mantidos por terceiros**: aumentaria a entropia e dificultaria o suporte de produção.

## Referências

- Padrões de Smart SDK em gateways de pagamento e plataformas de nuvem.
- Boas práticas de Developer Experience (DX) em plataformas transacionais.
