# História de Usuário: Drenagem e Decomissionamento

**ID:** US-SIN-08
**TYPE:** Feature
**Epic:** Lifecycle & Resilience
**Componente:** `sindri-controller`

---

## Descrição

Como **Sindri Controller**,
Eu quero **esvaziar um Stamp antigo antes de destruí-lo**,
Para que **nenhuma transação ou dado de cliente seja perdido durante a rotação**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Comando de Drenagem

**Dado** que o Stamp V1 precisa ser removido
**Quando** o Sindri define o status do Stamp como `DRAINING`
**Então** o Brokkr local deve parar de aceitar novas Cells
**E** começar a migrar as existentes para outros Stamps

### Cenário 2: Destruição Segura

**Dado** que o Stamp V1 está em `DRAINING`
**Quando** o número de Cells chega a zero
**Então** o Sindri deve chamar a API da Cloud para destruir os recursos (VPC, Cluster)

### Cenário: Observabilidade

**Dado** que o decomissionamento inicia
**Então** logs devem confirmar a destruição de cada recurso
**E** métricas de "stamps_active" devem ser decrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Sinalização:** Atualizar o CRD `Stamp` status para `Draining`.
2.  **Observabilidade:** Monitorar a métrica `brokkr_active_cells` até zerar.
3.  **Safety:** Implementar um "Grace Period" forçado (ex: 1h) antes do delete final, mesmo se vazio.

---

## Dependências

- Brokkr implementando lógica de Drenagem.

## Referências

- [Sindri.md] Seção 5.1 (Stamp Rotation)
