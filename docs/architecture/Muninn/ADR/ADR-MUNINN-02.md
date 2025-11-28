---
id: ADR-MUNINN-02
title: Princípio Thin Client – Coleta Apenas de Dados de Jornada e Não de Regras ou Chaves
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost SDK Team" ]
---

## Contexto

Historicamente, muitos terminais POS acumulam lógica de negócio local (regras de parcelamento, taxas, tabelas de adquirentes). Isso gera:

- Divergência entre regras de negócio do servidor e do dispositivo.
- Dificuldade de atualização (é preciso atualizar milhares de POS para mudar regras).
- Maior superfície de risco em caso de perda/comprometimento do dispositivo.

O Muninn.md descreve explicitamente o princípio **"Thin Client, Fat Backend"** e define que o SDK coleta apenas os dados dinâmicos da jornada (valor, produto, panToken, ids, idempotency-key).

## Decisão

Adotar o princípio **Thin Client** para o Muninn:

- O SDK **só envia** ao backend:
  - Dados de jornada da transação (valor, produto, panToken).
  - Identificadores (merchant_id, device_id).
  - Idempotency-key.
- O SDK **NÃO** armazena nem calcula:
  - Regras de parcelamento, juros ou taxas.
  - Tabelas de adquirentes.
  - Dados cadastrais de merchants (CNPJ, endereço).
  - Chaves criptográficas de cartões ou adquirentes.

Toda a inteligência estática e de negócio reside no backend (Huginn/Yggdrasil).

## Consequências

### Positivas

- Atualizações de regras de negócio podem ser feitas centralmente sem “push” para milhares de dispositivos.
- Reduz o impacto de roubo/perda de dispositivo (menos informação sensível em borda).
- Mantém o SDK focado em transporte, segurança e roteamento, não em política de negócio.

### Negativas

- Aumenta a dependência na disponibilidade do backend para qualquer mudança de regra.
- Pode exigir mais round-trips em cenários em que, tradicionalmente, terminais fariam decisões offline (ex.: parcelamento local).

## Alternativas Consideradas

- **SDK “gordo” com regras locais**: menos dependência do backend, porém alto custo de manutenção e risco de regras divergentes.
- **Mistura de regras locais e remotas**: aumenta complexidade e chances de inconsistência.

## Referências

- Princípios de Thin Client vs Fat Client.
- Experiências de migração de lógica do terminal para o backend em adquirentes modernos.
