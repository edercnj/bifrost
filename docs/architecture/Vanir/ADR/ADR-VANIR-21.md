---
id: ADR-VANIR-21
title: Desacoplamento de Placement (Home Stamp Dinâmico)
status: Accepted
date: 2025-11-28
deciders: ["Bifrost Architecture Team", "Vanir Team"]
---

## Contexto

Em sistemas legados, o "local" onde um cliente reside (ex: Cluster A, Shard 1) é frequentemente definido no momento do cadastro e torna-se uma propriedade imutável ou difícil de mudar. Isso impede:

- **Rebalanceamento de Carga:** Mover clientes de um cluster sobrecarregado para um vazio.
- **Migração Transparente:** Mover clientes para nova infraestrutura sem downtime.
- **Compliance Geográfico:** Mover dados de clientes para regiões específicas conforme leis locais mudam.

O Bifrost precisa de elasticidade para mover Merchants entre Stamps conforme a necessidade do negócio.

## Decisão

Implementar o **Placement Decoupling**, onde o "Home Stamp" é um atributo dinâmico gerenciado pelo Vanir.

- **Identidade Estável:** O UUID e CNPJ do Merchant são imutáveis.
- **Localização Flexível:** O `home_stamp_id` é um ponteiro mutável.
- **Placement Engine:** Um motor de regras no Vanir decide a alocação inicial e futuras realocações (Re-homing) com base em critérios como região, tamanho e capacidade.

## Consequências

### Positivas

- **Elasticidade:** Permite migrar Merchants entre Stamps sem alterar contratos ou chaves de API.
- **Portabilidade:** Facilita Disaster Recovery (mover para Stamp de backup) e expansão geográfica.
- **Otimização de Recursos:** Permite empacotar Stamps de forma eficiente (Bin Packing).

### Negativas

- **Complexidade de Roteamento:** O Heimdall (Discovery) precisa estar sempre sincronizado com o Vanir para saber para onde rotear o tráfego.
- **Janela de Inconsistência:** Durante o processo de Re-homing, pode haver uma breve janela onde o roteamento ainda aponta para o Stamp antigo.

## Alternativas Consideradas

- **Stamp Fixo no Cadastro:** Simples, mas cria "Hot Spots" e dificulta manutenção de longo prazo.
- **Placement via DNS:** Lento para propagar e difícil de gerenciar granularmente por Merchant.

## Referências

- Padrão de Sharding com Directory Service.
- Conceitos de Location Transparency.
