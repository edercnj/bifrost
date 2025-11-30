---
id: ADR-BROKKR-03
title: Proibição de Auto-Provisionamento pela UBC e Centralização da Mitose no Brokkr
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

Uma UBC (célula) lida com tráfego de produção e regras de negócio. Se ela mesma pudesse criar infraestrutura (novas UBCs, namespaces, bancos), qualquer bug lógico ou ataque poderia resultar em:

- Explosão de consumo de recursos (sobrecarga de cluster, custos inesperados).
- Perda de controle de topologia (células se multiplicando sem políticas claras).

Era necessário decidir se cada UBC seria “dona do próprio scaling” ou se haveria um componente dedicado a isso. fileciteturn4file0L35-L47

## Decisão

- **A UBC não tem permissão para criar infraestrutura.**
- Toda criação de novas células (Mitose) é responsabilidade exclusiva do **Brokkr**, que:
  - Escuta sinais de saturação via métricas (TPS, CPU/RAM).
  - Aplica políticas declaradas em CRDs para decidir o _scale-out_.
  - Orquestra o provisionamento completo da nova UBC. fileciteturn4file0L35-L47

## Consequências

### Positivas

- Centraliza as decisões de expansão em um componente especializado e observável.
- Permite aplicar _safety rails_ (limites de Stamp, cool-down, anti-flapping) de forma consistente.
- Protege o cluster contra _runaway scaling_ causado por bugs ou carga maliciosa numa célula isolada.

### Negativas

- Aumenta a dependência em um componente adicional (Brokkr) para crescimento horizontal.
- Traz uma leve latência entre a detecção de saturação e a mitose efetiva (loop de monitoramento).

## Alternativas Consideradas

- **Auto-scaling gerenciado por cada UBC (HPA local):** mais simples, porém sem visão global de Stamp e sem coordenação com Sindri.
- **Auto-scaling manual via operação humana:** não acompanha a dinâmica de carga do domínio de pagamentos, especialmente em picos.

## Referências

- Princípios de _Separation of Concerns_ em infra (cluster operator vs workload).
- Documentação de Kubernetes HPA vs Operators customizados.
