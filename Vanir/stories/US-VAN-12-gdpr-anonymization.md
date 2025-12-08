# História de Usuário: Anonimização de Dados (LGPD)

**ID:** US-VAN-12
**TYPE:** Feature
**Epic:** Data Operations & Compliance
**Componente:** `vanir-worker`

---

## Descrição

Como **DPO (Data Protection Officer)**,
Eu quero **anonimizar os dados de um merchant que solicitou exclusão**,
Para que **a empresa esteja em conformidade com a LGPD/GDPR**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Solicitação de Esquecimento

**Dado** uma solicitação legal para o CNPJ X
**Quando** executo o processo de anonimização
**Então** o Nome, Endereço e Contatos devem ser substituídos por hashes ou "REMOVED"
**Mas** o ID interno e histórico de transações (financeiro) devem ser mantidos por 5 anos (regulação Banco Central)

### Cenário 2: Propagação

**Dado** a anonimização no Vanir
**Então** o evento deve ser propagado para Huginn e Heimdall para limpar caches e logs

### Cenário: Observabilidade

**Dado** que a anonimização é executada
**Então** logs de auditoria devem confirmar a exclusão lógica
**E** métricas de "gdpr_requests_processed" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Crypto Shredding:** Deletar a chave de criptografia do tenant (se aplicável).
2.  **Audit:** Gerar comprovante de exclusão.

---

## Dependências

- Nenhuma.

## Referências

- [Bifrost.md] Seção 6.4 - Compliance
