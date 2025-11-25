---
id: ADR-SINDRI-04
title: Loop de Auto-Scaling Global baseado em Regional Capacity e Thresholds
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

A demanda de capacidade varia com o tempo (novos merchants, mais UBCs, sazonalidade). Escalar manualmente é propenso a erro e ineficiente. É necessário um mecanismo automatizado que:

- Observe a ocupação agregada da região.
- Tome decisões antecipadas de forja de novos Stamps.
- Seja simples o suficiente para ser auditável.

O Sindri consolida métricas de todos os Brokkrs regionais e calcula **Regional Capacity**, disparando criação de novos Stamps ao ultrapassar um limiar (ex.: 80%).

## Decisão

Implementar um **loop de controle global de auto-scaling** no Sindri:

1. **Monitoramento (Watch):**
   - Sindri consulta o agregador global (Thanos/Prometheus) para obter uso e capacidade de cada Stamp.
2. **Cálculo:**
   - Soma a capacidade disponível por região (ex.: Stamp A 45/50 + Stamp B 48/50 = 93% ocupado).
3. **Trigger:**
   - Se `Regional Capacity > scaleUpThreshold` (ex.: 80%), dispara criação de um novo Stamp.
4. **Provisioning e Bootstrap:**
   - Cria VPC, cluster K8s, cluster YugabyteDB e instala Brokkr e base apps no novo Stamp.
5. **Registro:**
   - Atualiza estado global (Heimdall/DNS/Status CRDs) com o novo Stamp ativo.

## Consequências

### Positivas

- Escala infra de forma reativa e previsível, baseada em métricas reais de ocupação.
- Reduz o risco de “região lotada” antes de haver novos clusters prontos.
- Automatiza um processo que, manualmente, seria lento e sujeito a erro humano.

### Negativas

- Thresholds incorretos podem levar a sobreprovisionamento (custo extra) ou saturação (capacidade insuficiente).
- Exige métricas confiáveis; falhas no pipeline de observabilidade podem afetar decisões de escala.

## Alternativas Consideradas

- **Scale-up manual por SRE**: mais controle direto, porém não escalável em ambientes dinâmicos.
- **Escala somente por cluster, não por região**: menos visibilidade sobre a capacidade agregada regional.

## Referências

- Controle de capacidade baseado em métricas (HPA/VPA como analogia para apps, aqui aplicado a Stamps).
- Boas práticas de capacity planning e auto-scaling em nuvem.
