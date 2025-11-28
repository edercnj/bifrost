---
id: ADR-SINDRI-08
title: Alta Disponibilidade Global do Sindri com Leader Election via YugabyteDB
status: Accepted
date: 2025-11-25
deciders: [ "Platform Engineering Team" ]
---

## Contexto

O Sindri:

- Não está no caminho quente das transações, mas é crítico para auto-scaling e manutenção de infraestrutura.
- Pode ser executado em múltiplas regiões de gestão para tolerar falhas regionais.

Sem um mecanismo de consenso, múltiplas instâncias poderiam executar ações de provisionamento conflitantes (split-brain), chamando APIs de nuvem de forma duplicada.

O documento define o uso de um **cluster YugabyteDB Global** com consenso Raft e uma tabela de _lease_ (`sindri_leader_lease`) para eleger um líder.

## Decisão

Implementar alta disponibilidade e consenso do Sindri com os seguintes princípios:

- **Multi-region deployment**:
  - Instâncias do Sindri rodando em pelo menos duas ou três regiões de gestão (ex.: `mgmt-us-east`, `mgmt-eu-west`, `mgmt-sa-east`).

- **State & Consensus:**
  - O estado de infraestrutura (terraform-like state) é armazenado em Object Storage com replicação cross-region.
  - O **YugabyteDB Global** mantém uma tabela de lock/lease (`sindri_leader_lease`) usada para eleição de líder.
  - Apenas a instância que detém o lease (renovando periodicamente `expires_at`) emite comandos de provisionamento/destroy.

- **Failover:**
  - Se o líder parar de renovar o lease, outra instância assume o lock de forma atômica e passa a ser a nova líder.

## Consequências

### Positivas

- Evita split-brain de provisioning em múltiplas regiões.
- Garante continuidade de operação do Sindri mesmo em falha total de uma região de gestão.
- Aproveita o cluster global do YugabyteDB (já presente na arquitetura) como árbitro de consenso.

### Negativas

- Dependência forte na disponibilidade do cluster global de banco para eleições de líder.
- Complexidade adicional de operação multi-região (latência, replicação, tuning de timeouts).

## Alternativas Consideradas

- **Leader election baseada em etcd ou Consul isolados**: adicionaria novos sistemas distribuídos a operar.
- **Uma única instância “primária” sem HA**: mais simples, mas com RTO elevado em falhas e risco de indisponibilidade prolongada.

## Referências

- Padrões de leader election por lease em bancos distribuídos.
- Projetos que usam banque de dados para coordenação (ex.: Patroni com PostgreSQL).
