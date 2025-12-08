---
id: ADR-BROKKR-06
title: Estratégia Padrão de Dados "Fresh Start" para Novas Células (UBCs)
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Ao criar uma nova célula, surge a dúvida:

- Devemos mover/migrar dados existentes (_re-sharding_)?
- Ou devemos deixar a nova UBC nascer vazia e recebendo apenas novos merchants/dispositivos?

Migrações de dados online podem ser arriscadas e custosas, especialmente em sistemas de alta crítica como pagamentos. fileciteturn4file0L134-L152

## Decisão

Adotar como **estratégia padrão** a abordagem **Fresh Start**:

- A nova UBC nasce vazia de dados de negócio.
- Serve primariamente como _capacity sink_ para crescimento orgânico.
- Novos merchants/onboardings são direcionados preferencialmente para a célula mais vazia (via Heimdall e Control Plane). fileciteturn4file0L134-L152

## Consequências

### Positivas

- Elimina o risco de migrações de dados complexas no momento da mitose.
- Reduz o impacto nos clientes existentes (nenhum “cut-over” abrupto de dados).
- Simplifica a lógica do Brokkr: a nova UBC é apenas uma nova célula saudável, pronta para absorver carga.

### Negativas

- Em ambientes onde poucos clientes gigantes dominam a carga, a estratégia Fresh Start pode não aliviar o hot-spot imediatamente.
- Pode exigir tempo até que o balanceamento fique ideal conforme novos merchants entram.

## Alternativas Consideradas

- **Migração de dados online na criação da célula:** mais agressivo, porém com muito mais risco de downtime e inconsistências.
- **Shard splitting automático no banco apenas:** deixaria o compute (Huginn/Sidecar) concentrado, perdendo benefícios de isolamento de célula.

## Referências

- Estratégias de _scale-out_ sem migração imediata de dados (Fresh Start / Cold Cell).
- Boas práticas de re-sharding progressivo em bancos distribuídos.
