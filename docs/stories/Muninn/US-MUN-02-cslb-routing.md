# História de Usuário: Client-Side Load Balancing (CSLB)

**ID:** US-MUN-02
**TYPE:** Feature
**Epic:** Connectivity & Routing
**Componente:** `muninn-sdk`

---

## Descrição

Como **Muninn SDK**,
Eu quero **escolher inteligentemente para qual Cell enviar a transação**,
Para que **eu maximize a taxa de sucesso e reduza a latência**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Rota Preferencial (Home)

**Dado** que o mapa indica que minha `home_cell` é "Cell-01"
**Quando** inicio uma transação
**Então** devo tentar conectar primeiro em "Cell-01"

### Cenário 2: Failover para Spare

**Dado** que a conexão com "Cell-01" falhou (Timeout ou 5xx)
**Quando** faço o retry
**Então** devo selecionar a primeira `spare_cell` da lista ("Cell-02")
**E** adicionar o header `x-failover-origin: Cell-01` na requisição

### Cenário: Observabilidade

**Dado** que o CSLB escolhe uma rota
**Então** métricas de "route_selected" (Home/Spare) devem ser coletadas
**E** logs devem registrar quando um failover ocorre

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Algoritmo:** Sticky Primary (Tenta Home, se falhar, tenta lista de Spares sequencialmente).
2.  **Headers:** Injeção de metadados de roteamento para Blind Reversal no backend.
3.  **ADR Compliance:** Seguir `ADR-MUNINN-02` (Client-Side Load Balancing).

---

## Dependências

- Mapa de Topologia válido carregado (US-MUN-01).

## Referências

- [ADR-MUNINN-02] Princípio Thin Client
