# História de Usuário: Motor de Regras de Placement Dinâmico

**ID:** US-VAN-04
**TYPE:** Feature
**Epic:** Placement Engine & Topology
**Componente:** `vanir-core`

---

## Descrição

Como **Arquiteto de Solução**,
Eu quero **que o sistema decida automaticamente o Home Stamp de um Merchant baseado em regras**,
Para que **eu possa otimizar a latência e cumprir requisitos de residência de dados sem intervenção manual**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Alocação por Região

**Dado** que existe uma regra "Merchants do Sul vão para Stamp-BR-Sul"
**Quando** um novo Merchant é criado com endereço "Porto Alegre, RS"
**Então** o Placement Engine deve atribuir `home_stamp_id = "Stamp-BR-Sul"`

### Cenário 2: Re-homing (Mudança de Stamp)

**Dado** que um Merchant está no "Stamp-BR-Sul"
**Quando** eu atualizo seu endereço para "Miami, FL"
**Então** o sistema deve sugerir ou executar automaticamente a migração para "Stamp-US-East"
**E** disparar o processo de replicação para o novo Stamp

### Cenário: Observabilidade

**Dado** que o placement é calculado
**Então** logs devem registrar a regra aplicada e o Stamp escolhido
**E** métricas de "placement_decisions" devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Engine:** Implementar avaliador de regras (pode ser hardcoded no MVP ou usar motor leve como CEL - Common Expression Language).
2.  **Persistência:** O `home_stamp_id` deve ser armazenado na tabela `merchants`.
3.  **ADR Compliance:** Seguir `ADR-VANIR-21` (Placement Decoupling).

---

## Dependências

- Lista de Stamps ativos (obtida do Sindri).

## Referências

- [ADR-VANIR-21] Placement Decoupling
