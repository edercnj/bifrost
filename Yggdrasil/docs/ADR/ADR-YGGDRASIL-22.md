---
id: ADR-YGGDRASIL-22
title: Yggdrasil Controller para Orquestração de Infraestrutura
status: Accepted
date: 2025-12-10
deciders: ["Bifrost Data Team", "SRE Team"]
---

## Contexto

A gestão de topologia (criar Stamps, alocar Shards, mover Tenants) é uma operação crítica que exige **Consistência Forte**.

- Não pode haver dois Stamps com o mesmo ID.
- Um Tenant não pode ser alocado em um Stamp que não existe.
  Deixar que múltiplos serviços (Sindri, Vanir, CLI) escrevam concorrentemente no banco global aumenta o risco de corrupção lógica e Race Conditions.

## Decisão

Implementar o padrão **Controller/Operator** centralizado (`yggdrasil-controller`):

1.  **Escrita Centralizada:** O Controller é o **único** componente com permissão de escrita (`INSERT/UPDATE/DELETE`) no Topology Store.
2.  **Leader Election:** Utiliza `client-go` (Kubernetes Leases) para garantir que apenas uma réplica ativa processe escritas por vez (Active-Passive).
3.  **Reconciliação:** Monitora o estado desejado (ex: "Novo Stamp Solicitado") e aplica as mudanças no banco de forma transacional.

## Consequências

### Positivas

- **Consistência:** Garante linearizabilidade das mudanças de topologia.
- **Validação:** Centraliza regras de negócio complexas (ex: validação de capacidade de Stamp) em um único lugar.
- **Auditabilidade:** Facilita rastrear quem mudou o que, pois todas as escritas passam por ele.

### Negativas

- **Gargalo de Escrita:** Todas as mudanças de topologia são serializadas pelo líder (aceitável dado o baixo volume de mudanças estruturais).
- **Complexidade:** Exige gestão de Leader Election e handling de failover.

## Alternativas Consideradas

- **Optimistic Locking (CAS) no Banco:** Possível, mas espalha a lógica de retry/conflito por todos os clientes.
- **Distributed Consensus (Raft/Paxos) Próprio:** Descartado (ADR-14/17 Deprecated) em favor de usar o Kubernetes (Leases) que já existe na infra.

## Referências

- [Kubernetes Leader Election](https://pkg.go.dev/k8s.io/client-go/tools/leaderelection)
- [Yggdrasil Controller Docs](../yggdrasil-controller.md)
