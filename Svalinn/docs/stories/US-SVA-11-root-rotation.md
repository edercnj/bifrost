# História de Usuário: Rotação de Emergência (Root CA)

**ID:** US-SVA-11
**TYPE:** Feature
**Epic:** Advanced Security & Operations
**Componente:** `svalinn-pki-engine`

---

## Descrição

Como **CISO**,
Eu quero **um procedimento para rotacionar a Root CA em caso de comprometimento**,
Para que **eu possa restabelecer a confiança na plataforma**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Geração de Nova Root

**Dado** que a Root atual foi comprometida
**Quando** inicio o procedimento de emergência
**Então** uma nova Root CA deve ser gerada no HSM
**E** novas Intermediárias devem ser assinadas por ela

### Cenário 2: Distribuição de Trust Anchor

**Dado** a nova Root
**Quando** publico via Heimdall/Muninn
**Então** os SDKs devem baixar a nova chave pública e adicioná-la à sua Trust Store (Pinning)
**E** começar a aceitar certificados da nova cadeia

### Cenário: Observabilidade

**Dado** que a rotação de Root ocorre
**Então** um evento crítico de segurança deve ser emitido
**E** logs de auditoria devem registrar a cerimônia

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Mecanismo:** Chain of Trust Update (suportado pelo Muninn).
2.  **Segurança:** Requer aprovação de quórum (M of N).

---

## Dependências

- Suporte no SDK Muninn.

## Referências

- [ADR-SVALINN-04] Rotação de Chaves
