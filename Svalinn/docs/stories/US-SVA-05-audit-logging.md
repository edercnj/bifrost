# História de Usuário: Auditoria de Ciclo de Vida (Log Imutável)

**ID:** US-SVA-05
**TYPE:** Feature
**Epic:** Lifecycle & Rotation
**Componente:** `svalinn-api`

---

## Descrição

Como **Auditor de Segurança**,
Eu quero **um registro detalhado de cada certificado emitido ou renovado**,
Para que **eu possa investigar incidentes e provar compliance (PCI-DSS)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Log de Emissão

**Dado** que um certificado foi emitido com sucesso
**Quando** o processo finaliza
**Então** um registro deve ser gravado no YugabyteDB
**Contendo** Serial Number, Subject, Fingerprint, Data de Emissão, Data de Expiração e ID do Solicitante

### Cenário 2: Retenção

**Dado** que o registro foi gravado
**Então** ele deve ser mantido no banco "Hot" por 90 dias
**E** arquivado para Object Storage (Cold) após esse período

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando


---

## Requisitos Técnicos

1.  **Storage:** Tabela `certificate_audit_log` no YugabyteDB.
2.  **Assincronismo:** A gravação do log não deve bloquear a resposta ao cliente, mas deve ser garantida (Queue/Outbox se necessário).
3.  **ADR Compliance:** Seguir `ADR-SVALINN-08` (Auditoria Multi-Regional).

---

## Dependências

- YugabyteDB configurado.

## Referências

- [ADR-SVALINN-08] Governança e Auditoria
