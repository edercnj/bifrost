# ADR-BIFROST-20: Mecanismo de Stand-in Processing (SiP)

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost Platform Team
**Impacto:** Resiliência de Transações (Huginn/Sidecar)

## Contexto

Em sistemas financeiros, a disponibilidade (AP) é frequentemente mais crítica que a consistência imediata (CP) durante falhas parciais. Se o banco de dados global estiver indisponível ou lento, não podemos rejeitar vendas (perda de receita). Precisamos de um mecanismo para aceitar transações localmente e sincronizá-las depois.

## Decisão

Implementaremos o mecanismo de **Stand-in Processing (SiP)** no nível do Sidecar. Quando a conectividade com o YugabyteDB falhar ou degradar, o Sidecar desviará automaticamente as escritas para um buffer persistente local (PVC criptografado).

## Justificativa

1.  **Continuidade de Negócio:** Permite que o Lojista continue vendendo mesmo em cenários de partição de rede ou outage do banco de dados.
2.  **Isolamento:** A falha do banco central não derruba a ponta (Survival Unit).
3.  **Recuperação Automática:** Um processo de drenagem (Drainer) re-injeta as transações assim que o banco volta, garantindo consistência eventual.

## Consequências

**Positivas:**

- Disponibilidade próxima de 100% para captura de transações.
- Melhor experiência para o usuário final (não vê erro de sistema).

**Negativas:**

- Risco de fraude (transações aprovadas offline podem não ter saldo real). Mitigado por limites de risco offline (Floor Limit).
- Complexidade de reconciliação em caso de perda catastrófica do disco local (raro).

## Conformidade

- Testes de caos (Chaos Engineering) devem simular a queda do banco e verificar a ativação do SiP.
- Métricas de `sip_active` devem ser monitoradas com alerta crítico.

## Referências

- [ADR-BIFROST-05: Consistência Híbrida (CP/AP)](./ADR-BIFROST-05.md)
- [ADR-BIFROST-02: Arquitetura Celular](./ADR-BIFROST-02.md)
