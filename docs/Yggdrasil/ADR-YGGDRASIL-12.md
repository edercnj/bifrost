---
id: ADR-YGGDRASIL-12
title: Modelagem de Tabela de Journal com Chave Composta para Localidade de Dados
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Data Team" ]
---

## Contexto

No modelo de Event Sourcing do Yggdrasil, o *Journal* é a tabela que armazena eventos imutáveis de pagamento. A modelagem incorreta da chave pode:

- Distribuir eventos de uma mesma transação em tablets diferentes.
- Prejudicar a localidade de dados e aumentar latência de reconstrução de projeções.

O documento define o uso de chave primária composta com partição por `tenant_id` + `payment_id` e ordenação por `sequence_id`. fileciteturn11file0

## Decisão

Definir a seguinte modelagem para a tabela de *Journal* (exemplo simplificado):

```sql
CREATE TABLE payment_journal (
    tenant_id           UUID NOT NULL,
    payment_id          UUID NOT NULL, -- Stream ID
    sequence_id         INT NOT NULL,  -- Ordenação
    event_type          VARCHAR(50) NOT NULL,
    payload             JSONB NOT NULL,
    created_at          TIMESTAMPTZ DEFAULT NOW(),
    
    -- Partition Key: (tenant_id, payment_id) -> Mesmo Shard/Tablet
    -- Clustering Key: sequence_id -> Ordenado no disco
    PRIMARY KEY ((tenant_id, payment_id) HASH, sequence_id ASC)
);
```

## Consequências

### Positivas

- Garante localidade de todos os eventos de uma mesma transação no mesmo tablet/nó.
- Facilita leitura sequencial ordenada de eventos (por `sequence_id`) para reconstruir projeções.
- Escala horizontalmente por `tenant_id` e `payment_id` de forma equilibrada.

### Negativas

- Requer atenção no particionamento caso alguns tenants possuam volume desproporcional (hot tenants).
- Necessita coordenação entre times para manter o padrão em outras tabelas de evento.

## Alternativas Consideradas

- **Particionar apenas por `tenant_id`**: poderia concentrar transações volumosas de um tenant em poucos tablets.
- **Chaves aleatórias/UUID por evento como PK simples**: perderia localidade e pioraria leitura sequencial.

## Referências

- Boas práticas de modelagem de chaves em bancos distribuídos (Cassandra, YugabyteDB, etc.).
- Padrões de Event Sourcing e Journal design.
