---
id: ADR-YGGDRASIL-01
title: Yggdrasil como Data Mesh Global baseado em Sidecar Data Plane
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Bifrost Platform Team" ]
---

## Contexto

A plataforma Bifrost precisa de um plano de dados global que:

- Permita distribuir dados entre múltiplos *Infrastructure Stamps* (clusters) sem expor a complexidade física para os serviços de negócio.
- Padronize acesso a dados para leitura/escrita em um modelo de Event Sourcing.
- Suporte cenários multi-cloud/multi-cluster com o mínimo possível de acoplamento à topologia física.

Abordagens tradicionais (cada serviço abrindo conexão direta ao banco, com string de conexão e *credentials* embutidos) geram:

- Alto acoplamento entre aplicação e topologia do banco (host, porta, shard).
- Super explosão de conexões em cenários de microserviços.
- Dificuldade de introduzir cache, roteamento inteligente e SiP (Stand-in Processing) de forma consistente.

O documento do Yggdrasil define uma abordagem de **Data Mesh** onde todo acesso ao banco é feito via um **Sidecar Data Plane**, rodando junto ao Huginn e expondo uma API gRPC em `localhost`. fileciteturn11file0

## Decisão

Adotar o **Yggdrasil como Data Mesh global**, com as seguintes premissas:

- A aplicação de negócio (Huginn) **nunca** abre conexão TCP direta ao banco de dados.
- Todo acesso a dados é feito via um **Sidecar Yggdrasil** local (gRPC sobre localhost).
- O Sidecar encapsula:
  - Pool de conexões.
  - Roteamento físico entre shards / tablets.
  - Cache de leitura e projeções em memória.
  - Mecanismos de SiP (buffer em disco local).
  - Segurança (mTLS, credenciais de banco).

## Consequências

### Positivas

- Desacopla completamente a aplicação da topologia física do banco.
- Permite padronizar cross-cutting concerns de dados (pooling, cache, roteamento, segurança) em um único componente.
- Facilita evolução do plano de dados (troca de banco, mudança de sharding) sem impacto no código do Huginn.

### Negativas

- Introduz uma camada adicional (Sidecar) no caminho de dados, que precisa ser altamente performática e confiável.
- Aumenta a complexidade operacional (deploy, observabilidade e debugging da dupla Huginn + Sidecar).

## Alternativas Consideradas

- **Driver tradicional em cada serviço**: mais simples no curto prazo, porém muito mais acoplado e difícil de governar em escala.
- **Gateway de dados centralizado (Data API única)**: reduziria responsabilidades no Sidecar, mas adicionaria mais latência de rede e um *choke point* central.

## Referências

- Conceitos de *Sidecar Pattern* e *Data Mesh* em arquiteturas modernas.
- Práticas de uso de proxies locais (Envoy, Sidecar) como plano de dados em service meshes.
