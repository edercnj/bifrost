# ADR-BROKKR-11: Guaranteed QoS & Isolation

**Status:** Accepted
**Date:** 2024-05-20
**Tags:** kubernetes, resources, stability

## Contexto

O ambiente multi-tenant do Bifrost (Stamp) agrupa centenas de Células de Negócio (UBCs) em um mesmo cluster Kubernetes físico. Sem um isolamento rigoroso de recursos, uma célula mal comportada (leak de memória ou loop de CPU) pode impactar a performance de células vizinhas ("Noisy Neighbor"), causando latência ou indisponibilidade em cascata.

O Kubernetes oferece classes de qualidade de serviço (QoS), mas o padrão `Burstable` permite overcommit, o que é arriscado para workloads financeiros de alta criticidade.

## Decisão

Decidimos impor a classe de QoS **Guaranteed** para todos os workloads críticos (Core Transactional) dentro das UBCs gerenciadas pelo Brokkr.

1.  **Regra:** `resources.requests` deve ser **igual** a `resources.limits` para CPU e Memória.
2.  **Exclusividade de CPU:** Para perfis de performance crítica (Profile L/XL), o Kubernetes deve garantir núcleos de CPU exclusivos (CPU Pinning/Manager Policy `static`), evitando context switch excessivo.
3.  **Eviction:** Pods com QoS Guaranteed são os últimos a serem mortos em caso de pressão de recursos no nó.

## Consequências

### Positivas

- **Previsibilidade:** A performance da célula é consistente, independente da carga dos vizinhos.
- **Estabilidade:** Elimina o risco de OOM Kill por disputa de memória compactável.
- **SLA:** Permite garantir SLAs de latência agressivos (P99 < 50ms).

### Negativas

- **Baixa Densidade/Custo:** Impede o overcommit. Recursos alocados e não usados são desperdiçados financeiramente. Aumenta o número de nós necessários.
- **Rigidez:** Ajustes de tamanho de célula requerem restart do Pod (mudança de spec).

## Compliance

Esta decisão atende aos requisitos de **Disponibilidade** e **Isolamento de Tenants** da arquitetura Bifrost v3.
