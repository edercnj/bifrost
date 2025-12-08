---
id: ADR-SINDRI-07
title: Governança de Custos com Budget Cap e T-Shirt Sizing de Stamps
status: Accepted
date: 2025-11-25
deciders: ["Platform Engineering Team"]
---

## Contexto

Auto-scaling de infraestrutura física pode gerar custos imprevisíveis se não houver limites e padronização. É preciso controlar:

- Número máximo de Stamps por região.
- Tamanhos padrão de cluster e banco.
- Relação entre custo e capacidade (Cells por Stamp).

O Sindri descreve políticas de limite (Budget Cap) e um catálogo de tamanhos pré-definidos (T-Shirt sizing) para Stamps.

## Decisão

Definir políticas de governança e sizing para o Sindri:

- **Budget Cap / Limites:**

  - `minStamps` e `maxStamps` por região (ex.: sempre pelo menos 2 para HA, no máximo 10 para controlar custos).
  - Integração futura com APIs de Billing para validar orçamento antes de criar novos Stamps.

- **T-Shirt Sizing:**
  - Catálogo de templates de Stamp (S, M, L) com:
    - Número de nós K8s (tipo e tamanho).
    - Número e tamanho de nós YugabyteDB.
    - Capacidade alvo aproximada em Cells por Stamp.
  - Sindri usa `stampTemplate` (ex.: `stamp-size-m`) como blueprint para criação de novos Stamps.

## Consequências

### Positivas

- Permite prever custos aproximados por região com base em número e tipo de Stamps.
- Impede que o auto-scaling crie clusters indefinidamente sem barreiras.
- Facilita conversas entre Engenharia, FinOps e Negócio (capacidade por Stamp, custo por Stamp).

### Negativas

- Tamanhos mal dimensionados podem levar a desperdício de recursos ou saturação frequente.
- Política de `maxStamps` pode bloquear crescimento se não for revisada de acordo com a demanda real.

## Alternativas Consideradas

- **Sem limites formais**: rápido no início, mas perigoso financeiramente.
- **Sizing completamente customizado por Stamp**: flexível, porém difícil de padronizar custos e automação.

## Referências

- Práticas de FinOps e _capacity units_ em nuvem.
- Catálogos de T-Shirt sizing em plataformas de infraestrutura.
