---
id: ADR-YGGDRASIL-03
title: Location Transparency através de Topologia gerenciada e Sidecar-Aware
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team", "Heimdall Team" ]
---

## Contexto

Em um ambiente multi-stamp/multi-shard, a localização física dos dados (qual cluster, qual shard) muda ao longo do tempo, conforme:

- Migrações de tenants.
- Criação de novos Stamps.
- Operações de manutenção pelo Sindri.

Expor detalhes de topologia (host, shard, senha) diretamente para os serviços aumentaria o acoplamento e forçaria *redeploys* a cada mudança de roteamento.

O Yggdrasil estabelece o princípio de **Location Transparency**: a aplicação não deve conhecer IPs ou shards, apenas o Sidecar e o Control Plane dominam essas informações. fileciteturn11file0

## Decisão

Definir que:

- A aplicação Huginn nunca recebe strings de conexão ou nomes de shard.
- O **Sidecar** mantém um mapa de topologia, recebido em modo *Push* do Control Plane (Heimdall/Yggdrasil Controller).
- Quando um tenant ou merchant é migrado de um shard ou Stamp para outro:
  - O Control Plane atualiza os metadados de topologia no cluster global.
  - Essa mudança é propagada aos Sidecars (via CDC/xCluster + broadcast).
  - O Sidecar altera o roteamento sem exigir restart ou reconfiguração do Huginn.

## Consequências

### Positivas

- Permite movimentar dados (migrar tenants, reequilibrar shards) sem alterar a aplicação.
- Reduz o risco de erros de configuração de strings de conexão ou credenciais.
- Simplifica o rollout de novos Stamps em uma região.

### Negativas

- Exige uma camada de controle robusta e confiável para manter a topologia atualizada em todos os Sidecars.
- Debug de problemas de roteamento passa a exigir visibilidade sobre o mapa de topologia interno do Sidecar.

## Alternativas Consideradas

- **Configurar strings de conexão diretamente no Huginn (por tenant)**: extremamente frágil e não escalável.
- **Resolver topologia via DNS apenas**: ajudaria parcialmente, mas não cobriria sharding por tenant de forma eficiente.

## Referências

- Conceito de *Location Transparency* em sistemas distribuídos.
- Padrões de *Service Discovery* e *Topology Management* em arquiteturas de Data Mesh.
