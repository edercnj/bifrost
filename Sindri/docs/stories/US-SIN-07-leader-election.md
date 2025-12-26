# História de Usuário: Leader Election Global (HA)

**ID:** US-SIN-07
**TYPE:** Feature
**Epic:** Lifecycle & Resilience
**Componente:** `sindri-controller`

---

## Descrição

Como **Arquiteto de Sistema**,
Eu quero **que apenas uma instância do Sindri tome decisões de provisionamento por vez**,
Para que **eu evite condições de corrida e custos duplicados (Split-Brain)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Aquisição de Liderança

**Dado** que o Sindri iniciou na região "US" e "EU"
**Quando** ambos tentam adquirir o lease no YugabyteDB Global
**Então** apenas um deve conseguir (Líder) e o outro deve ficar em Standby (Follower)

### Cenário 2: Failover

**Dado** que o Líder "US" caiu
**Quando** o lease expira (após 30s)
**Então** o Follower "EU" deve adquirir o lease e assumir as operações

### Cenário: Observabilidade

**Dado** que a eleição de líder ocorre
**Então** logs devem registrar quem é o novo líder
**E** métricas de "is_leader" devem ser emitidas (0 ou 1)

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Mecanismo:** Tabela `sindri_leader_lease` com coluna `expires_at`.
2.  **Query:** `UPDATE ... WHERE expires_at < NOW()`.
3.  **ADR Compliance:** Seguir `ADR-SINDRI-08` (HA & Leader Election).

---

## Dependências

- YugabyteDB Global acessível de todas as regiões de gestão.

## Referências

- [ADR-SINDRI-08] HA & Leader Election
