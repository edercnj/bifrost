# ADR-BROKKR-10: Estratégia Fail-Static em Caso de Cegueira de Métricas

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Platform Engineering Team
**Impacto:** Brokkr Operator, Prometheus Operator

## Contexto

O Brokkr depende criticamente de métricas do Prometheus para tomar decisões de escala (Mitose). No entanto, sistemas de observabilidade podem falhar. Se o Prometheus estiver indisponível ou inacessível ("Cegueira de Métricas"), o Brokkr perde a capacidade de saber se o cluster está saturado ou ocioso. Uma decisão errada neste estado (ex: escalar infinitamente por erro de leitura ou destruir células por falta de dados) pode ser catastrófica.

## Decisão

Adotaremos uma estratégia **Fail-Static** (Falha Estática) em caso de perda total de visibilidade de métricas.

1.  **Congelamento de Estado:** Se o Brokkr não conseguir consultar o Prometheus (timeout ou erro 5xx), ele **não fará nada**. Nenhuma célula será criada, nenhuma será destruída.
2.  **Preservação do Data Plane:** O plano de dados (Huginn/Yugabyte) continua operando com a capacidade instalada atual. A falha do plano de controle (Brokkr/Prometheus) não deve impactar o processamento de transações existentes.
3.  **Alerta Crítico:** O evento de falha na consulta de métricas deve disparar um alerta de severidade máxima (P1) para intervenção humana.

## Justificativa

1.  **Princípio de Hipócrates:** "Primeiro, não cause dano". É melhor operar com capacidade degradada (sem auto-scaling) do que tomar ações destrutivas ou caóticas baseadas em dados inexistentes.
2.  **Desacoplamento CP/DP:** Reforça a separação entre Control Plane (Brokkr) e Data Plane (UBCs). O Data Plane é autônomo para servir tráfego.
3.  **Segurança Operacional:** Evita o risco de "Scale Down to Zero" se a métrica de TPS retornar vazia/nula por erro de consulta.

## Consequências

**Positivas:**

- Garante estabilidade do cluster durante falhas de observabilidade.
- Previne acidentes de automação (efeito "Aprendiz de Feiticeiro").

**Negativas:**

- Perda temporária de elasticidade. Se houver um pico de carga durante a falha do Prometheus, o cluster não escalará e poderá haver degradação de performance (latência/erros).

## Conformidade

- Testes de Caos (Chaos Monkey) devem derrubar o Prometheus e verificar se o Brokkr mantém o número de réplicas inalterado.
- Logs do Brokkr devem registrar explicitamente "Metrics Server Unreachable - Entering Fail-Static Mode".

## Referências

- [ADR-BROKKR-04: Estratégia de Mitose Baseada em Métricas](./ADR-BROKKR-04.md)
- Site Reliability Engineering (Google) - Chapter on Monitoring & Alerting.
