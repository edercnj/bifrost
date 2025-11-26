---
id: ADR-BROKKR-08
title: Safety Rails de Auto-Scaling (Stamp Cap, Cool-Down e Anti-Flapping)
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Um sistema de auto-scaling sem freios pode facilmente gerar:

- Explosão de custos (muitos pods/namespaces/UBCs criados em pouco tempo).
- Oscilações constantes de escala (flapping), tornando o ambiente instável.
- Saturação do cluster em cenários de métrica ruidosa.

O Brokkr, por ser responsável pela Mitose de células, precisa de **proteções explícitas** (_safety rails_). fileciteturn4file0L170-L203

## Decisão

Estabelecer três mecanismos principais de proteção:

1. **Stamp Cap (Teto do Cluster):**
   - Limite físico de quantidade de UBCs por Stamp (ex.: 50).
   - Ao atingir o limite, o Brokkr não cria novas células e emite um alerta ao Sindri para criação de um novo Stamp.

2. **Cool-down Period:**
   - Após realizar uma Mitose, o Brokkr entra em período de “resfriamento” (ex.: 10 minutos).
   - Evita múltiplas criações em sequência baseadas na mesma onda de carga.

3. **Anti-Flapping:**
   - Uso de janelas de estabilização (ex.: 30–60s) para validar se a saturação é persistente, não só um pico instantâneo. fileciteturn4file0L170-L203

## Consequências

### Positivas

- Reduz risco de tempestades de criação de recursos em resposta a ruído de métricas.
- Dá previsibilidade de crescimento de custo e consumo de recursos.
- Permite ao Sindri reagir em tempo hábil a sinais de saturação regional sem corrida descontrolada de UBCs.

### Negativas

- Em picos muito bruscos, o cool-down pode atrasar a chegada de novas UBCs.
- Escolher valores inadequados (muito agressivos ou conservadores) pode prejudicar tanto performance quanto custo.

## Alternativas Consideradas

- **Nenhum safety rail (escala “sem limites”)**: descartado por risco operacional e financeiro.
- **Apenas limite global de custo ou quota de cluster**: insuficiente, pois não modela o comportamento temporal (flapping) nem escalas mal calibradas.

## Referências

- Padrões de _rate limiting_ e cool-down em auto-scaling (AWS ASG, HPA behaviors).
- Boas práticas de controle de flapping em sistemas de monitoramento (Nagios, Prometheus Alertmanager).
