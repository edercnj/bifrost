# História de Usuário: API de Topologia (Heimdall)

**ID:** US-VAN-06
**TYPE:** Feature
**Epic:** Placement Engine & Topology
**Componente:** `vanir-core`

---

## Descrição

Como **Heimdall (Discovery Service)**,
Eu quero **consultar o Vanir para obter o mapa completo de roteamento (Merchant -> Home Stamp)**,
Para que **eu possa gerar os arquivos de topologia assinados para os SDKs**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Full Sync

**Quando** o Heimdall chama `GetTopology(include_inactive=false)`
**Então** o Vanir deve retornar uma lista de todos os Merchants ativos e seus respectivos Home Stamps
**E** a versão atual da topologia (Epoch)

### Cenário 2: Filtro por Stamp

**Quando** o Heimdall pede `GetTopology(stamp_filter="Stamp-A")`
**Então** o retorno deve conter apenas os Merchants alocados naquele Stamp

### Cenário: Observabilidade

**Dado** que a topologia é consultada
**Então** logs devem registrar o filtro usado e o tamanho da resposta
**E** métricas de "topology_requests" devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Performance:** Esta query pode retornar milhões de linhas. Implementar paginação eficiente (Keyset Pagination) ou Streaming gRPC.
2.  **Read Replica:** Executar esta query preferencialmente em réplicas de leitura do YugabyteDB para não impactar a escrita.

---

## Dependências

- US-VAN-04 (Placement Engine) populando os dados.

## Referências

- [Vanir.md] Seção 8.1 (API gRPC)
