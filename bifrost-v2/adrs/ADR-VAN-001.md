# ADR-VAN-001: Motor de regras de Placement com Kogito/Drools

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** Platform Engineering, Business Team

## Contexto

O `Vanir` é responsável por decidir onde um novo Tenant deve ser alocado (Placement). As regras podem ser complexas:

- "Varejistas do RJ devem ir para células no RJ."
- "Clientes VIP devem ir para células High-Performance."
- "Evitar células com ocupação > 90%."

Codificar isso em `if/else` no Java torna a manutenção difícil e rígida.

## Decisão

Adotamos **Kogito (Drools)** rodando sobre Quarkus para processar as regras de placement.

- Regras definidas em DRL (Domain Specific Language) ou Tabelas de Decisão.
- Execução compilada (rápida) no Quarkus Native.
- Hot reload de regras (se possível via config) ou deploy ágil.

## Consequências

- **Agilidade:** Analistas de negócio podem ler/validar as regras.
- **Performance:** Kogito é otimizado para nuvem.
- **Manutenibilidade:** Separação clara entre lógica de orquestração e lógica de decisão.

## Referências

- kogito.kie.org
