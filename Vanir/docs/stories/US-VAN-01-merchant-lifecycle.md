# História de Usuário: Gestão de Ciclo de Vida de Merchant (CRUD)

**ID:** US-VAN-01
**TYPE:** Feature
**Epic:** Core Master Data & Onboarding
**Componente:** `vanir-core`

---

## Descrição

Como **Operador de Backoffice**,
Eu quero **criar, editar e suspender Merchants no Vanir**,
Para que **eu possa gerenciar a base de clientes de forma centralizada e autoritativa**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Criação de Merchant (Onboarding)

**Dado** que recebo uma requisição válida com CNPJ, Razão Social e Endereço
**Quando** eu submeto a criação via API
**Então** o Vanir deve persistir o Merchant com status `PENDING`
**E** gerar um UUID único
**E** disparar o processo de Placement (US-VAN-04) para definir o Home Stamp

### Cenário 2: Validação de Unicidade

**Dado** que já existe um Merchant ativo com o CNPJ "12.345.678/0001-90"
**Quando** tento criar outro Merchant com o mesmo CNPJ
**Então** o sistema deve rejeitar a operação com erro `Conflict (409)`
**E** informar o ID do Merchant existente

### Cenário 3: Suspensão de Merchant

**Dado** que um Merchant está `ACTIVE`
**Quando** eu altero o status para `SUSPENDED`
**Então** a alteração deve ser persistida atomicamente
**E** um evento de revogação deve ser disparado imediatamente (US-VAN-07)

### Cenário: Observabilidade

**Dado** que um merchant é criado ou alterado
**Então** logs de auditoria devem registrar a operação
**E** métricas de "merchants_total" e "merchants_created" devem ser atualizadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Database:** Tabela `merchants` no YugabyteDB com constraint UNIQUE no CNPJ.
2.  **Transação:** Todas as operações devem ser ACID (`SERIALIZABLE`).
3.  **ADR Compliance:** Seguir `ADR-VANIR-20` (Centralized Master Data).

---

## Dependências

- YugabyteDB configurado.

## Referências

- [ADR-VANIR-20] Centralized Master Data Hub
