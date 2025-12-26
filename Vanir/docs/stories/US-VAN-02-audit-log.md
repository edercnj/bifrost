# História de Usuário: Auditoria de Mudanças Cadastrais

**ID:** US-VAN-02
**TYPE:** Feature
**Epic:** Core Master Data & Onboarding
**Componente:** `vanir-core`

---

## Descrição

Como **Auditor de Compliance**,
Eu quero **ter um registro imutável de quem alterou o quê e quando**,
Para que **eu possa rastrear a origem de qualquer configuração indevida ou fraude interna**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Registro de Auditoria na Escrita

**Dado** que um operador altera o status de um Merchant
**Quando** a transação é commitada
**Então** um registro deve ser inserido na tabela `audit_logs`
**Contendo** o ID do operador, timestamp, tipo de ação, ID da entidade e o diff da mudança (JSON)

### Cenário 2: Imutabilidade

**Dado** que um registro de auditoria foi criado
**Quando** alguém tenta atualizar ou deletar esse registro via API
**Então** o sistema deve negar a operação (Permissão Negada)

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando


---

## Requisitos Técnicos

1.  **Estrutura:** JSONB para armazenar o `changes` (diff).
2.  **Contexto:** O serviço deve extrair o ID do usuário do token JWT/OIDC.
3.  **Performance:** A escrita do log deve fazer parte da mesma transação de negócio para garantir consistência.

---

## Dependências

- Autenticação configurada (para obter User ID).

## Referências

- [Vanir.md] Seção 6.3 (Auditoria e Compliance)
