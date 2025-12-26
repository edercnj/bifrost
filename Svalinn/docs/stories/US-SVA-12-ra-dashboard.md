# História de Usuário: Dashboard de RA (Registration Authority)

**ID:** US-SVA-12
**TYPE:** Feature
**Epic:** Advanced Security & Operations
**Componente:** `svalinn-ra-ui`

---

## Descrição

Como **Analista de Suporte**,
Eu quero **uma interface web para aprovar solicitações de certificado manuais**,
Para que **eu possa desbloquear parceiros que não conseguem usar a automação**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Fila de Aprovação

**Dado** uma solicitação pendente
**Quando** acesso o Dashboard
**Então** devo ver os detalhes do solicitante (CNPJ, Razão Social)
**E** botões para Aprovar ou Rejeitar

### Cenário 2: Auditoria Visual

**Dado** que aprovei uma solicitação
**Quando** consulto o histórico
**Então** devo ver meu usuário associado àquela emissão

### Cenário: Observabilidade

**Dado** que o dashboard é acessado
**Então** logs de acesso e ações de aprovação devem ser gerados
**E** métricas de tempo de resposta da UI devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **UI:** Integrada ao Admin Portal (US-BIF-18).
2.  **Backend:** API do Svalinn.

---

## Dependências

- Admin Portal.

## Referências

- [Svalinn.md] Seção 3 - Componentes
