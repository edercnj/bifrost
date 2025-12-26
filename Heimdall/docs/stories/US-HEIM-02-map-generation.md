# História de Usuário: Geração e Assinatura de Mapa (JSON)

**ID:** US-HEIM-02
**TYPE:** Feature
**Epic:** Core Topology Publishing
**Componente:** `heimdall-publisher`

---

## Descrição

Como **Heimdall Publisher**,
Eu quero **gerar um arquivo JSON contendo a topologia do Merchant e assiná-lo digitalmente**,
Para que **o SDK possa consumir rotas seguras e validadas**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Geração de Payload

**Dado** que o Merchant "M-100" está na Home "Cell-99"
**Quando** o Publisher gera o mapa
**Então** o JSON deve conter `home_cell: Cell-99` e uma lista de `spare_cells`
**E** incluir metadados como `version` e `ttl`

### Cenário 2: Assinatura Digital

**Dado** que o JSON foi gerado
**Quando** o Publisher solicita assinatura ao Vault
**Então** o Vault deve retornar a assinatura ECDSA P-256
**E** o Publisher deve anexar a assinatura e o `kid` (Key ID) ao JSON final

### Cenário: Observabilidade

**Dado** que o mapa é gerado
**Então** o tempo de geração e assinatura deve ser medido
**E** erros de assinatura (Vault) devem gerar alertas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Formato:** JSON Schema v2 (definido na ADR-11).
2.  **Criptografia:** ECDSA P-256 (SHA-256 digest).
3.  **Performance:** A geração + assinatura deve levar < 500ms.

---

## Dependências

- Vault configurado com chaves de assinatura (Transit Engine).

## Referências

- [ADR-HEIMDALL-04] JSON Assinado via HTTP
- [ADR-HEIMDALL-05] Integrity First
