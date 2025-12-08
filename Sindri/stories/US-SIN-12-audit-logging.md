# História de Usuário: Auditoria de Infraestrutura

**ID:** US-SIN-12
**TYPE:** Feature
**Epic:** Infrastructure Management & Governance
**Componente:** `sindri-api`

---

## Descrição

Como **Auditor de Segurança**,
Eu quero **um log imutável de todas as operações de provisionamento e destruição**,
Para que **eu possa rastrear quem criou ou deletou recursos críticos**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Registro de Ação

**Dado** que o usuário `alice` deletou um Stamp
**Quando** a operação é aceita
**Então** um evento de auditoria deve ser gravado com `{ "actor": "alice", "action": "DELETE_STAMP", "resource": "stamp-01", "timestamp": "..." }`

### Cenário 2: Imutabilidade

**Dado** logs de auditoria
**Então** eles devem ser enviados para um bucket WORM (Write Once Read Many) ou banco de dados append-only

### Cenário: Observabilidade

**Dado** que a auditoria é gravada
**Então** métricas de volume de logs de auditoria devem ser coletadas
**E** alertas de falha na escrita de auditoria devem ser críticos

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Storage:** Tabela `audit_logs` no YugabyteDB ou Object Storage (MinIO) com Object Lock.
2.  **Formato:** CloudEvents ou CADF.

---

## Dependências

- YugabyteDB Global.

## Referências

- [Sindri.md] Seção 7 - Observabilidade
