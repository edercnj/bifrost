# História de Usuário: Integração de Capacidade (Sindri)

**ID:** US-VAN-05
**TYPE:** Feature
**Epic:** Placement Engine & Topology
**Componente:** `vanir-core`

---

## Descrição

Como **SRE**,
Eu quero **que o Vanir verifique a capacidade do Stamp antes de alocar um novo Merchant**,
Para que **eu evite sobrecarregar clusters que já estão no limite**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Stamp com Capacidade

**Dado** que o "Stamp-A" tem slots disponíveis
**Quando** o Vanir consulta o Sindri
**Então** o Sindri retorna `Available: True`
**E** o Vanir prossegue com a alocação

### Cenário 2: Stamp Cheio

**Dado** que o "Stamp-A" está marcado como `FULL` ou `DRAINING` no Sindri
**Quando** o Vanir tenta alocar um novo Merchant lá
**Então** o Sindri retorna `Available: False`
**E** o Vanir deve tentar o próximo Stamp da lista de prioridade (Failover de Placement)

### Cenário: Observabilidade

**Dado** que a capacidade é verificada
**Então** logs devem registrar a resposta do Sindri (ou Cache)
**E** métricas de "capacity_check_failures" devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Interface:** Consumir API gRPC do Sindri (`CheckStampCapacity`).
2.  **Cache:** Implementar cache local (TTL 5min) das respostas do Sindri para evitar latência em cada cadastro.
3.  **Fallback:** Se o Sindri estiver fora, usar o cache. Se o cache expirar, assumir "Disponível" (Fail Open) mas logar alerta.

---

## Dependências

- Serviço Sindri operante.

## Referências

- [Vanir.md] Seção 5.3 (Fallbacks)
