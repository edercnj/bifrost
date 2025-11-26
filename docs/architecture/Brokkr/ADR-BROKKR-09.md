---
id: ADR-BROKKR-09
title: Uso de CRDs CellAutoscaler e UnifiedBusinessCell como Contrato Declarativo do Brokkr
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

O comportamento do Brokkr precisa ser configurável entre regiões e ambientes, incluindo:

- Políticas de escala (thresholds, maxCells, janelas de estabilização).
- Estado e versão de cada UBC (ativa, drenando, manutenção, tamanho). fileciteturn4file0L203-L236

Era necessário escolher entre:

- Guardar essas configurações em um banco externo, ConfigMaps soltos ou
- Utilizar recursos nativos do Kubernetes com semântica de “estado desejado”.

## Decisão

Modelar o contrato de configuração do Brokkr via **CRDs dedicados**:

- `CellAutoscaler`:
  - Define _metrics_ (TPS, CPU, etc.), thresholds, políticas de scale-up e `maxCellsPerStamp`.
  - Modela o comportamento de auto-scaling por região. fileciteturn4file0L203-L236
- `UnifiedBusinessCell`:
  - Define o estado desejado de cada célula (região, versão, dbShard, state, size).
  - Serve de base para self-healing (se recursos sumirem, o Brokkr recria). fileciteturn4file0L236-L260

## Consequências

### Positivas

- Configuração e estado ficam 100% dentro da API do Kubernetes, integrando-se naturalmente com kubectl, GitOps, RBAC, etc.
- Facilita auditoria e versionamento das políticas de escala e do ciclo de vida das células.
- Permite que ferramentas externas também observem/alterem o estado via CRDs (ex.: pipelines, scripts de manutenção).

### Negativas

- A introdução de CRDs exige cuidado em upgrades de cluster (versionamento de schemas, compatibilidade).
- Aumenta o acoplamento da lógica de configuração ao Kubernetes (difícil portar para outro orquestrador).

## Alternativas Consideradas

- **ConfigMaps + banco externo para estado:** mais flexível, porém menos integrado ao modelo declarativo de K8s e sem suporte nativo a _status_ e _reconcile loops_.
- **Arquivos YAML fora da API (ex.: gerenciados só por Terraform):** perderia a capacidade de _self-healing_ baseada em estado observado.

## Referências

- Kubernetes CRDs — design patterns para recursos customizados.
- Exemplos de HPA/VPA como inspiração para CellAutoscaler.
