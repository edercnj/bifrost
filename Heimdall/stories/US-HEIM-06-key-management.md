# História de Usuário: Gestão de Chaves Regionais (Vault)

**ID:** US-HEIM-06
**TYPE:** Feature
**Epic:** Security & Governance
**Componente:** `heimdall-publisher`

---

## Descrição

Como **Oficial de Segurança**,
Eu quero **que cada região use uma chave de assinatura diferente**,
Para que **o vazamento de uma chave não comprometa a segurança global (Blast Radius)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Seleção de Chave

**Dado** que o Publisher está gerando um mapa para a região "BR"
**Quando** ele solicita a assinatura
**Então** ele deve usar o KeyID `signing-key-br` no Vault

### Cenário 2: Isolamento

**Dado** que a chave `signing-key-br` foi revogada
**Quando** o Publisher gera mapas para "EU"
**Então** ele deve continuar funcionando normalmente com a chave `signing-key-eu`

### Cenário: Observabilidade

**Dado** que chaves são gerenciadas
**Então** logs de auditoria devem registrar o uso de chaves por região
**E** alertas devem ser disparados se uma chave regional falhar

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Vault:** Configurar Transit Engine com chaves nomeadas por região.
2.  **Metadados:** O JSON deve incluir o campo `kid` (ex: `br-v1`) para o SDK saber qual chave usar.
3.  **ADR Compliance:** Seguir `ADR-HEIMDALL-09` (Chaves Regionais).

---

## Dependências

- HashiCorp Vault configurado.

## Referências

- [ADR-HEIMDALL-09] Chaves Regionais
