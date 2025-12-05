# História de Usuário: Reconciliação de Catálogo (Anti-Entropy)

**ID:** US-VAN-10
**TYPE:** Feature
**Epic:** Data Operations & Compliance
**Componente:** `vanir-worker`

---

## Descrição

Como **SRE**,
Eu quero **garantir que o Vanir (Global) e as Células (Local) estejam sincronizados**,
Para que **não haja "Merchant Zumbi" (existe no global mas não na célula)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Detecção de Divergência

**Dado** que o Vanir diz que M-123 está na Cell-A
**Mas** a Cell-A não tem o registro dele
**Quando** o job de reconciliação roda
**Então** ele deve detectar a inconsistência e disparar um evento de "Reprovisionamento"

### Cenário 2: Relatório

**Dado** o fim da execução
**Então** devo receber um relatório no Slack com o número de correções aplicadas

### Cenário: Observabilidade

**Dado** que a reconciliação roda
**Então** logs devem registrar o número de divergências corrigidas
**E** métricas de "reconciliation_divergences" devem ser enviadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Estratégia:** Merkle Trees ou Scan Periódico (dependendo do volume).
2.  **Agendamento:** CronJob noturno.

---

## Dependências

- Acesso de leitura aos bancos das Células (ou API de checagem).

## Referências

- [ADR-VANIR-03] Consistência Eventual
