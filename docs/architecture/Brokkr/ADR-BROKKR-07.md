---
id: ADR-BROKKR-07
title: Estratégia Avançada de Cell Splitting por Tenant sem Migração Física de Dados
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Em casos extremos, um único merchant ou tenant pode saturar uma UBC inteira. A estratégia padrão Fresh Start não resolve esses cenários rapidamente, pois depende de novos merchants entrarem na célula nova.

No entanto, o banco de dados subjacente (YugabyteDB) é distribuído e pode atender múltiplas UBCs a partir do mesmo conjunto físico de dados, alterando apenas **quem acessa** e **de onde**. fileciteturn4file0L152-L170

## Decisão

Definir a estratégia **Cell Splitting (Avançada)**, com as seguintes características:

- O Brokkr identifica o **“Tenant Ofensor”** (aquele que mais consome recursos).
- Atualiza o metadado de topologia no Control Plane, redefinindo a Home Cell deste tenant para uma nova UBC (ex.: `Merchant_X_Home = UBC-02`).
- **Sem migração física imediata de dados**: como o YugabyteDB é distribuído, a mudança é principalmente de ponto de acesso de compute, não de storage.
- Em ciclo posterior, políticas de dados podem gradualmente mover partições, se necessário. fileciteturn4file0L152-L170

## Consequências

### Positivas

- Permite aliviar hot-spots causados por poucos tenants pesados sem operação de dados complexa imediata.
- Aproveita a natureza distribuída do banco para reequilibrar apenas o compute.
- Mantém o histórico do tenant acessível enquanto sua célula “nova” assume carga futura.

### Negativas

- Introduz mais complexidade na camada de topologia e roteamento de tenants.
- Pode haver períodos onde leituras e escritas de um tenant envolvam caminhos mistos até que dados sejam reorganizados.

## Alternativas Consideradas

- **Migrar fisicamente todos os dados do tenant para outro cluster** no momento do split: muito mais caro em tempo e arriscado em janelas críticas.
- **Manter o tenant sempre na mesma UBC, jogando “mais hardware”**: não resolve a arquitetura celular nem limita o _blast radius_.

## Referências

- Estratégias de rebalancing em bancos distribuídos (shard/partition movement).
- Discussões sobre _tenant-based splitting_ em plataformas multi-tenant.
