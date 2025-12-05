# História de Usuário: Teste de Caos (Fail-Static Verification)

**ID:** US-BRO-12
**TYPE:** Feature
**Epic:** Advanced Reliability & Integration
**Componente:** `Test Suite`

---

## Descrição

Como **Engenheiro de Qualidade (QA)**,
Eu quero **simular a queda do Prometheus**,
Para que **eu possa verificar se o Brokkr entra corretamente em modo Fail-Static**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Simulação de Cegueira

**Dado** um cluster com Brokkr e Prometheus rodando
**Quando** eu derrubo o pod do Prometheus (Scale 0)
**E** gero carga artificial para disparar scale-up
**Então** o Brokkr deve logar erro de conexão
**E** NÃO deve criar novas células (congelamento)

### Cenário 2: Recuperação

**Dado** que o Prometheus volta
**Quando** o Brokkr consegue conectar novamente
**Então** ele deve retomar a avaliação de métricas e escalar se necessário

### Cenário: Observabilidade

**Dado** que o teste de caos é executado
**Então** logs do teste devem evidenciar a injeção da falha e a recuperação
**E** métricas de "chaos_events" devem ser geradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Ferramenta:** Chaos Mesh ou script bash simples.
2.  **Assert:** Verificar logs e contagem de Pods.

---

## Dependências

- Ambiente de Staging.

## Referências

- [ADR-BROKKR-10] Estratégia Fail-Static
